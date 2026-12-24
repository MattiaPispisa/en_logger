import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

/// Records the writes when they start and when they are completed.
class _QueueHandler extends EnLoggerHandler {
  _QueueHandler({
    this.gates = const {},
    this.onlyErrors = false,
    this.failOn,
    this.onEvent,
  });

  /// The write of a message completes only after its gate, if any.
  final Map<String, Completer<void>> gates;

  final bool onlyErrors;

  /// The write of this message fails.
  final String? failOn;

  /// Called when a write is completed and when the handler is closed.
  final void Function(String event)? onEvent;

  /// Messages whose write has started.
  final List<String> started = [];

  /// Entries whose write is completed.
  final List<EnLoggerEntry> written = [];

  int _running = 0;

  /// The highest number of writes in progress at the same time.
  int maxRunning = 0;

  List<String> get messages => [for (final entry in written) entry.message];

  @override
  bool can({required Severity severity, String? prefix}) =>
      !onlyErrors || severity.atLeastError;

  @override
  Future<void> write(EnLoggerEntry entry) async {
    started.add(entry.message);
    _running++;
    if (_running > maxRunning) {
      maxRunning = _running;
    }
    try {
      await gates[entry.message]?.future;
      if (entry.message == failOn) {
        throw StateError('write failed');
      }
      written.add(entry);
      onEvent?.call('write ${entry.message}');
    } finally {
      _running--;
    }
  }

  @override
  void onClose() => onEvent?.call('close');
}

/// A gate that is opened at the end of the test, even when the test fails.
Completer<T> _gate<T>(T fallback) {
  final gate = Completer<T>();
  addTearDown(() {
    if (!gate.isCompleted) {
      gate.complete(fallback);
    }
  });
  return gate;
}

/// Lets every operation that isn't waiting for a gate complete.
Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  group('EnLogger queues', () {
    test('a blocked handler does not delay the others', () async {
      final gate = _gate<void>(null);
      final blocked = _QueueHandler(gates: {'first': gate});
      final free = _QueueHandler();
      EnLogger(handlers: [blocked, free])
        ..info('first')
        ..info('second')
        ..info('third');

      await _pump();
      expect(blocked.started, ['first']);
      expect(free.messages, ['first', 'second', 'third']);

      gate.complete();
      await _pump();
      expect(blocked.messages, ['first', 'second', 'third']);
    });

    test('a handler writes in order, one log at a time', () async {
      final first = _gate<void>(null);
      final second = _gate<void>(null);
      final handler = _QueueHandler(
        gates: {'first': first, 'second': second},
      );
      final logger = EnLogger(handlers: [handler])
        ..info('first')
        ..info('second');

      // the second write would be faster than the first
      second.complete();
      await _pump();
      expect(handler.started, ['first']);

      first.complete();
      await _pump();
      expect(handler.messages, ['first', 'second']);
      expect(handler.maxRunning, 1);

      // the queue works again after being empty
      logger.info('third');
      await _pump();
      expect(handler.messages, ['first', 'second', 'third']);
    });

    test('a log added while the queue is moving waits for its turn', () async {
      final first = _gate<void>(null);
      final second = _gate<void>(null);
      final handler = _QueueHandler(
        gates: {'first': first, 'second': second},
      );
      final logger = EnLogger(handlers: [handler])
        ..info('first')
        ..info('second');

      first.complete();
      await _pump();
      logger.info('third');
      await _pump();
      expect(handler.started, ['first', 'second']);

      second.complete();
      await _pump();
      expect(handler.messages, ['first', 'second', 'third']);
      expect(handler.maxRunning, 1);
    });

    test('a logger and its child share the queue of a handler', () async {
      final gate = _gate<void>(null);
      final handler = _QueueHandler(gates: {'parent 1': gate});
      final parent = EnLogger(handlers: [handler]);
      final child = parent.getConfiguredInstance(prefix: 'child');

      parent.info('parent 1');
      child.info('child 1');
      parent.info('parent 2');
      child.info('child 2');

      await _pump();
      expect(handler.started, ['parent 1']);

      gate.complete();
      await _pump();
      expect(handler.messages, ['parent 1', 'child 1', 'parent 2', 'child 2']);
      expect(handler.maxRunning, 1);
    });

    test(
      'a slow lazy message does not delay a handler that excludes it',
      () async {
        final gate = _gate<String>('slow');
        final receiver = _QueueHandler();
        final excluded = _QueueHandler(onlyErrors: true);
        EnLogger(handlers: [receiver, excluded])
          ..lazyDebug(() => gate.future)
          ..error('after');

        await _pump();
        expect(excluded.messages, ['after']);
        expect(receiver.started, isEmpty);

        gate.complete('slow');
        await _pump();
        expect(receiver.messages, ['slow', 'after']);
        expect(excluded.messages, ['after']);
      },
    );

    test(
      'a lazy message is evaluated once, when the first handler is ready',
      () async {
        final gate = _gate<void>(null);
        final blocked = _QueueHandler(gates: {'first': gate});
        final free = _QueueHandler();
        var evaluations = 0;
        EnLogger(handlers: [blocked, free])
          ..info('first')
          ..lazyInfo(() => 'lazy ${++evaluations}');

        await _pump();
        expect(evaluations, 1);
        expect(free.messages, ['first', 'lazy 1']);
        expect(blocked.started, ['first']);

        gate.complete();
        await _pump();
        expect(evaluations, 1);
        expect(blocked.messages, ['first', 'lazy 1']);
        expect(blocked.written.last, same(free.written.last));
      },
    );

    test('a failing lazy provider is reported once and skipped', () async {
      final reported = <(Object, EnLoggerHandler?)>[];
      final handlers = [_QueueHandler(), _QueueHandler()];
      EnLogger(
        handlers: handlers,
        onError: (error, _, handler) => reported.add((error, handler)),
      )
        ..lazyInfo(() => throw StateError('provider failed'))
        ..info('after');

      await _pump();

      expect(reported, hasLength(1));
      expect(reported.single.$1, isA<StateError>());
      expect(reported.single.$2, isNull);
      expect(handlers[0].messages, ['after']);
      expect(handlers[1].messages, ['after']);
    });

    test('a failing handler does not stop its queue', () async {
      final reported = <EnLoggerHandler?>[];
      final handler = _QueueHandler(failOn: 'broken');
      EnLogger(
        handlers: [handler],
        onError: (_, __, handler) => reported.add(handler),
      )
        ..info('broken')
        ..info('after');

      await _pump();

      expect(reported, [same(handler)]);
      expect(handler.messages, ['after']);
    });

    test('a handler added twice writes twice, one after the other', () async {
      final gate = _gate<void>(null);
      final handler = _QueueHandler(gates: {'first': gate});
      EnLogger(handlers: [handler, handler])
        ..info('first')
        ..info('second');

      await _pump();
      expect(handler.started, ['first']);

      gate.complete();
      await _pump();
      expect(handler.messages, ['first', 'first', 'second', 'second']);
      expect(handler.maxRunning, 1);
    });

    test('close waits for a slow queue before closing any handler', () async {
      final gate = _gate<void>(null);
      final events = <String>[];
      final slow = _QueueHandler(
        gates: {'first': gate},
        onEvent: (event) => events.add('slow $event'),
      );
      final fast = _QueueHandler(onEvent: (event) => events.add('fast $event'));
      final logger = EnLogger(handlers: [slow, fast])
        ..info('first')
        ..info('second');

      final closing = logger.close();
      await _pump();
      expect(events, ['fast write first', 'fast write second']);

      gate.complete();
      await closing;
      expect(events, [
        'fast write first',
        'fast write second',
        'slow write first',
        'slow write second',
        'slow close',
        'fast close',
      ]);
    });
  });
}
