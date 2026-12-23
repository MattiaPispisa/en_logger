import 'dart:async';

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
              'lazyDebug',
              prefix: any(named: 'prefix'),
              severity: any(named: 'severity'),
              stackTrace: any(named: 'stackTrace'),
              timestamp: any(named: 'timestamp'),
              eventId: any(named: 'eventId'),
              sequenceNumber: any(named: 'sequenceNumber'),
              tags: any(named: 'tags'),
              data: any(named: 'data'),
              error: any(named: 'error'),
              callerInfo: captureAny(named: 'callerInfo'),
              isolateName: any(named: 'isolateName'),
            ),
          )..called(1);

          final callerInfo = verification.captured.first;
          expect(
            callerInfo,
            contains(
              'en_logger/test/src/en_logger/caller_info_test.dart:31',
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
            'lazyDebug',
            prefix: any(named: 'prefix'),
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: any(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: captureAny(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        )..called(1);

        final callerInfo = verification.captured.first;
        expect(callerInfo, isNull);
      });
    },
  );
}
