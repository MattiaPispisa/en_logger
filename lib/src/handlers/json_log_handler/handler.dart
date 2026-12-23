import 'dart:convert';

import 'package:en_logger/en_logger.dart';

/// {@template json_log_handler}
/// # JsonLogHandler
/// ## Description
/// Concrete implementation of [EnLoggerHandler].
///
/// Writes each log as one JSON object on one line, using [print] or a custom
/// callback.
///
/// The [prefixFormat] is ignored: the prefix is written as it is.
///
/// ## Example:
/// ```dart
/// final logger = EnLogger()..addHandler(JsonLogHandler());
/// logger.debug('a debug message');
/// ```
///
/// Extend the class and override [can] to filter by severity:
/// ```dart
/// class ErrorJsonLogHandler extends JsonLogHandler {
///   ErrorJsonLogHandler() : super.custom(printCallback: stderr.writeln);
///
///   @override
///   bool can({required Severity severity, String? prefix}) =>
///       severity.atLeastError;
/// }
/// ```
/// {@endtemplate}
///
/// ## JSON keys
/// {@macro en_logger_entry_json_keys}
class JsonLogHandler extends EnLoggerHandler {
  /// # Constructor
  /// ## Description
  /// Creates a new [JsonLogHandler] that writes using [print].
  ///
  /// {@macro json_log_handler}
  ///
  /// ## JSON keys
  /// {@macro en_logger_entry_json_keys}
  JsonLogHandler()
      // ignore: avoid_print
      : _printCallback = print;

  /// Creates a [JsonLogHandler] with a custom [printCallback].
  ///
  /// Use this constructor to redirect the lines to a different output,
  /// e.g. `stderr.writeln`.
  JsonLogHandler.custom({required PrintLogCallback printCallback})
      : _printCallback = printCallback;

  final PrintLogCallback _printCallback;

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
    final entry = EnLoggerEntry(
      message: message,
      severity: severity,
      timestamp: timestamp,
      eventId: eventId,
      tags: tags,
      sequenceNumber: sequenceNumber,
      prefix: prefix,
      error: error,
      stackTrace: stackTrace,
      data: data,
      isolateName: isolateName,
      callerInfo: callerInfo,
    );

    _printCallback(jsonEncode(entry.toJson()));
  }
}
