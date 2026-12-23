import 'dart:async';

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
        'should callerInfo match the exact line of execution',
        () async {
          registerFallbackValue(Severity.debug);

          final mockHandler = MockHandler();
          final completer = Completer<void>();

          when(
            () => mockHandler.can(
              severity: any(named: 'severity'),
              prefix: any(named: 'prefix'),
            ),
          ).thenReturn(true);

          EnLogger(includeCallerInfo: true)
            ..addHandler(mockHandler)
            ..lazyDebug(() async {
              await completer.future;
              return 'lazyDebug';
            });

          await Future<void>.delayed(Duration.zero);
          completer.complete();
          await Future<void>.delayed(Duration.zero);

          final verification = verify(
            () => mockHandler.write(
              captureAny(
                that: isEntry(
                  message: 'lazyDebug',
                ),
              ),
            ),
          )..called(1);

          final callerInfo =
              (verification.captured.first as EnLoggerEntry).callerInfo;
          expect(
            callerInfo,
            contains(
              'en_logger/test/src/en_logger/caller_info_test.dart:33',
            ),
          );
          // callerInfo relies on the VM stack trace format
        },
        testOn: 'vm',
      );

      test('should callerInfo be null if disabled', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        final completer = Completer<void>();

        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        EnLogger(includeCallerInfo: false)
          ..addHandler(mockHandler)
          ..lazyDebug(() async {
            await completer.future;
            return 'lazyDebug';
          });

        await Future<void>.delayed(Duration.zero);
        completer.complete();
        await Future<void>.delayed(Duration.zero);

        final verification = verify(
          () => mockHandler.write(
            captureAny(
              that: isEntry(
                message: 'lazyDebug',
              ),
            ),
          ),
        )..called(1);

        final callerInfo =
            (verification.captured.first as EnLoggerEntry).callerInfo;
        expect(callerInfo, isNull);
      });
    },
  );
}
