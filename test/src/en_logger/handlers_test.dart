import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

class _NoOpEnHandler extends EnLoggerHandler {
  int writeCalledCount = 0;

  @override
  void write(EnLoggerEntry entry) {
    writeCalledCount++;
    return;
  }
}

void main() {
  setUpAll(() => registerFallbackValue(fallbackEntry));

  group(
    'EnLogger',
    () {
      test('should create correctly', () {
        expect(EnLogger.new, returnsNormally);
      });

      test('should "can" be default true', () async {
        final handler = _NoOpEnHandler();
        EnLogger()
          ..addHandler(handler)
          ..debug('debug');

        await Future<void>.delayed(Duration.zero);

        expect(handler.writeCalledCount, 1);
      });

      test(
        'should manage handlers correctly',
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
            ..debug('hy');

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
            ..critical('error');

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
            ..debug('hy');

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
            ..debug('jo');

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

          await Future<void>.delayed(Duration.zero);

          logger
            ..removeHandlers([mockHandler])
            ..debug('no write');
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
    },
  );
}
