import 'dart:math' as math;

import 'package:en_logger/en_logger.dart';

/// {@template en_logger_event_id_generator}
/// # EnLoggerEventIdGenerator
/// ## Description
/// Generates the [EnLoggerEntry.eventId] of the logs.
///
/// Implement it to use your own ids and provide it to [EnLogger].
/// The default is [EnLoggerUuidV4Generator].
///
/// ## Example:
/// ```dart
/// class SessionEventIdGenerator implements EnLoggerEventIdGenerator {
///   SessionEventIdGenerator(this.sessionId);
///
///   final String sessionId;
///   int _count = 0;
///
///   @override
///   String generate() => '$sessionId-${_count++}';
/// }
///
/// final logger = EnLogger(
///   handlers: [PrintLogHandler()],
///   eventIdGenerator: SessionEventIdGenerator('session-id'),
/// );
/// ```
/// {@endtemplate}
// ignore: one_member_abstracts, an interface that users implement
abstract interface class EnLoggerEventIdGenerator {
  /// Returns the id of a new log event.
  ///
  /// Called synchronously for each written log: it should be fast, and each
  /// id must be unique.
  ///
  /// If it throws, the log is not written and the error is reported to the
  /// `onError` callback of the logger.
  String generate();
}

/// {@template en_logger_uuid_v4_generator}
/// # EnLoggerUuidV4Generator
/// ## Description
/// Generates random UUIDs (version 4), using a cryptographically secure
/// source of random numbers.
///
/// It is the default [EnLoggerEventIdGenerator] of [EnLogger].
///
/// ## Example:
/// ```dart
/// const EnLoggerUuidV4Generator().generate();
/// // e.g. 110ec58a-a0f2-4ac4-8393-c866d813b8d1
/// ```
/// {@endtemplate}
final class EnLoggerUuidV4Generator implements EnLoggerEventIdGenerator {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerUuidV4Generator] instance.
  ///
  /// {@macro en_logger_uuid_v4_generator}
  const EnLoggerUuidV4Generator();

  @override
  String generate() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).toList();

    return '${hex.sublist(0, 4).join()}-'
        '${hex.sublist(4, 6).join()}-'
        '${hex.sublist(6, 8).join()}-'
        '${hex.sublist(8, 10).join()}-'
        '${hex.sublist(10, 16).join()}';
  }
}
