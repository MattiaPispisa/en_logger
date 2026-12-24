import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

class _RecordingHandler extends EnLoggerHandler {
  _RecordingHandler({super.handlerId, this.canWrite = true});

  final bool canWrite;

  /// Severities [can] has been called with.
  final List<Severity> canCalls = [];

  final List<EnLoggerEntry> entries = [];

  int closeCalls = 0;

  List<String> get messages => [for (final e in entries) e.message];

  List<Severity> get severities => [for (final e in entries) e.severity];

  @override
  bool can({required Severity severity, String? prefix}) {
    canCalls.add(severity);
    return canWrite;
  }

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);

  @override
  void onClose() => closeCalls++;
}

/// Generates `id-1`, `id-2`, ...
class _CountingGenerator implements EnLoggerEventIdGenerator {
  int calls = 0;

  @override
  String generate() => 'id-${++calls}';
}

const _off = EnLoggerConfig(enabled: false);

const _aOff = EnLoggerConfig(
  handlers: {'a': EnLoggerHandlerConfig(enabled: false)},
);

/// Writes a log for each severity, from the most critical one.
void _logAll(EnLogger logger) {
  logger
    ..emergency('emergency')
    ..alert('alert')
    ..critical('critical')
    ..error('error')
    ..warning('warning')
    ..normal('normal')
    ..info('info')
    ..debug('debug');
}

const _upToWarning = [
  Severity.emergency,
  Severity.alert,
  Severity.critical,
  Severity.error,
  Severity.warning,
];

void main() {
  group('EnLogger config', () {
    late _RecordingHandler a;
    late _RecordingHandler b;
    late _RecordingHandler anonymous;

    setUp(() {
      a = _RecordingHandler(handlerId: 'a');
      b = _RecordingHandler(handlerId: 'b');
      anonymous = _RecordingHandler();
    });

    group('initial value', () {
      test('should not filter anything by default', () async {
        final logger = EnLogger(handlers: [a, anonymous]);

        expect(logger.config.enabled, isTrue);
        expect(logger.config.minSeverity, isNull);
        expect(logger.config.handlers, isEmpty);

        _logAll(logger);
        await logger.close();

        expect(a.severities, Severity.values);
        expect(anonymous.severities, Severity.values);
      });

      test('should be applied from the first log', () async {
        final logger = EnLogger(handlers: [a, b], config: _aOff)..info('first');
        await logger.close();

        expect(logger.config, same(_aOff));
        expect(a.messages, isEmpty);
        expect(b.messages, ['first']);
      });
    });

    group('enabled', () {
      test('should turn off all the handlers', () async {
        final logger = EnLogger(handlers: [a, anonymous], config: _off);
        _logAll(logger);
        await logger.close();

        expect(a.entries, isEmpty);
        expect(anonymous.entries, isEmpty);
      });

      test('should turn on a handler when the global value is off', () async {
        final logger = EnLogger(
          handlers: [a, b],
          config: const EnLoggerConfig(
            enabled: false,
            handlers: {'a': EnLoggerHandlerConfig(enabled: true)},
          ),
        )..info('message');
        await logger.close();

        expect(a.messages, ['message']);
        expect(b.messages, isEmpty);
      });
    });

    group('minSeverity', () {
      test('should keep the severity itself and the more critical ones',
          () async {
        final logger = EnLogger(
          handlers: [a, anonymous],
          config: const EnLoggerConfig(minSeverity: Severity.warning),
        );
        _logAll(logger);
        await logger.close();

        expect(a.severities, _upToWarning);
        expect(anonymous.severities, _upToWarning);
      });

      test('should be overridden by the value of the handler', () async {
        final logger = EnLogger(
          handlers: [a, b, anonymous],
          config: const EnLoggerConfig(
            minSeverity: Severity.warning,
            handlers: {
              'a': EnLoggerHandlerConfig(minSeverity: Severity.debug),
              'b': EnLoggerHandlerConfig(minSeverity: Severity.emergency),
            },
          ),
        );
        _logAll(logger);
        await logger.close();

        expect(a.severities, Severity.values);
        expect(b.severities, [Severity.emergency]);
        expect(anonymous.severities, _upToWarning);
      });
    });

    group('inheritance', () {
      test('should use the global minSeverity if only enabled is set',
          () async {
        final logger = EnLogger(
          handlers: [a],
          config: const EnLoggerConfig(
            enabled: false,
            minSeverity: Severity.warning,
            handlers: {'a': EnLoggerHandlerConfig(enabled: true)},
          ),
        );
        _logAll(logger);
        await logger.close();

        expect(a.severities, _upToWarning);
      });

      test('should use the global enabled if only minSeverity is set',
          () async {
        const handlers = {
          'a': EnLoggerHandlerConfig(minSeverity: Severity.warning),
        };
        final logger = EnLogger(
          handlers: [a],
          config: const EnLoggerConfig(enabled: false, handlers: handlers),
        );
        _logAll(logger);
        logger.applyConfig(const EnLoggerConfig(handlers: handlers));
        _logAll(logger);
        await logger.close();

        expect(a.severities, _upToWarning);
      });
    });

    group('handler ids', () {
      test(
          'should use the global values for a handler without id '
          'or not listed', () async {
        final logger = EnLogger(
          handlers: [a, b, anonymous],
          config: const EnLoggerConfig(
            minSeverity: Severity.warning,
            handlers: {'a': EnLoggerHandlerConfig(enabled: false)},
          ),
        );
        _logAll(logger);
        await logger.close();

        expect(a.entries, isEmpty);
        expect(b.severities, _upToWarning);
        expect(anonymous.severities, _upToWarning);
      });

      test('should use the same values for the handlers with the same id',
          () async {
        final otherA = _RecordingHandler(handlerId: 'a');
        final logger = EnLogger(handlers: [a, otherA, b], config: _aOff)
          ..info('message');
        await logger.close();

        expect(a.entries, isEmpty);
        expect(otherA.entries, isEmpty);
        expect(b.messages, ['message']);
      });

      test('should ignore the ids without a handler', () async {
        final logger = EnLogger(
          handlers: [a, anonymous],
          config: const EnLoggerConfig(
            handlers: {'unknown': EnLoggerHandlerConfig(enabled: false)},
          ),
        )..info('message');
        await logger.close();

        expect(a.messages, ['message']);
        expect(anonymous.messages, ['message']);
      });
    });

    group('can', () {
      test('should win over the config when it returns false', () async {
        final handler = _RecordingHandler(handlerId: 'a', canWrite: false);
        final logger = EnLogger(
          handlers: [handler],
          config: const EnLoggerConfig(
            handlers: {
              'a': EnLoggerHandlerConfig(
                enabled: true,
                minSeverity: Severity.debug,
              ),
            },
          ),
        )..info('message');
        await logger.close();

        expect(handler.canCalls, [Severity.informational]);
        expect(handler.entries, isEmpty);
      });

      test('should not be called for a log excluded by the config', () async {
        final logger = EnLogger(
          handlers: [a, b],
          config: const EnLoggerConfig(
            minSeverity: Severity.error,
            handlers: {'b': EnLoggerHandlerConfig(enabled: false)},
          ),
        )
          ..info('excluded')
          ..error('written');
        await logger.close();

        expect(a.canCalls, [Severity.error]);
        expect(b.canCalls, isEmpty);
      });
    });

    group('applyConfig', () {
      test('should turn a handler off and on again', () async {
        final logger = EnLogger(handlers: [a, b])
          ..info('1')
          ..applyConfig(_aOff)
          ..info('2')
          ..applyConfig(const EnLoggerConfig())
          ..info('3');
        await logger.close();

        expect(a.messages, ['1', '3']);
        expect(b.messages, ['1', '2', '3']);
      });

      test('should replace the previous config without merging it', () async {
        const next = EnLoggerConfig(
          handlers: {'b': EnLoggerHandlerConfig(enabled: false)},
        );
        final logger = EnLogger(
          handlers: [a, b],
          config: const EnLoggerConfig(
            minSeverity: Severity.error,
            handlers: {'a': EnLoggerHandlerConfig(enabled: false)},
          ),
        )
          ..applyConfig(next)
          ..debug('message');
        await logger.close();

        expect(logger.config, same(next));
        expect(a.messages, ['message']);
        expect(b.messages, isEmpty);
      });

      test('should apply a config read from JSON', () async {
        final logger = EnLogger(handlers: [a, b])
          ..applyConfig(
            EnLoggerConfig.fromJson(const {
              'minSeverity': 'warning',
              'handlers': {
                'a': {'minSeverity': 'debug'},
              },
            }),
          );
        _logAll(logger);
        await logger.close();

        expect(a.severities, Severity.values);
        expect(b.severities, _upToWarning);
      });

      test(
          'should apply to the parent and to the existing and future instances '
          'when called on a child', () async {
        final parent = EnLogger(handlers: [a]);
        final child = parent.getConfiguredInstance(prefix: 'child');
        final sibling = parent.getConfiguredInstance(prefix: 'sibling');
        final grandchild = child.getConfiguredInstance(prefix: 'grandchild');

        child.applyConfig(_off);
        final future = parent.getConfiguredInstance(prefix: 'future');

        final family = [parent, child, sibling, grandchild, future];
        for (final logger in family) {
          expect(logger.config, same(_off));
          logger.info('excluded');
        }

        parent.applyConfig(const EnLoggerConfig());
        for (final logger in family) {
          logger.info('written');
        }
        await parent.close();

        expect(a.messages, List.filled(family.length, 'written'));
      });

      test('should not affect the loggers created separately', () async {
        final other = EnLogger(handlers: [b])..info('1');
        final logger = EnLogger(handlers: [a])
          ..applyConfig(_off)
          ..info('2');
        other.info('3');
        await logger.close();
        await other.close();

        expect(a.messages, isEmpty);
        expect(b.messages, ['1', '3']);
      });

      test('should not affect the logs already accepted', () async {
        final logger = EnLogger(handlers: [a])
          ..info('accepted')
          ..lazyInfo(() async => 'accepted lazy');
        expect(a.entries, isEmpty, reason: 'the writes are still pending');

        logger
          ..applyConfig(_off)
          ..info('excluded');
        await logger.close();

        expect(a.messages, ['accepted', 'accepted lazy']);
      });
    });

    test(
        'should not evaluate the lazy message nor use an event id and a '
        'sequence number if all the handlers are excluded', () async {
      var evaluations = 0;
      final generator = _CountingGenerator();
      final logger = EnLogger(
        handlers: [a, b],
        eventIdGenerator: generator,
      )
        ..info('first')
        ..applyConfig(_off)
        ..lazyInfo(() {
          evaluations++;
          return 'excluded';
        })
        ..applyConfig(const EnLoggerConfig())
        ..info('second');
      await logger.close();

      expect(evaluations, 0);
      expect(generator.calls, 2);
      expect(a.messages, ['first', 'second']);
      expect(
        a.entries.last.sequenceNumber,
        a.entries.first.sequenceNumber + 1,
      );
    });

    test('should still call onClose on a handler turned off', () async {
      final logger = EnLogger(handlers: [a], config: _off)..info('message');
      await logger.close();

      expect(a.entries, isEmpty);
      expect(a.closeCalls, 1);
    });
  });
}
