import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const _trace = EnLoggerTraceContext(
  traceId: '4bf92f3577b34da6a3ce929d0e0e4736',
  spanId: '00f067aa0ba902b7',
  traceFlags: 1,
);

const _otherTrace = EnLoggerTraceContext(
  traceId: '0af7651916cd43dd8448eb211c80319c',
);

class _RecordingHandler extends EnLoggerHandler {
  _RecordingHandler({this.enabled = true});

  final bool enabled;
  final List<EnLoggerEntry> entries = [];

  @override
  bool can({required Severity severity, String? prefix}) => enabled;

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);
}

void main() {
  group('EnLogger traceContext', () {
    test('should be null without a provider', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(handlers: [handler])..info('a');
      await logger.close();

      expect(handler.entries, [isEntry(message: 'a', traceContext: isNull)]);
    });

    test('should be null if the provider returns null', () async {
      var calls = 0;
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () {
          calls++;
          return null;
        },
      )..info('a');
      await logger.close();

      expect(calls, 1);
      expect(handler.entries, [isEntry(message: 'a', traceContext: isNull)]);
    });

    test(
        'should come from the provider, called once per log, '
        'for every handler', () async {
      var calls = 0;
      final first = _RecordingHandler();
      final second = _RecordingHandler();
      final logger = EnLogger(
        handlers: [first, second],
        traceContextProvider: () {
          calls++;
          return _trace;
        },
      )..info('a');
      await logger.close();

      final expected = [isEntry(message: 'a', traceContext: same(_trace))];
      expect(first.entries, expected);
      expect(second.entries, expected);
      expect(calls, 1);
    });

    test('should come from the same provider in the configured instances',
        () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () => _trace,
      );
      final child = logger.getConfiguredInstance(prefix: 'child');
      final grandchild = child.getConfiguredInstance(prefix: 'grandchild');

      child.info('a');
      grandchild.info('b');
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'a', traceContext: same(_trace)),
        isEntry(message: 'b', traceContext: same(_trace)),
      ]);
    });

    test('should be read when the log method is called', () async {
      EnLoggerTraceContext? active = _trace;
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () => active,
      )..lazyInfo(() async {
          await Future<void>.delayed(Duration.zero);
          return 'a';
        });
      active = _otherTrace;
      logger.info('b');
      active = null;
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'a', traceContext: same(_trace)),
        isEntry(message: 'b', traceContext: same(_otherTrace)),
      ]);
    });

    test(
        'should be read in the zone of the caller, '
        'even with an asynchronous lazy message', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () =>
            Zone.current[#trace] as EnLoggerTraceContext?,
      );

      for (final trace in [_trace, _otherTrace]) {
        runZoned(
          () => logger.lazyInfo(() async {
            await Future<void>.delayed(Duration.zero);
            return 'lazy';
          }),
          zoneValues: {#trace: trace},
        );
      }
      logger.info('outside');
      await logger.close();

      expect(handler.entries, [
        isEntry(message: 'lazy', traceContext: same(_trace)),
        isEntry(message: 'lazy', traceContext: same(_otherTrace)),
        isEntry(message: 'outside', traceContext: isNull),
      ]);
    });

    test('should not be read if no handler writes the log', () async {
      var calls = 0;
      final handler = _RecordingHandler(enabled: false);
      final logger = EnLogger(
        traceContextProvider: () {
          calls++;
          return _trace;
        },
      )
        ..info('no handlers')
        ..addHandler(handler)
        ..info('disabled handler');
      await logger.close();

      expect(calls, 0);
      expect(handler.entries, isEmpty);
    });

    test(
        'should be null if the provider throws, '
        'without affecting the following logs', () async {
      final failure = StateError('provider failed');
      final errors = <(Object, EnLoggerHandler?)>[];
      var calls = 0;
      final first = _RecordingHandler();
      final second = _RecordingHandler();
      final logger = EnLogger(
        handlers: [first, second],
        traceContextProvider: () => ++calls == 1 ? throw failure : _trace,
        onError: (error, _, handler) => errors.add((error, handler)),
      )
        ..info('a')
        ..info('b');
      await logger.close();

      expect(errors, [(failure, null)]);
      final expected = [
        isEntry(message: 'a', traceContext: isNull),
        isEntry(message: 'b', traceContext: same(_trace)),
      ];
      expect(first.entries, expected);
      expect(second.entries, expected);
    });

    test('should not recurse if the provider writes a log', () async {
      var calls = 0;
      final handler = _RecordingHandler();
      late final EnLogger logger;
      late final EnLogger child;
      logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () {
          calls++;
          logger.debug('from provider');
          child.debug('from provider, child');
          return _trace;
        },
      );
      child = logger.getConfiguredInstance(prefix: 'child');
      logger.info('a');
      await logger.close();

      expect(calls, 1);
      expect(handler.entries, [
        isEntry(message: 'from provider', traceContext: isNull),
        isEntry(message: 'from provider, child', traceContext: isNull),
        isEntry(message: 'a', traceContext: same(_trace)),
      ]);
    });

    test('should not recurse if onError logs the failure of the provider',
        () async {
      var calls = 0;
      var errorCount = 0;
      final handler = _RecordingHandler();
      late final EnLogger logger;
      logger = EnLogger(
        handlers: [handler],
        traceContextProvider: () =>
            ++calls == 1 ? throw StateError('provider failed') : _trace,
        onError: (_, __, ___) {
          errorCount++;
          logger.error('from onError');
        },
      );
      logger
        ..info('a')
        ..info('b');
      await logger.close();

      expect(errorCount, 1);
      expect(calls, 2);
      expect(handler.entries, [
        isEntry(message: 'from onError', traceContext: isNull),
        isEntry(message: 'a', traceContext: isNull),
        isEntry(message: 'b', traceContext: same(_trace)),
      ]);
    });
  });

  group('EnLoggerTraceContext', () {
    test('should accept only trace flags between 0 and 255', () {
      EnLoggerTraceContext create(int? flags) =>
          EnLoggerTraceContext(traceId: _trace.traceId, traceFlags: flags);

      for (final flags in [null, 0, 255]) {
        expect(create(flags).traceFlags, flags);
      }
      for (final flags in [-1, 256]) {
        expect(() => create(flags), throwsA(isA<AssertionError>()));
      }
    });
  });
}
