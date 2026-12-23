import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

/// Records writes and closes, in order, once they are completed.
///
/// Doesn't override `onClose`.
class _PlainHandler extends EnLoggerHandler {
  _PlainHandler({this.writeGate});

  /// When set, `write` completes only after this future.
  final Future<void>? writeGate;

  final List<String> events = [];

  @override
  FutureOr<void> write(
    String message, {
    required Severity severity,
    required DateTime timestamp,
    required String eventId,
    required Map<String, dynamic> tags,
    required int sequenceNumber,
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    String? isolateName,
    String? callerInfo,
  }) async {
    if (writeGate != null) {
      await writeGate;
    }
    events.add('write $message');
  }
}

class _ClosingHandler extends _PlainHandler {
  _ClosingHandler({super.writeGate, this.closing});

  /// Extra work of the hook, executed before recording it.
  final FutureOr<void> Function()? closing;

  int closeCalls = 0;

  @override
  FutureOr<void> onClose() {
    closeCalls++;
    final result = closing?.call();
    if (result is Future<void>) {
      return result.then((_) => events.add('close'));
    }
    events.add('close');
  }
}

/// Every instance is equal to the others.
class _EqualHandler extends _ClosingHandler {
  @override
  // ignore: avoid_equals_and_hash_code_on_mutable_classes, needed by the test
  bool operator ==(Object other) => other is _EqualHandler;

  @override
  // ignore: avoid_equals_and_hash_code_on_mutable_classes, needed by the test
  int get hashCode => 1;
}

class _ReportedError {
  _ReportedError(this.error, this.handler);

  final Object error;
  final EnLoggerHandler? handler;
}

/// Lets every operation that isn't waiting for a gate complete.
Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  group('EnLogger onClose', () {
    test('runs after a slow lazy message is written', () async {
      final gate = Completer<String>();
      final handler = _ClosingHandler();
      final logger = EnLogger(handlers: [handler])
        ..lazyInfo(() => gate.future)
        ..info('second');

      final closing = logger.close();
      await _pump();
      expect(handler.events, isEmpty);

      gate.complete('first');
      await closing;

      expect(handler.events, ['write first', 'write second', 'close']);
    });

    test('runs after an asynchronous write', () async {
      final gate = Completer<void>();
      final handler = _ClosingHandler(writeGate: gate.future);
      final logger = EnLogger(handlers: [handler])..info('one');

      final closing = logger.close();
      await _pump();
      expect(handler.closeCalls, 0);

      gate.complete();
      await closing;

      expect(handler.events, ['write one', 'close']);
    });

    test('close waits for an asynchronous hook', () async {
      final gate = Completer<void>();
      final handler = _ClosingHandler(closing: () => gate.future);
      final logger = EnLogger(handlers: [handler]);

      var closed = false;
      final closing = logger.close().then((_) => closed = true);
      await _pump();
      expect(handler.closeCalls, 1);
      expect(closed, isFalse);

      gate.complete();
      await closing;

      expect(handler.events, ['close']);
    });

    test('a handler without the hook closes normally', () async {
      final handler = _PlainHandler();
      final reported = <Object>[];
      final logger = EnLogger(
        handlers: [handler],
        onError: (error, _, __) => reported.add(error),
      )..info('one');

      await logger.close();

      expect(handler.events, ['write one']);
      expect(reported, isEmpty);
    });

    test('closing a child does not close a handler the parent holds', () async {
      final handler = _ClosingHandler();
      final parent = EnLogger(handlers: [handler]);
      final child = parent.getConfiguredInstance()..info('child');

      await child.close();
      expect(handler.closeCalls, 0);

      parent.info('parent');
      await parent.close();

      expect(handler.events, ['write child', 'write parent', 'close']);
    });

    test(
      'closing the parent closes a shared handler once, '
      'after the pending writes of the children',
      () async {
        final gate = Completer<String>();
        final handler = _ClosingHandler();
        final parent = EnLogger(handlers: [handler]);
        parent.getConfiguredInstance().lazyInfo(() => gate.future);
        parent.getConfiguredInstance().info('second');

        final closing = parent.close();
        await _pump();
        expect(handler.events, isEmpty);

        gate.complete('first');
        await closing;

        expect(handler.events, ['write first', 'write second', 'close']);
      },
    );

    test('a handler added only to a child is closed with the child', () async {
      final shared = _ClosingHandler();
      final own = _ClosingHandler();
      final parent = EnLogger(handlers: [shared]);
      final child = parent.getConfiguredInstance()
        ..addHandler(own)
        ..info('child');

      await child.close();
      expect(own.events, ['write child', 'close']);
      expect(shared.closeCalls, 0);

      await parent.close();
      expect(own.closeCalls, 1);
      expect(shared.closeCalls, 1);
    });

    test('a handler held by two children is closed by the last one', () async {
      final handler = _ClosingHandler();
      final parent = EnLogger();
      final first = parent.getConfiguredInstance()..addHandler(handler);
      final second = parent.getConfiguredInstance()..addHandler(handler);

      await first.close();
      expect(handler.closeCalls, 0);

      await second.close();
      expect(handler.closeCalls, 1);

      await parent.close();
      expect(handler.closeCalls, 1);
    });

    test('two children closing together close a shared handler once', () async {
      final handler = _ClosingHandler();
      final parent = EnLogger();
      final first = parent.getConfiguredInstance()..addHandler(handler);
      final second = parent.getConfiguredInstance()..addHandler(handler);

      await Future.wait([first.close(), second.close()]);

      expect(handler.closeCalls, 1);
    });

    test('a handler added twice to a logger is closed once', () async {
      final handler = _ClosingHandler();
      final logger = EnLogger()..addHandlers([handler, handler]);

      await logger.close();

      expect(handler.closeCalls, 1);
    });

    test(
      'waits for the pending write of a parent that removed the handler',
      () async {
        final gate = Completer<String>();
        final handler = _ClosingHandler();
        final parent = EnLogger(handlers: [handler]);
        final child = parent.getConfiguredInstance();
        parent
          ..lazyInfo(() => gate.future)
          ..removeHandler(handler);

        final closing = child.close();
        await _pump();
        expect(handler.events, isEmpty);
        expect(handler.closeCalls, 0);

        gate.complete('parent');
        await closing;

        expect(handler.events, ['write parent', 'close']);
      },
    );

    test('removing a handler does not run the hook', () async {
      final handlers = List.generate(4, (_) => _ClosingHandler());
      final logger = EnLogger(handlers: handlers)
        ..removeHandler(handlers[0])
        ..removeHandlers([handlers[1], handlers[2]])
        ..removeAllHandlers();

      await _pump();
      await logger.close();

      expect(handlers.map((h) => h.closeCalls), [0, 0, 0, 0]);
    });

    test('a failing hook is reported and does not stop the others', () async {
      final reported = <_ReportedError>[];
      final sync = _ClosingHandler(
        closing: () => throw StateError('sync close failed'),
      );
      final async = _ClosingHandler(
        closing: () async {
          await _pump();
          throw StateError('async close failed');
        },
      );
      final healthy = _ClosingHandler();
      final logger = EnLogger(
        handlers: [sync, async, healthy],
        onError: (error, _, handler) =>
            reported.add(_ReportedError(error, handler)),
      );

      await expectLater(logger.close(), completes);

      expect(healthy.events, ['close']);
      expect(reported, hasLength(2));
      expect(reported.map((r) => r.error), everyElement(isA<StateError>()));
      expect(reported[0].handler, same(sync));
      expect(reported[1].handler, same(async));
    });

    test('close after dispose waits for the hook, which runs once', () async {
      final gate = Completer<void>();
      final handler = _ClosingHandler(closing: () => gate.future);
      final logger = EnLogger(handlers: [handler])..dispose();
      expect(logger.closed, isTrue);

      var closed = false;
      final closing = logger.close().then((_) => closed = true);
      await _pump();
      expect(closed, isFalse);

      gate.complete();
      await closing;

      expect(handler.events, ['close']);
      expect(handler.closeCalls, 1);
    });

    test('a hook calling close without awaiting does not recurse', () async {
      late final EnLogger logger;
      final handler = _ClosingHandler(closing: () => logger.dispose());
      logger = EnLogger(handlers: [handler]);

      await logger.close();

      expect(handler.closeCalls, 1);
    });

    test('a child created while the parent is closing is closed too', () async {
      final gate = Completer<void>();
      final shared = _ClosingHandler();
      final slow = _ClosingHandler(closing: () => gate.future);
      final parent = EnLogger(handlers: [shared]);
      parent.getConfiguredInstance().addHandler(slow);

      final closing = parent.close();
      await _pump();
      expect(slow.closeCalls, 1);

      final late = parent.getConfiguredInstance()..info('late');
      gate.complete();
      await closing;

      expect(late.closed, isTrue);
      expect(shared.events, ['write late', 'close']);
    });

    test('a lazy message can await the close of an idle child', () async {
      final shared = _ClosingHandler();
      final own = _ClosingHandler();
      final parent = EnLogger(handlers: [shared]);
      final child = parent.getConfiguredInstance()..addHandler(own);
      parent.lazyInfo(() async {
        await child.close();
        return 'child closed';
      });

      await parent.close().timeout(const Duration(seconds: 5));

      expect(own.events, ['close']);
      expect(shared.events, ['write child closed', 'close']);
    });

    test(
      'a handler given to another logger while waiting for its write '
      'is closed with that logger',
      () async {
        final gate = Completer<String>();
        final handler = _ClosingHandler();
        final parent = EnLogger(handlers: [handler]);
        final child = parent.getConfiguredInstance();
        final other = parent.getConfiguredInstance()..removeHandler(handler);
        parent
          ..lazyInfo(() => gate.future)
          ..removeHandler(handler);

        final closing = child.close();
        await _pump();
        other.addHandler(handler);
        gate.complete('parent');
        await closing;
        expect(handler.events, ['write parent']);

        await other.close();
        expect(handler.events, ['write parent', 'close']);
      },
    );

    test('separate root loggers close a shared handler once each', () async {
      final handler = _ClosingHandler();
      final first = EnLogger(handlers: [handler]);
      final second = EnLogger(handlers: [handler]);

      await first.close();
      expect(handler.closeCalls, 1);

      await second.close();
      expect(handler.closeCalls, 2);
    });

    test('equal but distinct handlers are closed once each', () async {
      final parentHandler = _EqualHandler();
      final childHandler = _EqualHandler();
      final parent = EnLogger(handlers: [parentHandler]);
      final child = parent.getConfiguredInstance()
        ..removeAllHandlers()
        ..addHandler(childHandler);

      await child.close();
      expect(childHandler.closeCalls, 1);
      expect(parentHandler.closeCalls, 0);

      await parent.close();
      expect(childHandler.closeCalls, 1);
      expect(parentHandler.closeCalls, 1);
    });
  });

  group(
    'EnLogger',
    () {
      test('close should ignore new logs', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()..addHandler(mockHandler);

        await logger.close();

        logger
          ..debug('should be ignored')
          ..lazyDebug(() => 'should be ignored');

        await Future<void>.delayed(Duration.zero);

        verifyNever(
          () => mockHandler.write(
            any(),
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
            stackTrace: any(named: 'stackTrace'),
            data: any(named: 'data'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        );
      });

      test('close should await pending lazy evaluations', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()..addHandler(mockHandler);

        final completer = Completer<String>();

        // Start a lazy log that is delayed by the completer
        logger.lazyDebug(() => completer.future);

        final closeFuture = logger.close();

        // Ensure close is pending
        var isCloseCompleted = false;
        closeFuture.whenComplete(() => isCloseCompleted = true).ignore();

        await Future<void>.delayed(Duration.zero);
        expect(isCloseCompleted, isFalse);

        // Complete the lazy evaluation
        completer.complete('delayed log');

        // Now await the close
        await closeFuture;

        expect(isCloseCompleted, isTrue);

        verify(
          () => mockHandler.write(
            'delayed log',
            severity: Severity.debug,
            prefix: any(named: 'prefix'),
            stackTrace: any(named: 'stackTrace'),
            data: any(named: 'data'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        ).called(1);
      });

      test('close should cascade to configured instances', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()..addHandler(mockHandler);
        final childLogger = logger.getConfiguredInstance(prefix: 'child');

        await logger.close();

        // The child logger should also be disposed and ignore new logs
        childLogger.debug('should be ignored by child');

        await Future<void>.delayed(Duration.zero);

        verifyNever(
          () => mockHandler.write(
            any(),
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
            stackTrace: any(named: 'stackTrace'),
            data: any(named: 'data'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        );

        expect(childLogger.closed, isTrue);
      });

      test('dispose should work synchronously and initiate closing', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()
          ..addHandler(mockHandler)
          ..dispose();

        expect(logger.closed, isTrue);

        logger.debug('should be ignored');

        await Future<void>.delayed(Duration.zero);

        verifyNever(
          () => mockHandler.write(
            any(),
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
            stackTrace: any(named: 'stackTrace'),
            data: any(named: 'data'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        );
      });

      test(
          'multiple calls to close and dispose should do nothing and not throw',
          () async {
        final logger = EnLogger();

        expect(logger.dispose, returnsNormally);
        expect(logger.closed, isTrue);

        expect(logger.dispose, returnsNormally);

        await expectLater(logger.close(), completes);
        await expectLater(logger.close(), completes);

        expect(logger.closed, isTrue);
      });

      test(
          'close should complete even if a lazy evaluation throws an exception',
          () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()
          ..addHandler(mockHandler)
          ..lazyDebug(() async {
            await Future<void>.delayed(Duration.zero);
            throw Exception('Simulated lazy evaluation error');
          });

        await expectLater(logger.close(), completion(isA<void>()));

        expect(logger.closed, isTrue);
      });
    },
  );
}
