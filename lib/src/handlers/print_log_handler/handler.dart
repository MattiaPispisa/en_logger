import 'package:en_logger/en_logger.dart';
import 'package:en_logger/src/ansi/ansi_support.dart';
import 'package:en_logger/src/ansi/message_formatter.dart';

/// PrintLogHandler print callback signature.
typedef PrintLogCallback = void Function(Object? object);

/// {@template print_log_handler}
/// # PrintLogHandler
/// ## Description
/// Concrete implementation of [EnLoggerHandler].
///
/// Writes messages to the console using [print].
///
/// Useful in contexts where `dart:developer`'s `log` is not ideal, such as
/// CLI tools, scripts, and tests.
///
/// Supports color configuration per severity level and message filtering,
/// same as [DevLogHandler].
///
/// ## Example:
/// ```dart
/// final printLog = PrintLogHandler()
///   ..configure({
///     Severity.notice: const DevLogColor.green(),
///   });
///
/// final logger = EnLogger()..addHandler(printLog);
/// logger.debug('a debug message');
/// ```
/// {@endtemplate}
class PrintLogHandler extends EnLoggerHandler {
  /// # Constructor
  /// ## Description
  /// Creates a new [PrintLogHandler] instance.
  ///
  /// ## Parameters
  /// {@macro console_log_handler_parameters}
  ///
  /// {@macro en_logger_handler_id}
  ///
  /// {@macro print_log_handler}
  factory PrintLogHandler({
    PrefixFormat? prefixFormat,
    List<String>? writeIfContains,
    List<String>? writeIfNotContains,
    bool? useColors,
    String? handlerId,
  }) {
    return PrintLogHandler._(
      prefixFormat: prefixFormat,
      writeIfContains: writeIfContains,
      writeIfNotContains: writeIfNotContains,
      useColors: useColors,
      handlerId: handlerId,
      // ignore: avoid_print
      printCallback: print,
    );
  }

  /// Creates a [PrintLogHandler] with a custom [printCallback].
  ///
  /// Use this factory when you need to customize how log messages are
  /// written, for example, to capture logs for testing or redirect them
  /// to a different output.
  factory PrintLogHandler.custom({
    required PrintLogCallback printCallback,
    PrefixFormat? prefixFormat,
    List<String>? writeIfContains,
    List<String>? writeIfNotContains,
    bool? useColors,
    String? handlerId,
  }) {
    return PrintLogHandler._(
      prefixFormat: prefixFormat,
      writeIfContains: writeIfContains,
      writeIfNotContains: writeIfNotContains,
      useColors: useColors,
      handlerId: handlerId,
      printCallback: printCallback,
    );
  }

  PrintLogHandler._({
    required PrintLogCallback printCallback,
    this.writeIfContains,
    this.writeIfNotContains,
    PrefixFormat? prefixFormat,
    bool? useColors,
    super.handlerId,
  })  : _printCallback = printCallback,
        _useColors = useColors ?? supportsAnsiColors,
        super(
          prefixFormat: prefixFormat ?? const PrefixFormat.snakeSquare(),
        );

  final DevLogColorConfiguration _configuration = DevLogColorConfiguration();

  final PrintLogCallback _printCallback;

  /// Whether ANSI color codes are emitted.
  final bool _useColors;

  /// {@macro console_log_handler_write_if_contains}
  final List<String>? writeIfContains;

  /// {@macro console_log_handler_write_if_not_contains}
  final List<String>? writeIfNotContains;

  /// Configures print log colors for severity levels.
  ///
  /// {@macro console_log_handler_configure}
  ///
  /// Example:
  /// ```dart
  /// final printLog = PrintLogHandler();
  /// printLog.configure({
  ///   Severity.informational: const DevLogColor.magenta(),
  ///   Severity.debug: const DevLogColor.custom(schema: '\x1B[38m'),
  /// });
  /// ```
  void configure(Map<Severity, DevLogColor> configuration) {
    _configuration.setSeverityColors(configuration);
  }

  @override
  void write(EnLoggerEntry entry) {
    var content = entry.message;
    if (entry.error != null) {
      content = '$content\nError: ${entry.error}';
    }
    if (entry.stackTrace != null) {
      content = '$content\n${entry.stackTrace}';
    }

    final prefix = entry.prefix;
    final formattedPrefix = (prefixFormat != null && prefix != null)
        ? prefixFormat!.format(prefix)
        : null;

    final prettyMessage = formatConsoleMessage(
      message: content,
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

    _printCallback(prettyMessage);
  }
}
