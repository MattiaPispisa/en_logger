import 'package:en_logger/en_logger.dart';

/// {@template en_logger_entry}
/// # EnLoggerEntry
/// ## Description
/// A single log event: every value received by [EnLoggerHandler.write],
/// kept as it is.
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
  /// The parameters are the same as [EnLoggerHandler.write], all named.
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

  /// The content of the log message.
  final String message;

  /// The severity level of the log message.
  final Severity severity;

  /// When the log event was generated.
  final DateTime timestamp;

  /// Unique identifier of the log event.
  final String eventId;

  /// Additional tags attached to the log message.
  final Map<String, dynamic> tags;

  /// Creation order of the log within the app lifecycle.
  final int sequenceNumber;

  /// Message prefix, not formatted.
  final String? prefix;

  /// Error object associated with the log message.
  final Object? error;

  /// Stack trace associated with the log message.
  final StackTrace? stackTrace;

  /// Additional data relating to the message.
  final List<EnLoggerData>? data;

  /// Name of the isolate where the log was generated.
  final String? isolateName;

  /// Location in the source code where the log was emitted.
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
