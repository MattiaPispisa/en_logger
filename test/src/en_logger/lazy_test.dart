import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

void main() {
  group(
    'EnLogger',
    () {
      test(
        'should manage lazy handlers correctly',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          final logger = EnLogger(handlers: [mockHandler])
            ..lazyDebug(() => 'hy');

          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'hy',
              prefix: any(named: 'prefix'),
              stackTrace: any(named: 'stackTrace'),
              severity: Severity.debug,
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

          logger
            ..removeHandler(mockHandler)
            ..lazyCritical(() => 'error');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              'error',
              prefix: any(named: 'prefix'),
              stackTrace: any(named: 'stackTrace'),
              severity: Severity.critical,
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

          logger
            ..addHandler(mockHandler)
            ..removeAllHandlers()
            ..lazyDebug(() => 'hy');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              'hy',
              prefix: any(named: 'prefix'),
              stackTrace: any(named: 'stackTrace'),
              severity: any(named: 'severity'),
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

          logger
            ..addHandlers([mockHandler])
            ..lazyDebug(() => 'jo');

          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'jo',
              prefix: any(named: 'prefix'),
              stackTrace: any(named: 'stackTrace'),
              severity: Severity.debug,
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

          logger
            ..removeHandlers([mockHandler])
            ..lazyDebug(() => 'no write');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              'no write',
              prefix: any(named: 'prefix'),
              stackTrace: any(named: 'stackTrace'),
              severity: Severity.debug,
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
        },
      );

      test(
        'should lazy write with correct data',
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
            ..lazyDebug(
              () => 'debug',
              prefix: 'prefix',
              dataProvider: () => [],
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

          logger.lazyInfo(() => 'info');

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

          logger.lazyNormal(() => 'notice');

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

          logger.lazyWarning(() => 'warning');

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

          logger.lazyError(() => 'error');

          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              'error',
              severity: Severity.error,
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              error: any(named: 'error'),
              callerInfo: any(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          ).called(1);

          logger.lazyCritical(() => 'critical');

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

          logger.lazyAlert(() => 'alert');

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

          logger.lazyEmergency(() => 'emergency');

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
        'lazy message are evaluated only if needed and only once',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          final secondMockHandler = MockHandler();

          var calledCount = 0;

          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(false);

          when(
            () => secondMockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(false);

          final logger = EnLogger()
            ..addHandlers([mockHandler, secondMockHandler])
            ..lazyDebug(() {
              calledCount++;
              return 'lazy message';
            });

          await Future<void>.delayed(Duration.zero);

          expect(calledCount, 0);

          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          logger.lazyDebug(() {
            calledCount++;
            return 'lazy message';
          });

          await Future<void>.delayed(Duration.zero);

          expect(calledCount, 1);
          verify(
            () => mockHandler.write(
              'lazy message',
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
          verifyNever(
            () => secondMockHandler.write(
              'lazy message',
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
          );

          calledCount = 0;

          when(
            () => secondMockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          logger.lazyDebug(() {
            calledCount++;
            return 'lazy message';
          });

          await Future<void>.delayed(Duration.zero);

          expect(calledCount, 1);
          verify(
            () => secondMockHandler.write(
              'lazy message',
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
        },
      );
    },
  );
}
