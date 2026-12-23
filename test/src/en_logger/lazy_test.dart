import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

void main() {
  setUpAll(() => registerFallbackValue(fallbackEntry));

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
              any(
                that: isEntry(
                  message: 'hy',
                  severity: Severity.debug,
                ),
              ),
            ),
          ).called(1);

          logger
            ..removeHandler(mockHandler)
            ..lazyCritical(() => 'error');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'error',
                  severity: Severity.critical,
                ),
              ),
            ),
          );

          logger
            ..addHandler(mockHandler)
            ..removeAllHandlers()
            ..lazyDebug(() => 'hy');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'hy',
                ),
              ),
            ),
          );

          logger
            ..addHandlers([mockHandler])
            ..lazyDebug(() => 'jo');

          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'jo',
                  severity: Severity.debug,
                ),
              ),
            ),
          ).called(1);

          logger
            ..removeHandlers([mockHandler])
            ..lazyDebug(() => 'no write');

          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'no write',
                  severity: Severity.debug,
                ),
              ),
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

          logger.lazyInfo(() => 'info');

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

          logger.lazyNormal(() => 'notice');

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

          logger.lazyWarning(() => 'warning');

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

          logger.lazyError(() => 'error');

          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'error',
                  severity: Severity.error,
                  prefix: null,
                  stackTrace: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          logger.lazyCritical(() => 'critical');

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

          logger.lazyAlert(() => 'alert');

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

          logger.lazyEmergency(() => 'emergency');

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
              any(
                that: isEntry(
                  message: 'lazy message',
                  severity: Severity.debug,
                ),
              ),
            ),
          ).called(1);
          verifyNever(
            () => secondMockHandler.write(
              any(
                that: isEntry(
                  message: 'lazy message',
                  severity: Severity.debug,
                ),
              ),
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
              any(
                that: isEntry(
                  message: 'lazy message',
                  severity: Severity.debug,
                ),
              ),
            ),
          ).called(1);
        },
      );
    },
  );
}
