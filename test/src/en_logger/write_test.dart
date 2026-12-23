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

void main() {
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
            any(),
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
              'debug',
              prefix: 'prefix',
              severity: Severity.debug,
              data: [],
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.info('info');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'info',
              severity: Severity.informational,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.normal('notice');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'notice',
              severity: Severity.notice,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.warning('warning');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'warning',
              severity: Severity.warning,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.error(
            'error',
            error: Exception('error'),
          );
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'error',
              severity: Severity.error,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: isA<Exception>().having(
                (e) => e.toString(),
                'toString',
                contains('error'),
              ),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.critical('critical');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'critical',
              severity: Severity.critical,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.alert('alert');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'alert',
              severity: Severity.alert,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.emergency('emergency');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'emergency',
              severity: Severity.emergency,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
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
              'debug',
              severity: Severity.debug,
              data: data,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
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
                'debug',
                prefix: any(named: 'prefix'),
                severity: any(named: 'severity'),
                stackTrace: any(named: 'stackTrace'),
                timestamp: captureAny(named: 'timestamp'),
                eventId: any(named: 'eventId'),
                sequenceNumber: captureAny(named: 'sequenceNumber'),
                tags: any(named: 'tags'),
                data: any(named: 'data'),
                error: any(named: 'error'),
                callerInfo: any(named: 'callerInfo'),
                isolateName: any(named: 'isolateName'),
              ),
          () => mockHandler.write(
                'info',
                prefix: any(named: 'prefix'),
                severity: any(named: 'severity'),
                stackTrace: any(named: 'stackTrace'),
                timestamp: captureAny(named: 'timestamp'),
                eventId: any(named: 'eventId'),
                sequenceNumber: captureAny(named: 'sequenceNumber'),
                tags: any(named: 'tags'),
                data: any(named: 'data'),
                error: any(named: 'error'),
                callerInfo: any(named: 'callerInfo'),
                isolateName: any(named: 'isolateName'),
              ),
        ]);

        verifyNever(
          () => mockHandler.write(
            any(),
            prefix: any(named: 'prefix'),
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        );

        // captured order of named arguments is platform dependent
        final firstTimestamp =
            verifications[0].captured.whereType<DateTime>().single;
        final secondTimestamp =
            verifications[1].captured.whereType<DateTime>().single;
        expect(firstTimestamp.compareTo(secondTimestamp) <= 0, isTrue);

        final firstSequenceNumber =
            verifications[0].captured.whereType<int>().single;
        final secondSequenceNumber =
            verifications[1].captured.whereType<int>().single;
        expect(firstSequenceNumber < secondSequenceNumber, isTrue);
      });
    },
  );
}
