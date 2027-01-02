import 'dart:async';
import 'dart:developer' as developer;

import 'package:en_logger/en_logger.dart';
import 'package:en_logger/src/ansi/ansi_support.dart';
import 'package:en_logger/src/ansi/message_formatter.dart';

export 'color.dart';
export 'configuration.dart';

/// DevLogHandler log callback
typedef DeveloperLogCallback = void Function(
  String message, {
  DateTime? time,
  int? sequenceNumber,
  int level,
  String name,
  Zone? zone,
  Object? error,
  StackTrace? stackTrace,
});

/// {@template dev_log_handler}
/// # DevLogHandler
/// ## Description
/// Concrete implementation of [EnLoggerHandler].
///
/// Writes messages to the developer console using [developer.log].
///
/// Supports color configuration per severity level and message filtering.
///
/// ## Example:
/// ```dart
/// final devLog = DevLogHandler()
///   ..configure({
///     Severity.notice: const DevLogColor.green(),
///   });
///
/// final logger = EnLogger()..addHandler(devLog);
/// logger.debug('a debug message');
/// ```
/// {@endtemplate}
class DevLogHandler extends EnLoggerHandler {
  /// # Constructor
  /// ## Description
  /// Creates a new [DevLogHandler] instance.
  ///
  /// ## Parameters
  /// {@template console_log_handler_parameters}
  /// [prefixFormat] - Format for displaying message prefixes.
  /// Defaults to [PrefixFormat.snakeSquare].
  ///
  /// [writeIfContains] - Optional list of strings. Messages will only be
  /// written if they contain at least one of these strings (OR logic).
  ///
  /// [writeIfNotContains] - Optional list of strings. Messages will only be
  /// written if they don't contain any of these strings
  /// (AND logic with [writeIfContains]).
  ///
  /// [useColors] - Whether to emit ANSI color codes. Defaults to `null`,
  /// which auto-detects support for the current environment (`false` on Web).
  /// {@endtemplate}
  ///
  /// {@macro en_logger_handler_id}
  ///
  /// {@macro dev_log_handler}
  factory DevLogHandler({
    PrefixFormat? prefixFormat,
    List<String>? writeIfContains,
    List<String>? writeIfNotContains,
    bool? useColors,
    String? handlerId,
  }) {
    return DevLogHandler._(
      prefixFormat: prefixFormat,
      writeIfContains: writeIfContains,
      writeIfNotContains: writeIfNotContains,
      useColors: useColors,
      handlerId: handlerId,
      logCallback: developer.log,
    );
  }

  /// Creates a [DevLogHandler] with a custom [logCallback].
  ///
  /// Use this factory when you need to customize how log messages are written,
  /// for example, to capture logs for testing or redirect them to a different
  /// output.
  factory DevLogHandler.custom({
    required DeveloperLogCallback logCallback,
    PrefixFormat? prefixFormat,
    List<String>? writeIfContains,
    List<String>? writeIfNotContains,
    bool? useColors,
    String? handlerId,
  }) {
    return DevLogHandler._(
      prefixFormat: prefixFormat,
      writeIfContains: writeIfContains,
      writeIfNotContains: writeIfNotContains,
      useColors: useColors,
      handlerId: handlerId,
      logCallback: logCallback,
    );
  }

  DevLogHandler._({
    required DeveloperLogCallback logCallback,
    this.writeIfContains,
    this.writeIfNotContains,
    PrefixFormat? prefixFormat,
    bool? useColors,
    super.handlerId,
  })  : _logCallback = logCallback,
        _useColors = useColors ?? supportsAnsiColors,
        super(
          prefixFormat: prefixFormat ?? const PrefixFormat.snakeSquare(),
        );

  final DevLogColorConfiguration _configuration = DevLogColorConfiguration();

  final DeveloperLogCallback _logCallback;

  /// Whether ANSI color codes are emitted.
  final bool _useColors;

  /// {@template console_log_handler_write_if_contains}
  /// Write text only if it contains one of the strings in this list (OR logic).
  ///
  /// If set, messages will only be written if they contain at least one
  /// of the strings in this list.
  /// {@endtemplate}
  final List<String>? writeIfContains;

  /// {@template console_log_handler_write_if_not_contains}
  /// Write text only if it doesn't contain any of the strings in this list.
  ///
  /// If set, messages will only be written if they don't contain any
  /// of the strings in this list. This works in conjunction with
  /// [writeIfContains] (AND logic).
  /// {@endtemplate}
  final List<String>? writeIfNotContains;

  /// Configures dev log colors for severity levels.
  ///
  /// {@template console_log_handler_configure}
  /// Updates the color configuration for the specified severity levels.
  /// Severity levels not in [configuration] will keep their default colors.
  ///
  /// [configuration] - Map of severity levels to their corresponding colors.
  /// {@endtemplate}
  ///
  /// Example:
  /// ```dart
  /// final devLog = DevLogHandler();
  /// devLog.configure({
  ///   Severity.informational: const DevLogColor.magenta(),
  ///   Severity.debug: const DevLogColor.custom(schema: '\x1B[38m'),
  /// });
  /// ```
  void configure(Map<Severity, DevLogColor> configuration) {
    _configuration.setSeverityColors(configuration);
  }

  @override
  void write(EnLoggerEntry entry) {
    final prefix = entry.prefix;
    final formattedPrefix = (prefixFormat != null && prefix != null)
        ? prefixFormat!.format(prefix)
        : null;

    final prettyMessage = formatConsoleMessage(
      message: entry.message,
      colorSchema: _configuration.getColor(entry.severity).schema,
      useColors: _useColors,
      formattedPrefix: formattedPrefix,
    );

    if (writeIfContains != null &&
        !writeIfContains!.any(prettyMessage.contains)) {
      return;
    }

    if (writeIfNotContains != null &&
        writeIfNotContains!.any(prettyMessage.contains)) {
      return;
    }

    _logCallback(
      prettyMessage,
      time: entry.timestamp,
      sequenceNumber: entry.sequenceNumber,
      level: entry.severity.level,
      stackTrace: entry.stackTrace,
      error: entry.error,
    );
  }
}
