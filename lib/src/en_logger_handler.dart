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
///   void write(EnLoggerEntry entry) {
///     final prefix = entry.prefix;
///     final formattedPrefix =
///         prefix != null ? prefixFormat?.format(prefix) : null;
///     final prettyMessage = formattedPrefix != null ?
///       '$formattedPrefix ${entry.message}' : entry.message;
///     if (entry.severity.atLeastError) {
///       Sentry.captureException(prettyMessage, stackTrace: entry.stackTrace);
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
  /// [handlerId] - Optional id used by [EnLoggerConfig.handlers] to configure
  /// this handler.
  ///
  /// {@macro en_logger_handler}
  /// {@macro en_logger_handler_example}
  EnLoggerHandler({this.prefixFormat, this.handlerId});

  /// Prefix format for displaying message prefixes.
  ///
  /// If not set, the logger's default prefix format will be used.
  PrefixFormat? prefixFormat;

  /// Id that [EnLoggerConfig.handlers] uses to refer to this handler.
  ///
  /// A handler without an id, or whose id is not listed in the configuration,
  /// follows the global values. Handlers with the same id share the same
  /// configuration.
  ///
  /// ## Example
  /// A custom handler accepts the id in its constructor:
  /// ```dart
  /// class SentryHandler extends EnLoggerHandler {
  ///   SentryHandler({super.handlerId});
  ///
  ///   @override
  ///   void write(EnLoggerEntry entry) => Sentry.captureMessage(entry.message);
  /// }
  ///
  /// final logger = EnLogger(
  ///   handlers: [SentryHandler(handlerId: 'sentry')],
  ///   config: const EnLoggerConfig(
  ///     handlers: {
  ///       'sentry': EnLoggerHandlerConfig(minSeverity: Severity.error),
  ///     },
  ///   ),
  /// );
  /// ```
  final String? handlerId;

  /// Whether this handler should process the log for the given [severity].
  ///
  /// When `false`, [write] is not called and lazy message is not evaluated.
  /// Override to filter by level
  /// (e.g. in production only log error and above).
  ///
  /// The configuration of the logger ([EnLogger.config]) is checked first:
  /// this method is not called for a log that the configuration excludes, and
  /// a log rejected here is not written whatever the configuration says.
  ///
  /// Default is `true` (handler always [write]s).
  bool can({required Severity severity, String? prefix}) => true;

  /// Writes a log message.
  ///
  /// This method is called by [EnLogger] only when [EnLogger.config] allows
  /// the log and [can] returns true for its severity. Implement this method to
  /// define how your handler processes log messages.
  ///
  /// ## Parameters
  /// [entry] - The log to write. Each value is described on the fields of
  /// [EnLoggerEntry].
  ///
  /// [EnLogger] passes the same [entry] to all its handlers, so it is
  /// read-only: changing [EnLoggerEntry.tags], a list inside them or
  /// [EnLoggerEntry.data] throws an [UnsupportedError].
  ///
  /// ## Waiting and errors
  /// The logger waits for the returned future before writing the next log to
  /// this handler, and [EnLogger.close] waits for it too.
  ///
  /// The other handlers don't wait for it: a slow handler delays only its own
  /// logs. Each handler receives its logs in order, but there is no guaranteed
  /// order between different handlers.
  ///
  /// The logs waiting for this handler stay in memory until it writes them.
  ///
  /// A logger and the instances created from it with
  /// [EnLogger.getConfiguredInstance] coordinate their writes to a shared
  /// handler. Loggers created separately don't: their writes to it can be in
  /// progress at the same time.
  ///
  /// An error thrown here is reported to the `onError` callback of the logger
  /// together with this handler. The other handlers and the following logs
  /// are still written.
  ///
  /// ## Closing
  /// {@template en_logger_close_warning}
  /// [EnLoggerHandler.write], [EnLoggerHandler.onClose] and lazy providers
  /// must not await [EnLogger.close] on their logger, nor on any logger
  /// related to it through [EnLogger.getConfiguredInstance]: `close` waits
  /// for them, so it could wait for itself.
  /// Calling it without awaiting is safe.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_handler_example}
  FutureOr<void> write(EnLoggerEntry entry);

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
  /// {@macro en_logger_close_warning}
  ///
  /// ## Example
  /// ```dart
  /// class BatchHandler extends EnLoggerHandler {
  ///   final List<String> _batch = [];
  ///
  ///   @override
  ///   Future<void> write(EnLoggerEntry entry) async {
  ///     _batch.add(entry.message);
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
