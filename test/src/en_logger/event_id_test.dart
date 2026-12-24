import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

final _isUuidV4 = matches(
  RegExp(
    '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
    r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  ),
);

class _RecordingHandler extends EnLoggerHandler {
  _RecordingHandler({this.enabled = true});

  final bool enabled;
  final List<EnLoggerEntry> entries = [];

  List<String> get messages => [for (final e in entries) e.message];

  List<String> get eventIds => [for (final e in entries) e.eventId];

  @override
  bool can({required Severity severity, String? prefix}) => enabled;

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);
}

/// Generates `id-1`, `id-2`, ...
///
/// [onGenerate] runs on each call, after [calls] is incremented.
class _CountingGenerator implements EnLoggerEventIdGenerator {
  _CountingGenerator({this.onGenerate});

  final void Function(int call)? onGenerate;
  int calls = 0;

  @override
  String generate() {
    final call = ++calls;
    onGenerate?.call(call);
    return 'id-$call';
  }
}

void main() {
  group('EnLogger eventId', () {
    test('should be a UUID v4 without a generator', () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(handlers: [handler])
        ..info('first')
        ..info('second');
      await logger.close();

      expect(handler.eventIds, [_isUuidV4, _isUuidV4]);
      expect(handler.eventIds.toSet(), hasLength(2));
    });

    test(
        'should come from the generator, in the order of the logs, '
        'and be the same for every handler', () async {
      final first = _RecordingHandler();
      final second = _RecordingHandler();
      final logger = EnLogger(
        handlers: [first, second],
        eventIdGenerator: _CountingGenerator(),
      )
        ..info('a')
        ..lazyInfo(() async => 'b')
        ..error('c');
      await logger.close();

      expect(first.messages, ['a', 'b', 'c']);
      expect(first.eventIds, ['id-1', 'id-2', 'id-3']);
      expect(second.eventIds, first.eventIds);
    });

    test('should come from the same generator in the configured instances',
        () async {
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        eventIdGenerator: _CountingGenerator(),
      );
      final child = logger.getConfiguredInstance(prefix: 'child');
      final grandchild = child.getConfiguredInstance(prefix: 'grandchild');

      logger.info('a');
      child.info('b');
      grandchild.info('c');
      logger.info('d');
      await logger.close();

      expect(handler.messages, ['a', 'b', 'c', 'd']);
      expect(handler.eventIds, ['id-1', 'id-2', 'id-3', 'id-4']);
    });

    test('should not be generated if no handler writes the log', () async {
      final handler = _RecordingHandler(enabled: false);
      final generator = _CountingGenerator();
      final logger = EnLogger(eventIdGenerator: generator)
        ..info('no handlers')
        ..addHandler(handler)
        ..info('disabled handler');
      await logger.close();

      expect(generator.calls, 0);
      expect(handler.entries, isEmpty);
    });

    test(
        'should not write the log if the generator throws, '
        'without affecting the following logs', () async {
      final failure = StateError('generator failed');
      final errors = <(Object, EnLoggerHandler?)>[];
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        eventIdGenerator: _CountingGenerator(
          onGenerate: (call) => call == 2 ? throw failure : null,
        ),
        onError: (error, _, handler) => errors.add((error, handler)),
      )
        ..info('a')
        ..info('b')
        ..info('c');
      await logger.close();

      expect(errors, [(failure, null)]);
      expect(handler.messages, ['a', 'c']);
      expect(handler.eventIds, ['id-1', 'id-3']);
      expect(
        handler.entries.last.sequenceNumber,
        handler.entries.first.sequenceNumber + 1,
      );
    });

    test('should not evaluate the lazy message if the generator throws',
        () async {
      var evaluations = 0;
      final handler = _RecordingHandler();
      final logger = EnLogger(
        handlers: [handler],
        eventIdGenerator: _CountingGenerator(
          onGenerate: (_) => throw StateError('generator failed'),
        ),
      )..lazyInfo(() => ++evaluations);
      await logger.close();

      expect(evaluations, 0);
      expect(handler.entries, isEmpty);
    });

    test('should not recurse if onError logs the failure of the generator',
        () async {
      var errorCount = 0;
      final handler = _RecordingHandler();
      final generator = _CountingGenerator(
        onGenerate: (call) =>
            call == 1 ? throw StateError('generator failed') : null,
      );
      late final EnLogger logger;
      logger = EnLogger(
        handlers: [handler],
        eventIdGenerator: generator,
        onError: (_, __, ___) {
          errorCount++;
          logger.error('from onError');
        },
      );
      logger
        ..info('a')
        ..info('b');
      await logger.close();

      expect(handler.messages, ['b']);
      expect(handler.eventIds, ['id-2']);
      expect(errorCount, 1);
      expect(generator.calls, 2);
    });

    test('should not recurse if the generator writes a log', () async {
      final handler = _RecordingHandler();
      late final EnLogger logger;
      final generator = _CountingGenerator(
        onGenerate: (_) => logger.debug('from generator'),
      );
      logger = EnLogger(handlers: [handler], eventIdGenerator: generator);
      // ignore: cascade_invocations, the generator needs logger to be assigned
      logger
        ..info('a')
        ..info('b');
      await logger.close();

      expect(handler.messages, ['a', 'b']);
      expect(handler.eventIds, ['id-1', 'id-2']);
      expect(generator.calls, 2);
    });
  });
}
