import 'dart:async';

import 'package:en_logger/en_logger.dart';

/// {@template en_logger_handler}
/// # EnLoggerHandler
///
/// ## Description
/// An [EnLoggerHandler] is the one who will actually handle the log message.
/// Extend this abstract class to create custom log handlers.
/// [DevLogHandler] is an example of a [EnLoggerHandler].
/// {@endtemplate}
///
/// {@template en_logger_handler_example}
/// ## Example:
/// ```dart
/// class SentryHandler extends EnLoggerHandler {
///   @override
///   void write(
///     String message, {
///     required Severity severity,
///     String? prefix,
///     StackTrace? stackTrace,
///     List<EnLoggerData>? data,
///   }) {
///     final formattedPrefix = prefixFormat?.format(prefix);
///     final prettyMessage = formattedPrefix != null ?
///       '$formattedPrefix $message' : message;
///     if (severity.atLeastError) {
///       Sentry.captureException(prettyMessage, stackTrace: stackTrace);
///       return;
///     }
///
///     Sentry.captureMessage(prettyMessage);
///     return;
///   }
/// }
/// ```
/// {@endtemplate}
abstract class EnLoggerHandler {
  /// # Constructor
  ///
  /// ## Description
  /// Creates a new [EnLoggerHandler] instance.
  ///
  /// ## Parameters
  /// [prefixFormat] - Optional format for displaying message prefixes.
  /// If not provided, the logger's default prefix format will be used.
  ///
  /// {@macro en_logger_handler}
  /// {@macro en_logger_handler_example}
  EnLoggerHandler({this.prefixFormat});

  /// Prefix format for displaying message prefixes.
  ///
  /// If not set, the logger's default prefix format will be used.
  PrefixFormat? prefixFormat;

  /// Whether this handler should process the log for the given [severity].
  ///
  /// When `false`, [write] is not called and lazy message is not evaluated.
  /// Override to filter by level
  /// (e.g. in production only log error and above).
  ///
  /// Default is `true` (handler always [write]s).
  bool can({required Severity severity, String? prefix}) => true;

  /// Writes a log message.
  ///
  /// This method is called by [EnLogger] only when [can] returns true for
  /// the log severity. Implement this method to define how your handler
  /// processes log messages.
  ///
  /// ## Parameters
  /// [message] - The content to show (already resolved; lazy evaluation
  /// is done at logger level when [can] is true for at least one handler).
  ///
  /// [severity] - The severity level of the log message.
  ///
  /// [prefix] - Optional message prefix.
  /// May be formatted according to [prefixFormat] if set.
  ///
  /// [error] - Optional error object associated with the log message.
  ///
  /// [stackTrace] - Optional stack trace associated with the log message.
  /// Typically provided for error-level messages.
  ///
  /// [data] - Optional list of additional data relating to the message.
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  ///
  /// [eventId] - A unique identifier (UUID v4) for this specific log event.
  ///
  /// [timestamp] - The exact [DateTime] when the log event was generated.
  /// Captured immediately upon method call,
  /// **before any async queueing or processing**.
  ///
  /// [sequenceNumber] - A globally incrementing counter starting from 0.
  /// Guarantees the absolute chronological creation order of logs
  /// within the app lifecycle.
  ///
  /// [isolateName] - The name of the isolate where the log was generated.
  /// `null` on platforms without isolates (e.g. Web).
  ///
  /// [callerInfo] - Indicates the exact location in your source code
  /// where the log was emitted.
  /// Not available on Web (always `null`).
  ///
  /// ## Closing
  /// This method must not await [EnLogger.close] on the logger that is
  /// writing, nor on any logger related to it through
  /// [EnLogger.getConfiguredInstance]: `close` waits for the pending writes,
  /// so it could wait for itself. Calling it without awaiting is safe.
  ///
  /// {@macro en_logger_handler_example}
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
  });

  /// Called when the logger is closing, to release the resources held by this
  /// handler (e.g. send the last batch, close a file).
  ///
  /// The default implementation does nothing.
  ///
  /// ## When it runs
  /// After the pending [write]s to this handler are completed.
  ///
  /// A logger and the instances created from it with
  /// [EnLogger.getConfiguredInstance] can hold the same handler: the hook runs
  /// once, when the last open logger holding the handler closes.
  /// Closing an instance never closes a handler its parent still holds.
  ///
  /// Loggers created separately don't know about each other: a handler shared
  /// by them gets one call from each, so the hook should be safe to run
  /// more than once.
  ///
  /// Removing a handler (e.g. [EnLogger.removeHandler]) doesn't call the hook:
  /// whoever removes a handler is responsible for releasing it.
  ///
  /// ## Waiting and errors
  /// [EnLogger.close] waits for the returned future,
  /// [EnLogger.dispose] doesn't.
  ///
  /// An error thrown here is reported to the `onError` callback of the logger
  /// together with this handler. The other handlers are still closed and
  /// [EnLogger.close] completes normally.
  ///
  /// The hook must not await [EnLogger.close] on the logger that is closing,
  /// nor on any logger related to it through [EnLogger.getConfiguredInstance]:
  /// it could wait for itself. Calling it without awaiting is safe.
  ///
  /// ## Example
  /// ```dart
  /// class BatchHandler extends EnLoggerHandler {
  ///   final List<String> _batch = [];
  ///
  ///   @override
  ///   Future<void> write(String message, {/* ... */}) async {
  ///     _batch.add(message);
  ///     if (_batch.length >= 50) {
  ///       await _flush();
  ///     }
  ///   }
  ///
  ///   @override
  ///   Future<void> onClose() => _flush();
  ///
  ///   Future<void> _flush() async {
  ///     if (_batch.isEmpty) {
  ///       return;
  ///     }
  ///     final batch = List.of(_batch);
  ///     _batch.clear();
  ///     await api.sendLogs(batch);
  ///   }
  /// }
  /// ```
  FutureOr<void> onClose() {}
}
