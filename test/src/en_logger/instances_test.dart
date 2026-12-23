import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

void main() {
  setUpAll(() => registerFallbackValue(fallbackEntry));

  group(
    'EnLogger',
    () {
      test(
        'should handle EnLogger instances correctly',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          final logger = EnLogger()..addHandler(mockHandler);

          // debug is called from a new instance with default prefix "prefix"
          logger.getConfiguredInstance(prefix: 'prefix').debug('debug');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          ).called(1);

          // no prefix is passed and there isn't a default one
          logger.debug('debug');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);
        },
      );

      test(
        'should handle EnLogger instances correctly'
        ' even without prefix override',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          final logger = EnLogger();

          // debug is called from a new instance with default prefix "prefix"
          logger.getConfiguredInstance()
            ..addHandler(mockHandler)
            ..debug('debug');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);

          // no prefix is passed and there isn't a default one
          logger.debug('debug');
          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: null,
                  data: null,
                ),
              ),
            ),
          );
        },
      );

      test(
        'should handle EnLogger instances correctly',
        () async {
          registerFallbackValue(Severity.debug);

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

          final logger = EnLogger()..addHandler(mockHandler);

          logger.getConfiguredInstance(prefix: 'prefix')
            ..addHandler(secondMockHandler)
            ..debug('debug');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          ).called(1);
          verify(
            () => secondMockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          ).called(1);

          // secondMockHandler is not available in the first logger
          logger.debug('debug');
          await Future<void>.delayed(Duration.zero);

          verifyNever(
            () => secondMockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          );
        },
      );

      test('should handle nested instances correctly', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger()..addHandler(mockHandler);

        final instance = logger.getConfiguredInstance(prefix: 'prefix')
          ..debug('debug');

        instance.getConfiguredInstance(prefix: 'prefix2').debug('debug2');
        await Future<void>.delayed(Duration.zero);

        verify(
          () => mockHandler.write(
            any(
              that: isEntry(
                message: 'debug',
                severity: Severity.debug,
                prefix: 'prefix',
                data: null,
              ),
            ),
          ),
        ).called(1);
        verify(
          () => mockHandler.write(
            any(
              that: isEntry(
                message: 'debug2',
                severity: Severity.debug,
                prefix: 'prefix2',
                data: null,
              ),
            ),
          ),
        ).called(1);
      });

      test(
        'should handle EnLogger instances correctly',
        () async {
          registerFallbackValue(Severity.debug);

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

          final logger = EnLogger()..addHandler(mockHandler);

          logger.getConfiguredInstance(prefix: 'prefix')
            ..addHandler(secondMockHandler)
            ..removeHandler(mockHandler)
            ..debug('debug');

          await Future<void>.delayed(Duration.zero);

          // test mockHandler is removed only from the new logger instance
          verifyNever(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          );
          verify(
            () => secondMockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: 'prefix',
                  data: null,
                ),
              ),
            ),
          ).called(1);

          // secondMockHandler is not available in the first logger
          logger.debug('debug');
          await Future<void>.delayed(Duration.zero);

          verify(
            () => mockHandler.write(
              any(
                that: isEntry(
                  message: 'debug',
                  severity: Severity.debug,
                  prefix: null,
                  data: null,
                ),
              ),
            ),
          ).called(1);
        },
      );
    },
  );
}
