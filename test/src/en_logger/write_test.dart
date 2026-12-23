import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

class _MockObject extends Mock implements Object {
  int toStringCalledCount = 0;

  @override
  String toString() {
    toStringCalledCount++;
    return super.toString();
  }
}

class _EntryHandler extends EnLoggerHandler {
  final List<EnLoggerEntry> entries = [];

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);
}

void main() {
  setUpAll(() => registerFallbackValue(fallbackEntry));

  group(
    'EnLogger',
    () {
      test('should toString() message only once', () async {
        registerFallbackValue(Severity.debug);

        final mockObject = _MockObject();

        final mockHandler = MockHandler();
        final secondMockHandler = MockHandler();

        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        when(
          () => secondMockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        EnLogger()
          ..addHandlers([mockHandler, secondMockHandler])
          ..debug(mockObject);

        await Future<void>.delayed(Duration.zero);

        expect(mockObject.toStringCalledCount, 1);
        verify(
          () => mockHandler.write(
            any(
              that: isEntry(
                severity: Severity.debug,
              ),
            ),
          ),
        ).called(1);
      });

      test(
        'should write with correct data',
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
            ..debug(
              'debug',
              prefix: 'prefix',
              data: [],
            );
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  stackTrace: null,
                  data: [],
                ),
              ),
            ),
          ).called(1);

          logger.info('info');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'info',
                  severity: Severity.informational,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.normal('notice');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'notice',
                  severity: Severity.notice,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.warning('warning');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'warning',
                  severity: Severity.warning,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.error(
            'error',
            error: Exception('error'),
          );
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'error',
                  severity: Severity.error,
                  prefix: null,
                  error: isA<Exception>().having(
                    (e) => e.toString(),
                    'toString',
                    contains('error'),
                  ),
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.critical('critical');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'critical',
                  severity: Severity.critical,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.alert('alert');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'alert',
                  severity: Severity.alert,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.emergency('emergency');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'emergency',
                  severity: Severity.emergency,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);
        },
      );

      test(
        'should handle EnLoggerData',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          final data = [
            const EnLoggerData(
              name: 'file.txt',
              content: '{count:3}',
              description: 'freezed serialized data',
            ),
          ];
          EnLogger()
            ..addHandler(mockHandler)
            ..debug(
              'debug',
              data: data,
            );
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: null,
                  stackTrace: null,
                  data: data,
                ),
              ),
            ),
          ).called(1);
        },
      );

      test('should preserve logs order (fifo)', () async {
        registerFallbackValue(Severity.debug);

        final firstLogCompleter = Completer<void>();
        final secondLogCompleter = Completer<void>();

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        EnLogger()
          ..addHandler(mockHandler)
          ..lazyDebug(
            () async {
              await firstLogCompleter.future;
              return 'debug';
            },
            prefix: 'prefix',
            dataProvider: () => [],
          )
          ..lazyInfo(() async {
            await secondLogCompleter.future;
            return 'info';
          });

        await Future<void>.delayed(Duration.zero);

        secondLogCompleter.complete();

        await Future<void>.delayed(Duration.zero);

        firstLogCompleter.complete();

        await Future<void>.delayed(Duration.zero);

        final verifications = verifyInOrder([
          () => mockHandler.write(
                captureAny(
                  that: isEntry(
                    message: 'debug',
                  ),
                ),
              ),
          () => mockHandler.write(
                captureAny(
                  that: isEntry(
                    message: 'info',
                  ),
                ),
              ),
        ]);

        verifyNever(
          () => mockHandler.write(any()),
        );

        final first = verifications[0].captured.single as EnLoggerEntry;
        final second = verifications[1].captured.single as EnLoggerEntry;
        expect(first.timestamp.compareTo(second.timestamp) <= 0, isTrue);
        expect(first.sequenceNumber < second.sequenceNumber, isTrue);
      });

      test('should pass the same entry to every handler', () async {
        final first = _EntryHandler();
        final second = _EntryHandler();
        final logger = EnLogger(handlers: [first, second])
          ..info('message', tags: {'key': 'value'});

        await logger.close();

        expect(first.entries.single.message, 'message');
        expect(second.entries.single, same(first.entries.single));
      });

      test('should pass an entry that cannot be modified', () async {
        const item = EnLoggerData(
          name: 'name',
          content: 'content',
          description: 'description',
        );
        final handler = _EntryHandler();
        final logger = EnLogger(handlers: [handler])
          ..info(
            'message',
            tags: {
              'key': 'value',
              'list': [1, 2],
            },
            data: [item],
          );

        await logger.close();

        final entry = handler.entries.single;
        final list = entry.tags['list'] as List<Object?>;
        expect(() => entry.tags['other'] = 'value', throwsUnsupportedError);
        expect(() => list.add(3), throwsUnsupportedError);
        expect(() => list[0] = 3, throwsUnsupportedError);
        expect(() => entry.data!.add(item), throwsUnsupportedError);
        expect(entry.tags, {
          'key': 'value',
          'list': [1, 2],
        });
        expect(entry.data, [same(item)]);
      });
    },
  );
}
