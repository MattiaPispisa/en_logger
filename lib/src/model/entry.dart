import 'package:en_logger/en_logger.dart';

/// {@template en_logger_entry}
/// # EnLoggerEntry
/// ## Description
/// A single log event, received by [EnLoggerHandler.write].
///
/// [EnLogger] creates one entry per log and passes it to all the handlers:
/// its [tags], the lists inside them and its [data] can't be modified.
/// The constructor keeps the collections it receives as they are.
///
/// Use [toJson] to get a representation that can be encoded with `jsonEncode`.
///
/// A minor release may add optional fields: for this reason the class cannot be
/// extended or implemented.
///
/// ## Example:
/// ```dart
/// final entry = EnLoggerEntry(
///   message: 'API call failed',
///   severity: Severity.error,
///   timestamp: DateTime.now(),
///   eventId: 'id',
///   tags: {'user': 'guest'},
///   sequenceNumber: 0,
/// );
///
/// print(jsonEncode(entry.toJson()));
/// ```
/// {@endtemplate}
final class EnLoggerEntry {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerEntry] instance.
  ///
  /// Each parameter is described on the field with the same name.
  ///
  /// {@macro en_logger_entry}
  const EnLoggerEntry({
    required this.message,
    required this.severity,
    required this.timestamp,
    required this.eventId,
    required this.tags,
    required this.sequenceNumber,
    this.prefix,
    this.error,
    this.stackTrace,
    this.data,
    this.isolateName,
    this.callerInfo,
  });

  /// The content to show (already resolved; lazy evaluation is done at logger
  /// level when [EnLoggerHandler.can] is true for at least one handler).
  final String message;

  /// The severity level of the log message.
  final Severity severity;

  /// The exact [DateTime] when the log event was generated.
  /// Captured immediately upon method call,
  /// **before any async queueing or processing**.
  final DateTime timestamp;

  /// A unique identifier (UUID v4) for this specific log event.
  final String eventId;

  /// Additional tags attached to the log message. Empty if there are none.
  final Map<String, dynamic> tags;

  /// A globally incrementing counter starting from 0.
  /// Guarantees the absolute chronological creation order of logs
  /// within the app lifecycle.
  final int sequenceNumber;

  /// Optional message prefix, not formatted.
  /// May be formatted according to [EnLoggerHandler.prefixFormat] if set.
  final String? prefix;

  /// Optional error object associated with the log message.
  final Object? error;

  /// Optional stack trace associated with the log message.
  /// Typically provided for error-level messages.
  final StackTrace? stackTrace;

  /// Optional list of additional data relating to the message.
  final List<EnLoggerData>? data;

  /// The name of the isolate where the log was generated.
  /// `null` on platforms without isolates (e.g. Web).
  final String? isolateName;

  /// The exact location in the source code where the log was emitted.
  /// `null` unless `includeCallerInfo` is enabled on the logger.
  /// Not available on Web (always `null`).
  final String? callerInfo;

  /// Converts the entry to a map that `jsonEncode` accepts.
  ///
  /// {@template en_logger_entry_json_keys}
  /// The keys, in this order:
  ///
  /// - `timestamp`: UTC time in ISO 8601 format.
  /// - `severity`: the [Severity] name, e.g. `error`.
  /// - `message`
  /// - `prefix`: not formatted. Left out when `null`.
  /// - `error`: the error as a string. Left out when `null`.
  /// - `stackTrace`: the stack trace as a string. Left out when `null`.
  /// - `tags`: an object. Left out when empty.
  /// - `data`: a list of objects with `name`, `description` and `content`.
  ///   Left out when `null` or empty.
  /// - `eventId`
  /// - `sequenceNumber`
  /// - `isolateName`: left out when `null`.
  /// - `callerInfo`: left out when `null`.
  /// {@endtemplate}
  ///
  /// Tag values that are not `null`, `String`, `bool`, a finite number or an
  /// iterable of these are converted with `toString()`.
  Map<String, Object?> toJson() {
    final data = this.data;

    return {
      'timestamp': timestamp.toUtc().toIso8601String(),
      'severity': severity.name,
      'message': message,
      if (prefix != null) 'prefix': prefix,
      if (error != null) 'error': error.toString(),
      if (stackTrace != null) 'stackTrace': stackTrace.toString(),
      if (tags.isNotEmpty)
        'tags': {
          for (final tag in tags.entries) tag.key: _jsonValue(tag.value),
        },
      if (data != null && data.isNotEmpty)
        'data': [
          for (final item in data)
            {
              'name': item.name,
              'description': item.description,
              'content': item.content,
            },
        ],
      'eventId': eventId,
      'sequenceNumber': sequenceNumber,
      if (isolateName != null) 'isolateName': isolateName,
      if (callerInfo != null) 'callerInfo': callerInfo,
    };
  }

  static Object? _jsonValue(Object? value) {
    if (value == null ||
        value is String ||
        value is bool ||
        (value is num && value.isFinite)) {
      return value;
    }
    if (value is Iterable) {
      return [for (final Object? item in value) _jsonValue(item)];
    }
    return value.toString();
  }
}
