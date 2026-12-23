import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

class _RecordingHandler extends EnLoggerHandler {
  final List<String> messages = [];

  @override
  void write(EnLoggerEntry entry) {
    messages.add(entry.message);
  }
}

/// Throws synchronously when the message is `boom`.
class _FailingHandler extends EnLoggerHandler {
  @override
  void write(EnLoggerEntry entry) {
    if (entry.message == 'boom') {
      throw StateError('sink down');
    }
  }
}

/// Completes with an error when the message is `boom`
/// (e.g. a remote handler failing a network call).
class _AsyncFailingHandler extends EnLoggerHandler {
  @override
  Future<void> write(EnLoggerEntry entry) async {
    await Future<void>.delayed(Duration.zero);
    if (entry.message == 'boom') {
      throw StateError('async sink down');
    }
  }
}

/// Overrides `write` with a more specific type than the base class.
///
/// The returned future fails when the message is `boom`.
class _FutureIntHandler extends EnLoggerHandler {
  final List<String> messages = [];

  @override
  Future<int> write(EnLoggerEntry entry) {
    messages.add(entry.message);
    return entry.message == 'boom'
        ? Future<int>.error(StateError('future int failed'))
        : Future<int>.value(0);
  }
}

class _TagsModifyingHandler extends EnLoggerHandler {
  @override
  void write(EnLoggerEntry entry) => entry.tags['added'] = true;
}

class _ThrowingTag {
  @override
  String toString() => throw StateError('tag failed');
}

class _ThrowingCanHandler extends _RecordingHandler {
  @override
  bool can({required Severity severity, String? prefix}) {
    throw StateError('can failed');
  }
}

class _ReportedError {
  _ReportedError(this.error, this.handler);

  final Object error;
  final EnLoggerHandler? handler;
}

void main() {
  group('EnLogger error isolation', () {
    late List<_ReportedError> reported;

    void onError(Object error, StackTrace stackTrace, EnLoggerHandler? h) {
      reported.add(_ReportedError(error, h));
    }

    setUp(() {
      reported = [];
    });

    test(
      'a handler throwing synchronously does not stop '
      'other handlers nor following logs',
      () async {
        final recording = _RecordingHandler();
        final failing = _FailingHandler();
        final logger = EnLogger(onError: onError)
          ..addHandlers([failing, recording])
          ..info('one')
          ..info('boom')
          ..info('three');

        await logger.close();

        expect(recording.messages, ['one', 'boom', 'three']);
        expect(reported, hasLength(1));
        expect(reported.single.error, isA<StateError>());
        expect(reported.single.handler, same(failing));
      },
    );

    test(
      'a handler failing asynchronously does not stop following logs',
      () async {
        final recording = _RecordingHandler();
        final failing = _AsyncFailingHandler();
        final logger = EnLogger(onError: onError)
          ..addHandlers([failing, recording])
          ..info('one')
          ..info('boom')
          ..info('three');

        await logger.close();

        expect(recording.messages, ['one', 'boom', 'three']);
        expect(reported.single.error, isA<StateError>());
        expect(reported.single.handler, same(failing));
      },
    );

    test(
      'a failing write that returns a Future<int> does not stop '
      'following logs',
      () async {
        final failing = _FutureIntHandler();
        final recording = _RecordingHandler();
        final logger = EnLogger(onError: onError)
          ..addHandlers([failing, recording])
          ..info('boom')
          ..info('after');

        await expectLater(logger.close(), completes);

        expect(failing.messages, ['boom', 'after']);
        expect(recording.messages, ['boom', 'after']);
        expect(reported.single.error, isA<StateError>());
        expect(reported.single.handler, same(failing));
      },
    );

    test('a handler modifying the tags does not affect the others', () async {
      final modifying = _TagsModifyingHandler();
      final memory = MemoryLogHandler();
      final logger = EnLogger(onError: onError)
        ..addHandlers([modifying, memory])
        ..info('one', tags: {'key': 'value'});

      await logger.close();

      expect(reported.single.error, isUnsupportedError);
      expect(reported.single.handler, same(modifying));
      expect(memory.entries.single.message, 'one');
      expect(memory.entries.single.tags, {'key': 'value'});
    });

    test('a throwing tag is reported once and skips only that log', () async {
      final first = _RecordingHandler();
      final second = _RecordingHandler();
      final logger = EnLogger(onError: onError)
        ..addHandlers([first, second])
        ..info('skipped', tags: {'key': _ThrowingTag()})
        ..info('after');

      await logger.close();

      expect(reported, hasLength(1));
      expect(reported.single.error, isA<StateError>());
      expect(reported.single.handler, isNull);
      expect(first.messages, ['after']);
      expect(second.messages, ['after']);
    });

    test('a throwing lazy message does not stop following logs', () async {
      final recording = _RecordingHandler();
      final logger = EnLogger(onError: onError)
        ..addHandler(recording)
        ..lazyInfo(() => throw StateError('lazy failed'))
        ..lazyInfo(() async {
          await Future<void>.delayed(Duration.zero);
          throw StateError('async lazy failed');
        })
        ..info('after lazy');

      await logger.close();

      expect(recording.messages, ['after lazy']);
      expect(reported, hasLength(2));
      expect(reported.every((r) => r.handler == null), isTrue);
    });

    test('a throwing lazy data provider does not stop following logs',
        () async {
      final recording = _RecordingHandler();
      final logger = EnLogger(onError: onError)
        ..addHandler(recording)
        ..lazyInfo(
          () => 'skipped',
          dataProvider: () => throw StateError('data failed'),
        )
        ..info('after lazy data');

      await logger.close();

      expect(recording.messages, ['after lazy data']);
      expect(reported.single.handler, isNull);
    });

    test('a throwing can skips only that handler', () async {
      final recording = _RecordingHandler();
      final throwingCan = _ThrowingCanHandler();
      final logger = EnLogger(onError: onError)
        ..addHandlers([throwingCan, recording]);

      expect(() => logger.info('one'), returnsNormally);
      await logger.close();

      expect(recording.messages, ['one']);
      expect(throwingCan.messages, isEmpty);
      expect(reported.single.handler, same(throwingCan));
    });

    test('a throwing onError does not break the logger', () async {
      final recording = _RecordingHandler();
      final logger = EnLogger(
        onError: (_, __, ___) => throw StateError('onError failed'),
      )
        ..addHandlers([_FailingHandler(), recording])
        ..info('boom')
        ..info('after');

      await logger.close();

      expect(recording.messages, ['boom', 'after']);
    });

    test('errors are ignored when onError is not provided', () async {
      final recording = _RecordingHandler();
      final logger = EnLogger()
        ..addHandlers([_FailingHandler(), recording])
        ..info('boom')
        ..info('after');

      await logger.close();

      expect(recording.messages, ['boom', 'after']);
    });

    test('configured instances share onError and the log chain', () async {
      final recording = _RecordingHandler();
      final failing = _FailingHandler();
      final logger = EnLogger(onError: onError)
        ..addHandlers([failing, recording]);

      logger.getConfiguredInstance(prefix: 'child').info('boom');
      logger.info('after');

      await logger.close();

      expect(recording.messages, ['boom', 'after']);
      expect(reported.single.handler, same(failing));
    });
  });

  group(
    'EnLogger',
    () {
      test('should ignore errors', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()..addHandler(mockHandler);

        Future<void> callback() async {
          logger.lazyDebug(() async {
            await Future<void>.delayed(Duration.zero);
            throw Exception('error');
          });
          await Future<void>.delayed(Duration.zero);
          return Future<void>.value();
        }

        await expectLater(callback(), completion(isA<void>()));
      });
    },
  );
}
