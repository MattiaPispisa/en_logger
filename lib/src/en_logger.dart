import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:en_logger/src/isolate/isolate_name.dart';

part '_helper.dart';

/// Default generator of [EnLogger].
const _uuidV4Generator = EnLoggerUuidV4Generator();

/// An async closure that returns a value of type [T].
/// Used for lazy evaluation in [EnLogger] "lazy" methods.
typedef EnLoggerLazyProvider<T> = FutureOr<T> Function();

/// [EnLoggerLazyMessageProvider] for [Object].
typedef EnLoggerLazyMessageProvider = EnLoggerLazyProvider<Object>;

/// [EnLoggerLazyDataProvider] for [EnLoggerData].
typedef EnLoggerLazyDataProvider = EnLoggerLazyProvider<List<EnLoggerData>>;

/// Callback invoked when an error occurs while processing a log.
///
/// [handler] is the [EnLoggerHandler] that failed, `null` if the error doesn't
/// come from a handler (e.g. a custom [EnLoggerEventIdGenerator] or an
/// [EnLoggerTraceContextProvider] fails).
typedef EnLoggerErrorCallback = void Function(
  Object error,
  StackTrace stackTrace,
  EnLoggerHandler? handler,
);

/// Returns the active trace, `null` if there is none.
///
/// Provide it to [EnLogger] to link the logs to the traces of any tracing SDK.
///
/// Called synchronously for each written log, in the [Zone] of the caller:
/// it should be fast.
///
/// If it throws, the log is written without a trace and the error is reported
/// to the `onError` callback of the logger.
///
/// ## Example:
/// ```dart
/// final logger = EnLogger(
///   handlers: [JsonLogHandler()],
///   traceContextProvider: () {
///     final span = tracer.activeSpan; // from your tracing SDK
///     return span == null
///         ? null
///         : EnLoggerTraceContext(traceId: span.traceId, spanId: span.id);
///   },
/// );
/// ```
typedef EnLoggerTraceContextProvider = EnLoggerTraceContext? Function();

/// {@template en_logger}
/// # EnLogger
///
/// ## Description
/// Entity that manages logs.
/// It contains handlers.
///
/// Each time a new log is created, the handlers are invoked to write
/// the message according to their implementation.
///
/// [DevLogHandler] is an example of a [EnLoggerHandler].
///
/// ## Lazy evaluation
/// The "lazy" variants of the log methods (e.g. [lazyDebug]) accept
/// closures that are evaluated only when at least one handler
/// will write the log. This allows to skip expensive computations
/// when the log level is disabled.
///
/// A closure is evaluated once per log, when the first of the handlers that
/// will write the log is ready for it. The other handlers reuse the result.
/// A slow closure delays only the handlers that will write that log.
///
/// ## Tags & Zones
/// [EnLogger] can automatically extract contextual data (tags)
/// from Dart's [Zone.current] and attach them to every log event.
///
/// By providing `zoneContextKeys` to the constructor, the logger will capture
/// only the specified keys from the current execution zone.
///
/// Fixed tags, attached to every log, can be provided with the `tags` parameter
/// of the constructor and of [getConfiguredInstance].
///
/// Additionally, every logging method accepts its own `tags` parameter.
/// The handlers will receive a single, merged, and sanitized map
/// containing all of them. When the same key is provided more than once,
/// the most explicit value wins:
///
/// 1. the tags of the logging method;
/// 2. the fixed tags of the instance;
/// 3. the fixed tags of its parent, and so on up to the first logger;
/// 4. the tags extracted from the zone.
///
/// ```dart
/// final logger = EnLogger(
///   handlers: [DevLogHandler()],
///   tags: {'app': 'shop'},
/// );
///
/// Future<void> handleRequest(String requestId) async {
///   final requestLogger = logger.getConfiguredInstance(
///     tags: {'requestId': requestId},
///   );
///   try {
///     requestLogger.info('order created', tags: {'orderId': 42});
///     // tags: {app: shop, requestId: ..., orderId: 42}
///   } finally {
///     // or `logger` would keep the instance in memory
///     await requestLogger.close();
///   }
/// }
/// ```
///
/// ## Example:
///
/// ```dart
/// final logger = EnLogger(
///   zoneContextKeys: {#userId, #tenantId},
///   defaultPrefixFormat: const PrefixFormat(
///     startFormat: '[',
///     endFormat: ']',
///   ),
/// )
///   ..addHandlers([
///     DevLogHandler(),
///   ]);
///
/// runZoned(
///   () {
///     logger
///       ..debug('a debug message',prefix: 'API Repository')
///       // [API_REPOSITORY] a debug message
///       ..lazyDebug(() => 'a lazy debug message', prefix: 'API Repository');
///       // [API_REPOSITORY] a lazy debug message
///       // evaluated only when at least one handler will write (can returns true)
///   },
///  zoneValues: {
///    #userId: 123,
///    #tenantId: 'tenant-xyz',
///  },
/// );
/// ```
/// {@endtemplate}
class EnLogger {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLogger] instance.
  ///
  /// ## Parameters
  /// [handlers] - Optional list of handlers to process log messages.
  /// [handlers] can also be added later using [addHandler] or [addHandlers].
  ///
  /// [defaultPrefixFormat] - Optional default format for prefix display.
  /// This format will be applied to handlers that don't
  /// have their own prefixFormat configured.
  ///
  /// [zoneContextKeys] - Optional set of keys to extract
  /// from the current execution zone and attach as tags to every log event.
  ///
  /// [tags] - Optional fixed tags to attach to every log event, including those
  /// of the instances created with [getConfiguredInstance].
  /// They override the tags extracted from the zone and are overridden by those
  /// of the instances and of the logging methods.
  /// The map is copied: changing it later doesn't affect the logger.
  ///
  /// [includeCallerInfo] - If `true` `callerInfo` will be calculated
  /// and provided to handlers (not available on Web)
  ///
  /// [onError] - Optional callback invoked when an error occurs while
  /// processing a log. Errors never interrupt the logger: a failing handler
  /// doesn't prevent the other handlers, nor the following logs, from being
  /// written. If not provided, errors are ignored.
  /// The handler it receives is `null` if the error doesn't come from a handler
  /// (e.g. a custom [eventIdGenerator] or the [traceContextProvider] fails).
  /// Shared with the instances created with [getConfiguredInstance].
  ///
  /// [eventIdGenerator] - Generator of [EnLoggerEntry.eventId],
  /// [EnLoggerUuidV4Generator] if not provided.
  /// [EnLoggerEventIdGenerator.generate] is called synchronously for each
  /// written log, and the ids it returns must be unique.
  /// If it throws, [onError] receives the error and the log is not written.
  /// Provide [onError] together with a custom generator, or these logs are lost
  /// silently. If you need a fallback id, handle it inside the generator.
  /// The generator, and [onError] while it receives that error, can't write
  /// logs with this logger or its instances: they are ignored, to avoid an
  /// infinite recursion.
  /// Shared with the instances created with [getConfiguredInstance].
  ///
  /// [traceContextProvider] - Optional function that returns the active trace,
  /// or `null` if there is none, written in [EnLoggerEntry.traceContext].
  /// It is called synchronously for each written log, when the log method is
  /// called and in the [Zone] of the caller, even if the message is lazy:
  /// it should be fast.
  /// If it throws, [onError] receives the error and the log is written without
  /// a trace.
  /// The logs written with this logger or its instances by the provider, or by
  /// [onError] while it receives that error, have no trace: the provider is not
  /// called again, to avoid an infinite recursion.
  /// Shared with the instances created with [getConfiguredInstance].
  ///
  /// [config] - Optional initial configuration, which turns the handlers on or
  /// off and sets their minimum severity. By default nothing is filtered.
  /// Use [applyConfig] to replace it later.
  /// Shared with the instances created with [getConfiguredInstance].
  ///
  /// {@macro en_logger}
  factory EnLogger({
    List<EnLoggerHandler>? handlers,
    PrefixFormat? defaultPrefixFormat,
    Set<Object>? zoneContextKeys,
    Map<String, dynamic>? tags,
    bool? includeCallerInfo,
    EnLoggerErrorCallback? onError,
    EnLoggerEventIdGenerator eventIdGenerator = _uuidV4Generator,
    EnLoggerTraceContextProvider? traceContextProvider,
    EnLoggerConfig? config,
  }) {
    return EnLogger._(
      handlers: handlers
              ?.map(
                (h) => h..prefixFormat ??= defaultPrefixFormat,
              )
              .toList() ??
          <EnLoggerHandler>[],
      defaultPrefixFormat: defaultPrefixFormat,
      prefix: null,
      zoneContextKeys: zoneContextKeys,
      tags: {...?tags},
      parent: null,
      sharedState: _EnLoggerSharedState(
        onError: onError,
        eventIdGenerator: eventIdGenerator,
        traceContextProvider: traceContextProvider,
        config: config ?? const EnLoggerConfig(),
      ),
      includeCallerInfo: includeCallerInfo,
    );
  }

  EnLogger._({
    required List<EnLoggerHandler> handlers,
    required PrefixFormat? defaultPrefixFormat,
    required String? prefix,
    required Set<Object>? zoneContextKeys,
    required Map<String, dynamic> tags,
    required EnLogger? parent,
    required _EnLoggerSharedState sharedState,
    required bool? includeCallerInfo,
  })  : _handlers = handlers,
        _defaultPrefixFormat = defaultPrefixFormat,
        _prefix = prefix,
        _closed = false,
        _instances = {},
        _pendingTasks = {},
        _sharedState = sharedState,
        _zoneContextKeys = zoneContextKeys ?? {},
        _tags = tags,
        _parent = parent,
        _includeCallerInfo = includeCallerInfo ?? false {
    _sharedState.openLoggers.add(this);
  }

  static int _sequenceNumber = 0;

  final _EnLoggerSharedState _sharedState;
  final List<EnLoggerHandler> _handlers;
  final PrefixFormat? _defaultPrefixFormat;
  final String? _prefix;
  final bool _includeCallerInfo;

  final Set<Object> _zoneContextKeys;

  /// Fixed tags of every log, already merged with those of the parent.
  final Map<String, dynamic> _tags;

  /// The logger that created this one with [getConfiguredInstance].
  final EnLogger? _parent;

  bool _closed;

  /// Whether the logger is closed ([close] has been **called**).
  bool get closed => _closed;

  /// Result of the first [close] call, returned by the following ones too.
  Future<void>? _closeResult;

  /// Set of instances created ([getConfiguredInstance]) from this logger.
  ///
  /// An instance is removed when it has finished closing.
  final Set<EnLogger> _instances;

  /// Pending logs of this logger, whatever their handlers are: each future
  /// completes when all the handlers of the log are done with it.
  ///
  /// [close] waits for all of them, even when their handlers stay open because
  /// another logger holds them. See [_EnLoggerSharedState.lastWrites] for
  /// the writes of a handler.
  final Set<Future<void>> _pendingTasks;

  /// The configuration in use: the last one passed to [applyConfig] or, before
  /// that, to the constructor.
  ///
  /// By default it is `const EnLoggerConfig()`, which doesn't filter anything.
  ///
  /// It is the same for this logger and for all those related to it through
  /// [getConfiguredInstance].
  EnLoggerConfig get config => _sharedState.config;

  /// Replaces the whole [config]: values of the previous one are not kept.
  ///
  /// It applies to this logger and to all those related to it through
  /// [getConfiguredInstance]: its parent and the instances already created or
  /// created later. It can be called on any of them.
  ///
  /// The new configuration is used from the next log. Logs already accepted
  /// are still written, even by a handler that is now turned off. A handler
  /// turned off is still closed by [close].
  ///
  /// For each handler the configuration is checked before
  /// [EnLoggerHandler.can]. If it excludes all the handlers, lazy messages are
  /// not evaluated.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger(
  ///   handlers: [
  ///     PrintLogHandler(handlerId: 'console'),
  ///     SentryHandler(handlerId: 'sentry'),
  ///   ],
  /// );
  ///
  /// // read from a file, a remote configuration, ...
  /// const source = '''
  /// {
  ///   "minSeverity": "warning",
  ///   "handlers": {
  ///     "console": { "minSeverity": "debug" },
  ///     "sentry": { "enabled": false }
  ///   }
  /// }
  /// ''';
  ///
  /// final json = jsonDecode(source) as Map<String, Object?>;
  /// logger.applyConfig(EnLoggerConfig.fromJson(json));
  /// ```
  // ignore: use_setters_to_change_properties, it affects the whole family
  void applyConfig(EnLoggerConfig config) {
    _sharedState.config = config;
  }

  /// Adds a new [handler] to process log messages.
  ///
  /// The handler's prefixFormat will be set to the logger's
  /// default prefixFormat if the handler doesn't have one configured.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger();
  /// logger.addHandler(DevLogHandler());
  /// logger.debug('message'); // DevLogHandler will write the message
  /// ```
  void addHandler(EnLoggerHandler handler) => _handlers.add(
        handler..prefixFormat = handler.prefixFormat ?? _defaultPrefixFormat,
      );

  /// Adds a list of [handlers] to process log messages.
  ///
  /// Each handler's prefixFormat will be set to the logger's
  /// default prefixFormat if the handler doesn't have one configured.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger();
  /// logger.addHandlers([
  ///   DevLogHandler(),
  ///   SentryHandler(),
  /// ]);
  /// logger.debug('message'); // DevLogHandler and SentryHandler will write the message
  /// ```
  void addHandlers(List<EnLoggerHandler> handlers) {
    handlers.forEach(addHandler);
  }

  /// Removes a [handler] from the logger.
  ///
  /// ## Example:
  /// ```dart
  /// final handler = DevLogHandler();
  /// final logger = EnLogger()..addHandler(handler);
  /// logger.removeHandler(handler);
  /// logger.debug('message'); // handler won't receive this message
  /// ```
  void removeHandler(EnLoggerHandler handler) {
    _handlers.remove(handler);
  }

  /// Removes a list of [handlers] from the logger.
  ///
  /// ## Example:
  /// ```dart
  /// final handler1 = DevLogHandler();
  /// final handler2 = DevLogHandler();
  /// final logger = EnLogger()..addHandlers([handler1, handler2]);
  /// logger.removeHandlers([handler1, handler2]);
  /// logger.debug('message'); // handlers won't receive this message
  /// ```
  void removeHandlers(List<EnLoggerHandler> handlers) {
    handlers.forEach(removeHandler);
  }

  /// Removes every handler from the logger.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger()
  ///   ..addHandler(DevLogHandler())
  ///   ..addHandler(DevLogHandler());
  /// logger.removeAllHandlers();
  /// logger.debug('message'); // no handlers will receive this message
  /// ```
  void removeAllHandlers() {
    _handlers.clear();
  }

  /// ## Description
  /// Creates a new logger instance from `this` logger with:
  ///
  /// - a pre-configured [prefix] that will be used as default for all log calls
  /// - current [EnLoggerHandler] list (a copy, so modifications to handlers
  ///   in the new instance won't affect the original logger)
  ///
  /// [close] the instance when it is no longer needed (e.g. at the end of
  /// a request): until then, this logger keeps it in memory.
  ///
  /// ## Parameters
  /// [prefix] - Optional default prefix to use for all log messages.
  ///
  /// [zoneContextKeys] - Optional set of keys to extract
  /// from the current execution zone and attach as tags to every log event.
  /// [zoneContextKeys] provided here will be merged with parent logger's keys.
  ///
  /// [tags] - Optional fixed tags to attach to every log event of the new
  /// instance. They are merged with parent logger's tags, and override them
  /// on equal keys. The parent logger is not affected.
  /// They override the tags extracted from the zone and are overridden by those
  /// of the logging methods.
  /// The map is copied: changing it later doesn't affect the instance.
  ///
  /// [includeCallerInfo] - If `true` `callerInfo` will be calculated
  /// and provided to handlers (not available on Web)
  ///
  /// ## Returns
  /// Returns a new [EnLogger] instance with the configured prefix, tags and
  /// handlers.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  ///
  /// // Create a configured instance with a default prefix
  /// final apiLogger = logger.getConfiguredInstance(prefix: 'API Repository');
  /// apiLogger.debug('a debug message'); // [API_REPOSITORY] a debug message
  ///
  /// // Original logger still works without prefix
  /// logger.debug('a debug message'); // a debug message
  ///
  /// // Create an instance with fixed tags, and close it when it's done
  /// final requestLogger = logger.getConfiguredInstance(
  ///   tags: {'requestId': 'r-1'},
  /// );
  /// requestLogger.info('request received'); // tags: {requestId: r-1}
  /// await requestLogger.close();
  /// ```
  EnLogger getConfiguredInstance({
    String? prefix,
    Set<Object>? zoneContextKeys,
    Map<String, dynamic>? tags,
    bool? includeCallerInfo,
  }) {
    final mergedZoneKeys = <Object>{
      ..._zoneContextKeys,
      if (zoneContextKeys != null) ...zoneContextKeys,
    };

    final instance = EnLogger._(
      prefix: prefix ?? _prefix,
      defaultPrefixFormat: _defaultPrefixFormat?.copyWith(),
      handlers: List.of(_handlers),
      zoneContextKeys: mergedZoneKeys,
      tags: {..._tags, ...?tags},
      parent: this,
      sharedState: _sharedState,
      includeCallerInfo: includeCallerInfo ?? _includeCallerInfo,
    );
    _instances.add(instance);
    return instance;
  }

  /// {@template en_logger_emergency}
  /// ## Description
  /// Logs a message with [Severity.emergency] level.
  ///
  /// System is unusable.
  ///
  /// Condition: A panic condition.
  /// {@endtemplate}
  ///
  /// {@template en_logger_error_parameters}
  /// ## Parameters
  /// [message] - The error message or object to log.
  ///
  /// [prefix] - Optional prefix for this log message. Overrides the default
  ///            prefix if this logger was created with [getConfiguredInstance].
  ///
  /// [error] - Optional error object associated with the log message.
  ///
  /// [stackTrace] - Optional stack trace associated with the error.
  ///
  /// [data] - Optional list of additional data to attach to the log message.
  /// {@endtemplate}
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.emergency(
  ///   'System failure',
  ///   stackTrace: StackTrace.current,
  ///   data: [
  ///     EnLoggerData(
  ///       name: 'system_state',
  ///       content: '{"status": "down"}',
  ///       description: 'Current system state',
  ///     ),
  ///   ],
  /// );
  /// ```
  void emergency(
    Object message, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.emergency,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_alert}
  /// ## Description
  /// Logs a message with [Severity.alert] level.
  ///
  /// Action must be taken immediately.
  ///
  /// Condition: A condition that should be corrected immediately.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.alert(
  ///   'Database connection lost',
  ///   stackTrace: StackTrace.current,
  /// );
  /// ```
  void alert(
    Object message, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.alert,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_critical}
  /// ## Description
  /// Logs a message with [Severity.critical] level.
  ///
  /// Critical conditions.
  ///
  /// Condition: Hard device errors.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.critical(
  ///   'Disk full',
  ///   stackTrace: StackTrace.current,
  /// );
  /// ```
  void critical(
    Object message, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.critical,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_error}
  /// ## Description
  /// Logs a message with [Severity.error] level.
  ///
  /// Error conditions.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.error(
  ///   'error',
  ///   data: [
  ///     EnLoggerData(
  ///       name: 'response',
  ///       content: jsonEncode('BE data'),
  ///       description: 'serialized BE response',
  ///     ),
  ///   ],
  /// );
  /// ```
  void error(
    Object message, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.error,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_warning}
  /// ## Description
  /// Logs a message with [Severity.warning] level.
  ///
  /// Warning conditions.
  ///
  /// May indicate that an error will occur if action is not taken.
  /// {@endtemplate}
  ///
  /// {@template en_logger_message_parameters}
  /// ## Parameters
  /// [message] - The message to log.
  ///
  /// [prefix] - Optional prefix for this log message. Overrides the default
  ///            prefix if this logger was created with [getConfiguredInstance].
  ///
  /// [data] - Optional list of additional data to attach to the log message.
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  /// {@endtemplate}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.warning('Low disk space');
  /// ```
  void warning(
    Object message, {
    String? prefix,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.warning,
        prefix: prefix,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_notice}
  /// ## Description
  /// Logs a message with [Severity.notice] level.
  ///
  /// Normal but significant conditions.
  ///
  /// Condition: Conditions that are not error conditions,
  /// but that may require special handling.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.normal('User logged in');
  /// ```
  void normal(
    Object message, {
    String? prefix,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.notice,
        prefix: prefix,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_informational}
  /// ## Description
  /// Logs a message with [Severity.informational] level.
  ///
  /// Informational messages.
  ///
  /// Condition: Confirmation that the program is working as expected.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.info('Application started');
  /// ```
  void info(
    Object message, {
    String? prefix,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.informational,
        prefix: prefix,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@template en_logger_debug}
  /// ## Description
  /// Logs a message with [Severity.debug] level.
  ///
  /// Debug-level messages.
  ///
  /// Condition: Messages that contain information
  /// normally of use only when debugging a program.
  /// {@endtemplate}
  ///
  /// {@macro en_logger_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler());
  /// logger.debug('a debug message');
  ///
  /// // With prefix
  /// logger.debug('a debug message', prefix: 'Custom prefix');
  /// ```
  void debug(
    Object message, {
    String? prefix,
    List<EnLoggerData>? data,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        message: message,
        severity: Severity.debug,
        prefix: prefix,
        data: data,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_emergency}
  ///
  /// {@template en_logger_lazy_variant}
  /// ## Lazy variant
  /// Lazy version: [messageProvider] is called only when at least one handler
  /// actually writes, so expensive computations are skipped when the log
  /// level is disabled.
  /// {@endtemplate}
  ///
  /// {@template en_logger_lazy_error_parameters}
  /// ## Parameters
  /// [messageProvider] - Closure that returns the message. Called only when
  /// at least one handler will write.
  ///
  /// [prefix] - Optional prefix for this log message.
  ///
  /// [error] - Optional error object associated with the log message.
  ///
  /// [stackTrace] - Optional stack trace associated with the log message.
  ///
  /// [dataProvider] - Optional closure that returns the list of additional
  /// data to attach to the log message. Called only when at least one handler
  /// will write.
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  /// {@endtemplate}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyEmergency(() => fibonacci(20));
  /// // fibonacci(20) not called if emergency is disabled (handler's `can` returns `false`)
  /// ```
  void lazyEmergency(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.emergency,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_alert}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyAlert(() => fibonacci(20));
  /// // fibonacci(20) not called if alert is disabled (handler's `can` returns `false`)
  /// ```
  void lazyAlert(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.alert,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_critical}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyCritical(() => fibonacci(20));
  /// // fibonacci(20) not called if critical is disabled (handler's `can` returns `false`)
  /// ```
  void lazyCritical(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.critical,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_error}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_error_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyError(() => fibonacci(20));
  /// // fibonacci(20) not called if error is disabled (handler's `can` returns `false`)
  /// ```
  void lazyError(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    Object? error,
    StackTrace? stackTrace,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.error,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_warning}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@template en_logger_lazy_message_parameters}
  /// ## Parameters
  /// [messageProvider] - Closure that returns the message. Called only when
  /// at least one handler will write.
  ///
  /// [prefix] - Optional prefix for this log message.
  ///
  /// [dataProvider] - Optional closure that returns the list of additional
  /// data to attach to the log message. Called only when at least one handler
  /// will write.
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  /// {@endtemplate}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyWarning(() => fibonacci(20));
  /// // fibonacci(20) not called if warning is disabled (handler's `can` returns `false`)
  /// ```
  void lazyWarning(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.warning,
        prefix: prefix,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_notice}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyNormal(() => fibonacci(20));
  /// // fibonacci(20) not called if normal is disabled (handler's `can` returns `false`)
  /// ```
  void lazyNormal(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.notice,
        prefix: prefix,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_informational}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyInfo(() => fibonacci(20));
  /// // fibonacci(20) not called if info is disabled (handler's `can` returns `false`)
  /// ```
  void lazyInfo(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.informational,
        prefix: prefix,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// {@macro en_logger_debug}
  ///
  /// {@macro en_logger_lazy_variant}
  ///
  /// {@macro en_logger_lazy_message_parameters}
  ///
  /// ## Example
  /// ```dart
  /// logger.lazyDebug(() => fibonacci(20)); // fibonacci(20) not called if debug is disabled
  /// ```
  void lazyDebug(
    EnLoggerLazyMessageProvider messageProvider, {
    String? prefix,
    EnLoggerLazyDataProvider? dataProvider,
    Map<String, dynamic>? tags,
  }) {
    _log(
      _BaseEnLogDataDto(
        lazyMessage: messageProvider,
        severity: Severity.debug,
        prefix: prefix,
        dataProvider: dataProvider,
        tags: tags,
      ),
    );
  }

  /// Closes the logger.
  ///
  /// Waits for all pending "write" operations, closes the instances created
  /// with [getConfiguredInstance], then removes every handler.
  ///
  /// Calls [EnLoggerHandler.onClose], and waits for it, on each handler that
  /// no other open logger holds among those related to this one through
  /// [getConfiguredInstance]. An error thrown by a handler
  /// is reported to `onError` and never makes [close] fail.
  ///
  /// Calling [close] again returns the same future as the first call.
  ///
  /// {@macro en_logger_close_warning}
  ///
  /// Use [closed] to check if the logger has been requested to close.
  ///
  /// ## Example:
  /// ```dart
  /// final logger = EnLogger()..addHandler(DevLogHandler())..lazyDebug(() {
  ///   final heavyLog = await compute();
  ///   return heavyLog.toString();
  /// });
  /// await logger.close(); // waits for the heavy log to be written then close the logger
  /// logger.debug('message'); // logger is closed, so this message won't be written
  /// ```
  Future<void> close() {
    _closed = true;
    return _closeResult ??= _close();
  }

  Future<void> _close() async {
    // Awaits even without pending writes: handlers must not run before
    // [_closeResult] is set, or a hook calling [close] would recurse.
    await Future.wait(_pendingTasks);

    // While waiting, other code can create instances or move handlers:
    // repeat until nothing is left.
    var remaining = _closeInstancesAndGetWrites();
    while (remaining.isNotEmpty) {
      await Future.wait(remaining);
      remaining = _closeInstancesAndGetWrites();
    }

    // No `await` between the last check and the release of the handlers:
    // of two loggers closing together, exactly one closes a shared handler.
    final handlersToClose = _unsharedHandlers();
    _handlers.clear();
    _sharedState.openLoggers.remove(this);

    await Future.wait(handlersToClose.map(_closeHandler));

    // Only now: a parent closing in the meantime must wait for `onClose` too.
    _parent?._instances.remove(this);
  }

  /// Closes the instances created from this logger and returns what to wait for
  /// before releasing the handlers: the closing of those instances and the
  /// pending writes to the handlers that only this logger holds.
  List<Future<void>> _closeInstancesAndGetWrites() {
    final remaining = [
      for (final instance in _instances) instance.close(),
      for (final handler in _unsharedHandlers())
        if (_sharedState.lastWrites[handler] case final lastWrite?) lastWrite,
    ];
    _instances.clear();
    return remaining;
  }

  /// The distinct handlers of this logger that no other open logger
  /// of the family holds.
  ///
  /// Handlers are compared by identity, since they can override `==`.
  Set<EnLoggerHandler> _unsharedHandlers() {
    final others = _sharedState.openLoggers.where((l) => !identical(l, this));
    final heldByOthers = Set<EnLoggerHandler>.identity()
      ..addAll(others.expand((l) => l._handlers));

    return Set<EnLoggerHandler>.identity()
      ..addAll(_handlers.where((h) => !heldByOthers.contains(h)));
  }

  /// Never completes with an error.
  Future<void> _closeHandler(EnLoggerHandler handler) async {
    try {
      await handler.onClose();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, handler);
    }
  }

  /// Disposes the logger.
  ///
  /// Synchronous version of [close] that:
  /// - **doesn't wait** for the completion of the pending tasks
  ///   nor of [EnLoggerHandler.onClose], which still runs;
  /// - **ignores** the result of the [close].
  ///
  /// Call [close] afterwards to wait for them.
  void dispose() {
    close().ignore();
  }

  void _log(_BaseEnLogDataDto data) {
    if (_closed) {
      return;
    }

    if (_handlers.isEmpty) {
      return;
    }

    final handlersToWrite = _handlers.where((h) {
      try {
        return _isAllowedByConfig(h, data.severity) &&
            h.can(
              severity: data.severity,
              prefix: data.prefix ?? _prefix,
            );
      } catch (error, stackTrace) {
        _reportError(error, stackTrace, h);
        return false;
      }
    }).toList();

    if (handlersToWrite.isEmpty) {
      return;
    }

    final tags = <String, dynamic>{};
    for (final key in _zoneContextKeys) {
      final value = Zone.current[key];
      if (value != null) {
        tags[key is Symbol ? key.name : key.toString()] = value;
      }
    }
    tags
      ..addAll(_tags)
      ..addAll(data.tags ?? {});

    // The generator, or `onError` for its error, is writing this log: calling
    // the generator again could cause an infinite recursion.
    if (_sharedState.generatingEventId) {
      return;
    }

    final String eventId;
    _sharedState.generatingEventId = true;
    try {
      eventId = _sharedState.eventIdGenerator.generate();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, null);
      return;
    } finally {
      _sharedState.generatingEventId = false;
    }

    final traceContext = _readTraceContext();

    final richData = data.toData(
      timestamp: DateTime.now(),
      tags: tags,
      eventId: eventId,
      sequenceNumber: _sequenceNumber++,
      isolateName: currentIsolateName,
      callerInfo: _includeCallerInfo ? _callerInfo() : null,
      traceContext: traceContext,
    );

    // created by the first handler that is ready, reused by the others
    late final entryResult = _createEntry(richData);

    final currentTask = Future.wait([
      for (final handler in handlersToWrite)
        _sharedState.enqueue(handler, () async {
          final entry = await entryResult;
          if (entry != null) {
            await _writeEntry(handler, entry);
          }
        }),
    ]);

    _pendingTasks.add(currentTask);
    currentTask.whenComplete(() => _pendingTasks.remove(currentTask)).ignore();
  }

  /// The active trace, `null` if there is none or if the provider throws.
  EnLoggerTraceContext? _readTraceContext() {
    final provider = _sharedState.traceContextProvider;

    // The provider, or `onError` for its error, is writing this log: calling
    // the provider again could cause an infinite recursion.
    if (provider == null || _sharedState.readingTraceContext) {
      return null;
    }

    _sharedState.readingTraceContext = true;
    try {
      return provider();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, null);
      return null;
    } finally {
      _sharedState.readingTraceContext = false;
    }
  }

  /// Whether [config] lets [handler] write a log with this [severity].
  ///
  /// The two values are resolved separately: a handler can override only one.
  bool _isAllowedByConfig(EnLoggerHandler handler, Severity severity) {
    final handlerConfig = config.handlers[handler.handlerId];
    final enabled = handlerConfig?.enabled ?? config.enabled;
    final minSeverity = handlerConfig?.minSeverity ?? config.minSeverity;

    return enabled && (minSeverity == null || severity.atLeast(minSeverity));
  }

  /// Resolves the lazy message and data, and creates the entry to write.
  ///
  /// Never completes with an error, which would break the queues of the
  /// handlers: a failure is reported and the result is `null`.
  Future<EnLoggerEntry?> _createEntry(_EnLogDataDto richData) async {
    try {
      final message = richData.lazyMessage != null
          ? (await richData.lazyMessage!())
          : richData.message;

      final data = richData.dataProvider != null
          ? await richData.dataProvider!()
          : richData.data;

      // shared by all the handlers: none of them can change it
      return EnLoggerEntry(
        message: message.toString(),
        severity: richData.severity,
        timestamp: richData.timestamp,
        eventId: richData.eventId,
        tags: _sanitizeTags(richData.tags ?? {}),
        sequenceNumber: richData.sequenceNumber,
        prefix: richData.prefix ?? _prefix,
        error: richData.error,
        stackTrace: richData.stackTrace,
        data: data == null ? null : List<EnLoggerData>.unmodifiable(data),
        isolateName: richData.isolateName,
        callerInfo: richData.callerInfo,
        traceContext: richData.traceContext,
      );
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, null);
      return null;
    }
  }

  /// Never completes with an error.
  Future<void> _writeEntry(EnLoggerHandler handler, EnLoggerEntry entry) async {
    try {
      await handler.write(entry);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, handler);
    }
  }

  void _reportError(
    Object error,
    StackTrace stackTrace,
    EnLoggerHandler? handler,
  ) {
    try {
      _sharedState.onError?.call(error, stackTrace, handler);
    } catch (_) {
      // a failing error callback must not break the logger
    }
  }
}

class _EnLoggerSharedState {
  _EnLoggerSharedState({
    required this.eventIdGenerator,
    required this.config,
    this.onError,
    this.traceContextProvider,
  });

  final EnLoggerErrorCallback? onError;

  final EnLoggerEventIdGenerator eventIdGenerator;

  final EnLoggerTraceContextProvider? traceContextProvider;

  /// The configuration in use, replaced by [EnLogger.applyConfig].
  EnLoggerConfig config;

  /// Whether [eventIdGenerator], or [onError] for its error, is running.
  bool generatingEventId = false;

  /// Whether [traceContextProvider], or [onError] for its error, is running.
  bool readingTraceContext = false;

  /// The loggers of the family that haven't released their handlers yet.
  final Set<EnLogger> openLoggers = {};

  /// The last write queued for each handler, by any logger of the family.
  ///
  /// The writes of a handler run one at a time, in order: when the last one is
  /// completed, the previous ones are too. Different handlers don't wait for
  /// each other.
  ///
  /// A logger waits for it before calling [EnLoggerHandler.onClose]. Its own
  /// [EnLogger._pendingTasks] are not enough: another logger may have started
  /// a write to the handler and then removed it, while the write is pending.
  ///
  /// Handlers are compared by identity, since they can override `==`.
  /// A handler without pending writes has no entry.
  final Map<EnLoggerHandler, Future<void>> lastWrites = Map.identity();

  /// Runs [write] after the writes already queued for [handler], and never
  /// synchronously. The result completes when [write] is completed.
  ///
  /// [write] must not fail: an error would break the queue.
  Future<void> enqueue(
    EnLoggerHandler handler,
    Future<void> Function() write,
  ) {
    final previous = lastWrites[handler] ?? Future<void>.value();
    final current = previous.then((_) => write());
    lastWrites[handler] = current;

    current.whenComplete(() {
      if (identical(lastWrites[handler], current)) {
        lastWrites.remove(handler);
      }
    }).ignore();
    return current;
  }
}

class _BaseEnLogDataDto {
  const _BaseEnLogDataDto({
    required this.severity,
    this.prefix,
    this.stackTrace,
    this.error,
    this.data,
    this.dataProvider,
    this.message,
    this.lazyMessage,
    this.tags,
  }) : assert(
          (message != null) != (lazyMessage != null),
          'Exactly one of message or lazyMessage must be set',
        );

  /// Eager message. Null when [lazyMessage] is set.
  final Object? message;

  /// Lazy message. Evaluated only when the handler actually writes.
  /// Null when [message] is set.
  final EnLoggerLazyMessageProvider? lazyMessage;

  final Severity severity;

  final String? prefix;

  final Object? error;

  final StackTrace? stackTrace;

  final List<EnLoggerData>? data;

  final EnLoggerLazyDataProvider? dataProvider;

  final Map<String, dynamic>? tags;

  _EnLogDataDto toData({
    required Map<String, dynamic> tags,
    required DateTime timestamp,
    required String eventId,
    required int sequenceNumber,
    required String? isolateName,
    required String? callerInfo,
    required EnLoggerTraceContext? traceContext,
  }) {
    return _EnLogDataDto(
      tags: tags,
      timestamp: timestamp,
      eventId: eventId,
      sequenceNumber: sequenceNumber,
      isolateName: isolateName,
      callerInfo: callerInfo,
      traceContext: traceContext,
      message: message,
      lazyMessage: lazyMessage,
      severity: severity,
      prefix: prefix,
      error: error,
      stackTrace: stackTrace,
      data: data,
      dataProvider: dataProvider,
    );
  }
}

class _EnLogDataDto extends _BaseEnLogDataDto {
  const _EnLogDataDto({
    required this.timestamp,
    required this.eventId,
    required this.sequenceNumber,
    required super.severity,
    this.isolateName,
    this.callerInfo,
    this.traceContext,
    super.tags,
    super.message,
    super.lazyMessage,
    super.prefix,
    super.error,
    super.stackTrace,
    super.data,
    super.dataProvider,
  });

  final DateTime timestamp;

  final String eventId;

  final int sequenceNumber;

  final String? isolateName;

  final String? callerInfo;

  final EnLoggerTraceContext? traceContext;
}
