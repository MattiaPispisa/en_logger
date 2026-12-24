import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';

class MockHandler extends Mock implements EnLoggerHandler {}

/// Fallback for `any()` and `captureAny()` on [EnLoggerHandler.write].
///
/// Register it with `registerFallbackValue`: [EnLoggerEntry] can't be mocked.
final fallbackEntry = EnLoggerEntry(
  message: 'fallback',
  severity: Severity.debug,
  timestamp: DateTime.utc(2025),
  eventId: 'fallback',
  tags: const {},
  sequenceNumber: 0,
);

/// Matches an [EnLoggerEntry] by its fields: each argument is a value or
/// a [Matcher].
///
/// A field left out is not checked, while `null` requires it to be `null`.
Matcher isEntry({
  Object? message = anything,
  Object? severity = anything,
  Object? timestamp = anything,
  Object? eventId = anything,
  Object? tags = anything,
  Object? sequenceNumber = anything,
  Object? prefix = anything,
  Object? error = anything,
  Object? stackTrace = anything,
  Object? data = anything,
  Object? isolateName = anything,
  Object? callerInfo = anything,
  Object? traceContext = anything,
}) {
  return isA<EnLoggerEntry>()
      .having((e) => e.message, 'message', message)
      .having((e) => e.severity, 'severity', severity)
      .having((e) => e.timestamp, 'timestamp', timestamp)
      .having((e) => e.eventId, 'eventId', eventId)
      .having((e) => e.tags, 'tags', tags)
      .having((e) => e.sequenceNumber, 'sequenceNumber', sequenceNumber)
      .having((e) => e.prefix, 'prefix', prefix)
      .having((e) => e.error, 'error', error)
      .having((e) => e.stackTrace, 'stackTrace', stackTrace)
      .having((e) => e.data, 'data', data)
      .having((e) => e.isolateName, 'isolateName', isolateName)
      .having((e) => e.callerInfo, 'callerInfo', callerInfo)
      .having((e) => e.traceContext, 'traceContext', traceContext);
}
