import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

class _NoOpEnHandler extends EnLoggerHandler {
  int writeCalledCount = 0;

  @override
  void write(
    String message, {
    required Severity severity,
    required DateTime timestamp,
    required String eventId,
    required Map<String, dynamic> tags,
    required int sequenceNumber,
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    String? isolateName,
    String? callerInfo,
  }) {
    writeCalledCount++;
    return;
  }
}

void main() {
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
            ..critical('error');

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
            ..debug('hy');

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
            ..debug('jo');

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

          await Future<void>.delayed(Duration.zero);

          logger
            ..removeHandlers([mockHandler])
            ..debug('no write');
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
    },
  );
}
