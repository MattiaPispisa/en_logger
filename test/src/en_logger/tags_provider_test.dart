import 'dart:async';
import 'dart:collection';

import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

import 'helpers.dart';

class _RecordingHandler extends EnLoggerHandler {
  _RecordingHandler({super.handlerId, this.enabled = true});

  final bool enabled;
  final List<EnLoggerEntry> entries = [];

  List<String> get messages => [for (final e in entries) e.message];

  List<Map<String, dynamic>> get tags => [for (final e in entries) e.tags];

  @override
  bool can({required Severity severity, String? prefix}) => enabled;

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);
}

class _FailingGenerator implements EnLoggerEventIdGenerator {
  @override
  String generate() => throw StateError('generator failed');
}

/// Returns `{'call': 1}`, `{'call': 2}`, ...
///
/// [onCall] runs on each call, after [calls] is incremented.
class _CountingProvider {
  _CountingProvider({this.onCall});

  final void Function(int call)? onCall;
  int calls = 0;

  Map<String, dynamic> call() {
    final call = ++calls;
    onCall?.call(call);
    return {'call': call};
  }
}

/// Gives one valid tag, then throws [failure].
class _FailingMap extends UnmodifiableMapBase<String, dynamic> {
  _FailingMap(this.failure);

  final Error failure;

  @override
  Iterable<String> get keys sync* {
    yield 'partial';
    throw failure;
  }

  @override
  dynamic operator [](Object? key) => 'value';
}

class _FailingToString {
  _FailingToString(this.failure);

  final Error failure;

  @override
  String toString() => throw failure;
}

void main() {
  group('EnLogger tagsProvider', () {
    test('should give the same tags to every handler, with one call per log',
        () async {
      final first = _RecordingHandler();
      final second = _RecordingHandler();
      final provider = _CountingProvider();
      final logger = EnLogger(
        handlers: [first, second],
        tagsProvider: provider.call,
      )
        ..info('a')
        ..lazyInfo(() async => 'b')
        ..error('c');
      await logger.close();

      expect(first.messages, ['a', 'b', 'c']);
      expect(first.tags, [
        {'call': 1},
        {'call': 2},
        {'call': 3},
      ]);
      expect(second.tags, first.tags);
      expect(provider.calls, 3);
    });

    test('should have the lowest precedence, after the Zone and the method',
        () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        zoneContextKeys: {
          'zone',
          #providerAndZone,
          'zoneAndMethod',
          'all',
        },
        tagsProvider: () => {
          'provider': 'provider',
          'providerAndZone': 'provider',
          'providerAndMethod': 'provider',
          'all': 'provider',
        },
      );
      runZoned(
        () => logger.info(
          'a',
          tags: {
            'method': 'method',
            'providerAndMethod': 'method',
            'zoneAndMethod': 'method',
            'all': 'method',
          },
        ),
        zoneValues: {
          'zone': 'zone',
          #providerAndZone: 'zone',
          'zoneAndMethod': 'zone',
          'all': 'zone',
        },
      );
      await logger.close();

      expect(handler.tags, [
        {
          'provider': 'provider',
          'zone': 'zone',
          'method': 'method',
          'providerAndZone': 'zone',
          'providerAndMethod': 'method',
          'zoneAndMethod': 'method',
          'all': 'method',
        },
      ]);
    });

    test('should ignore a null value, which does not hide the Zone', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        zoneContextKeys: {'span_id'},
        tagsProvider: () => {'span_id': null, 'screen': null},
      );
      runZoned(
        () => logger.info('in the zone'),
        zoneValues: {'span_id': 'zone'},
      );
      logger.info('outside');
      await logger.close();

      expect(handler.tags, [
        {'span_id': 'zone'},
        isEmpty,
      ]);
    });

    test(
        'should be replaced by a null passed to the method, '
        'like the Zone', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        zoneContextKeys: {'zone', 'both'},
        tagsProvider: () => {'provider': 'provider', 'both': 'provider'},
      );
      runZoned(
        () => logger.info(
          'a',
          tags: {'provider': null, 'zone': null, 'both': null},
        ),
        zoneValues: {'zone': 'zone', 'both': 'zone'},
      );
      await logger.close();

      expect(handler.tags, [
        {'provider': null, 'zone': null, 'both': null},
      ]);
    });

    test('should be read when the log is called', () async {
      var screen = 'home';
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        tagsProvider: () => {'screen': screen},
      )..info('a');
      screen = 'cart';
      logger.lazyInfo(() async {
        await Future<void>.delayed(Duration.zero);
        return 'b';
      });
      screen = 'checkout';
      logger.info('c');
      screen = 'end';
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'a', tags: {'screen': 'home'}),
        isEntry(message: 'b', tags: {'screen': 'cart'}),
        isEntry(message: 'c', tags: {'screen': 'checkout'}),
      ]);
    });

    test('should be called in the Zone of the caller', () async {
      final handler = _RecordingHandler();
      final logger = runZoned(
        () => EnLogger(
          handlers: [handler],
          tagsProvider: () => {'operation': Zone.current[#operation]},
        ),
        zoneValues: {#operation: 'creation'},
      );
      runZoned(
        () => logger.info('a'),
        zoneValues: {#operation: 'caller'},
      );
      await logger.close();

      expect(handler.tags, [
        {'operation': 'caller'},
      ]);
    });

    test('should not change the log if its map is modified later', () async {
      final state = <String, dynamic>{'screen': 'home'};
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        tagsProvider: () => state,
      )..info('a', tags: {'method': 1});
      expect(state, {'screen': 'home'});

      state
        ..['screen'] = 'cart'
        ..['added'] = true;
      await logger.close();

      expect(handler.tags, [
        {'screen': 'home', 'method': 1},
      ]);
    });

    test('should not be called if no handler writes the log', () async {
      final provider = _CountingProvider();
      final disabled = _RecordingHandler(enabled: false);
      final filtered = _RecordingHandler(handlerId: 'filtered');
      final logger = EnLogger(
        tagsProvider: provider.call,
        config: const EnLoggerConfig(minSeverity: Severity.error),
      )
        ..error('no handlers')
        ..addHandler(disabled)
        ..error('disabled handler')
        ..addHandler(filtered)
        ..info('filtered by the config');
      await logger.close();
      logger.error('closed');

      expect(provider.calls, 0);
      expect(disabled.entries, isEmpty);
      expect(filtered.entries, isEmpty);
    });

    test('should not be called if the event id generator throws', () async {
      final provider = _CountingProvider();
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        eventIdGenerator: _FailingGenerator(),
        tagsProvider: provider.call,
      )..info('a');
      await logger.close();

      expect(provider.calls, 0);
      expect(handler.entries, isEmpty);
    });

    test('should be shared with the configured instances', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        tagsProvider: _CountingProvider().call,
      );
      final child = logger.getConfiguredInstance(prefix: 'child');
      final grandchild = child.getConfiguredInstance(prefix: 'grandchild');

      logger.info('a');
      child.info('b');
      grandchild.info('c');
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'a', prefix: null, tags: {'call': 1}),
        isEntry(message: 'b', prefix: 'child', tags: {'call': 2}),
        isEntry(message: 'c', prefix: 'grandchild', tags: {'call': 3}),
      ]);
    });

    group('that fails', () {
      final failure = StateError('provider failed');

      /// Writes two logs: the provider fails only for the first one.
      Future<List<EnLoggerEntry>> writeLogs({
        required Map<String, dynamic> Function() onFirstCall,
        EnLoggerErrorCallback? onError,
      }) async {
        var calls = 0;
        final handler = _RecordingHandler();
        final logger = EnLogger(
          handlers: [handler],
          zoneContextKeys: {'zone'},
          tagsProvider: () => ++calls == 1 ? onFirstCall() : {'provider': 1},
          onError: onError,
        );
        runZoned(
          () => logger
            ..info('a', tags: {'method': 1})
            ..info('b', tags: {'method': 2}),
          zoneValues: {'zone': 'zone'},
        );
        await logger.close();
        return handler.entries;
      }

      final withoutProviderTags = [
        isEntry(message: 'a', tags: {'zone': 'zone', 'method': 1}),
        isEntry(
          message: 'b',
          tags: {'provider': 1, 'zone': 'zone', 'method': 2},
        ),
      ];

      test('should report the error and write the log without its tags',
          () async {
        final errors = <(Object, EnLoggerHandler?)>[];
        final entries = await writeLogs(
          onFirstCall: () => throw failure,
          onError: (error, _, handler) => errors.add((error, handler)),
        );

        expect(errors, [(failure, null)]);
        expect(entries, withoutProviderTags);
      });

      test('should write the log without onError too', () async {
        final entries = await writeLogs(onFirstCall: () => throw failure);

        expect(entries, withoutProviderTags);
      });

      test('should not leave partial tags if reading the map throws', () async {
        final errors = <(Object, EnLoggerHandler?)>[];
        final entries = await writeLogs(
          onFirstCall: () => _FailingMap(failure),
          onError: (error, _, handler) => errors.add((error, handler)),
        );

        expect(errors, [(failure, null)]);
        expect(entries, withoutProviderTags);
      });

      test('should not write the log if toString() of a value throws',
          () async {
        final errors = <(Object, EnLoggerHandler?)>[];
        final entries = await writeLogs(
          onFirstCall: () => {'span': _FailingToString(failure)},
          onError: (error, _, handler) => errors.add((error, handler)),
        );

        expect(errors, [(failure, null)]);
        expect(entries, [withoutProviderTags.last]);
      });
    });

    test('should not recurse if it writes a log', () async {
      final handler = _RecordingHandler();
      late final EnLogger child;
      final provider = _CountingProvider(
        onCall: (_) => child.debug('from provider', tags: {'inner': true}),
      );
      final logger = EnLogger(
        handlers: [handler],
        tagsProvider: provider.call,
      );
      child = logger.getConfiguredInstance(prefix: 'child');
      logger
        ..info('a')
        ..info('b');
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'from provider', tags: {'inner': true}),
        isEntry(message: 'a', tags: {'call': 1}),
        isEntry(message: 'from provider', tags: {'inner': true}),
        isEntry(message: 'b', tags: {'call': 2}),
      ]);
      expect(provider.calls, 2);
    });

    test('should not recurse if onError logs its failure', () async {
      var errorCount = 0;
      final handler = _RecordingHandler();
      final provider = _CountingProvider(
        onCall: (call) =>
            call == 1 ? throw StateError('provider failed') : null,
      );
      late final EnLogger logger;
      logger = EnLogger(
        handlers: [handler],
        tagsProvider: provider.call,
        onError: (_, __, ___) {
          errorCount++;
          logger.error('from onError', tags: {'inner': true});
        },
      );
      logger
        ..info('a')
        ..info('b');
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'from onError', tags: {'inner': true}),
        isEntry(message: 'a', tags: isEmpty),
        isEntry(message: 'b', tags: {'call': 2}),
      ]);
      expect(errorCount, 1);
      expect(provider.calls, 2);
    });
  });
}
