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
class JsonLogHandler extends EnLoggerHandler {
  /// # Constructor
  /// ## Description
  /// Creates a new [JsonLogHandler] that writes using [print].
  ///
  /// {@macro json_log_handler}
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
