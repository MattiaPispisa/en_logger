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
/// come from a handler: a custom [EnLoggerEventIdGenerator], an
/// [EnLoggerTagsProvider], a lazy message or lazy data, or the `toString()` of
/// the message or of a tag fails.
typedef EnLoggerErrorCallback = void Function(
  Object error,
  StackTrace stackTrace,
  EnLoggerHandler? handler,
);

/// Returns the tags that describe the current state of the app, such as the
/// current screen, the session or the active span of a tracing SDK.
///
/// ## Example:
/// ```dart
/// final logger = EnLogger(
///   handlers: [JsonLogHandler()],
///   tagsProvider: () => {
///     'screen': navigation.currentScreen,
///     'trace_id': tracer.activeSpan?.traceId,
///   },
/// );
///
/// logger.info('Item added'); // with the current `screen` and `trace_id`
/// ```
///
/// To use several sources, join them with the spread operator:
/// `() => {...sessionTags(), ...tracingTags()}`.
///
/// ## Rules
/// {@template en_logger_tags_provider_rules}
/// - The provider is called synchronously in the log call, in the `Zone` of the
///   caller, once for each written log: it must be fast. It is not called if no
///   handler writes the log.
/// - It is shared with the instances created with
///   [EnLogger.getConfiguredInstance].
/// - If it throws, `onError` receives the error with a `null` handler, and the
///   log is written without any of the provider's tags.
/// - If the provider, or `onError` while it receives the provider's error,
///   writes a log, that log is written without the provider's tags, to avoid an
///   infinite recursion. This covers only logs written synchronously with the
///   same logger or its instances. It doesn't cover an `onError` that logs
///   after an `await`, nor one that logs when the `toString()` of a returned
///   value throws: if that `toString()` always fails, the loop never ends.
/// {@endtemplate}
///
/// ## Precedence of the tags
/// {@template en_logger_tags_merge}
/// The tags of a log come from three sources. If the same key is in more than
/// one, the most specific source wins:
///
/// 1. `tags` of the logging method: this log;
/// 2. `zoneContextKeys`: the operation that is running, read from the `Zone`;
/// 3. `tagsProvider`: the current state of the app.
///
/// A `null` value from the `Zone` or from `tagsProvider` is ignored, so it
/// never hides the value of another source. A `null` passed to the logging
/// method is kept, and replaces the value of the other sources.
/// {@endtemplate}
///
/// ## Values of the tags
/// {@template en_logger_tags_values}
/// Strings, numbers, booleans and `null` are kept as they are, and an iterable
/// becomes a list of these values. Any other object is converted with
/// `toString()`, after the log call: if the object changes in the meantime, the
/// log may contain its new state. Prefer values that are already computed, e.g.
/// `span.traceId` and not `span`.
///
/// If that `toString()` throws, `onError` receives the error with a `null`
/// handler, and no handler writes the log.
/// {@endtemplate}
///
/// ## Tracing
/// [EnLogger] doesn't generate trace ids and has no dedicated fields for them:
/// they are tags, and you choose their names.
///
/// - If your app opens the operation, put the ids in the `Zone` and read them
///   with `zoneContextKeys`.
/// - If your SDK exposes the active span synchronously, read it with a
///   `tagsProvider`.
///
/// Use one of the two for each key. The `Zone` wins: if both set `span_id`, an
/// inner span opened by a library, which only the provider can see, stays
/// hidden.
///
/// {@macro en_logger_write_context}
///
/// ### Sentry
/// `sentry` 10.10.0, with the default `stream` trace lifecycle, has no public
/// API to read the active span. For your own operations, copy the ids into the
/// `Zone` inside the callback of `Sentry.startSpan`:
///
/// ```dart
/// final logger = EnLogger(
///   handlers: [JsonLogHandler()],
///   zoneContextKeys: {'trace_id', 'span_id'},
/// );
///
/// await Sentry.startSpan(
///   'create order',
///   (span) => runZoned(
///     () => orderService.create(id),
///     zoneValues: {
///       'trace_id': span.traceId.toString(),
///       'span_id': span.spanId.toString(),
///     },
///   ),
/// );
/// ```
///
/// A span opened inside the callback doesn't change these ids. If Sentry
/// doesn't record the span (e.g. tracing is not enabled), they are all zeros.
typedef EnLoggerTagsProvider = Map<String, dynamic> Function();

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
/// A closure can be asynchronous. If it throws, `onError` receives the error
/// and no handler writes the log.
///
/// ## Tags & Zones
/// [EnLogger] can automatically extract contextual data (tags)
/// from Dart's [Zone.current] and attach them to every log event.
///
/// By providing `zoneContextKeys` to the constructor, the logger will capture
/// only the specified keys from the current execution zone.
///
/// State that doesn't belong to a [Zone], such as the current screen or the
/// active span of a tracing SDK, can be read by a `tagsProvider`, called for
/// every written log. See [EnLoggerTagsProvider].
///
/// Additionally, every logging method accepts its own `tags` parameter.
/// The handlers will receive a single, merged, and sanitized map
/// containing the tags of all these sources.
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
///
/// ## Precedence of the tags
/// {@macro en_logger_tags_merge}
///
/// ## Values of the tags
/// {@macro en_logger_tags_values}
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
  /// [includeCallerInfo] - If `true` [EnLoggerEntry.callerInfo] will be
  /// calculated and provided to handlers. Disabled by default.
  /// {@macro en_logger_caller_info}
  ///
  /// [onError] - Optional callback invoked when an error occurs while
  /// processing a log. Errors never interrupt the logger: a failing handler
  /// doesn't prevent the other handlers, nor the following logs, from being
  /// written. If not provided, errors are ignored.
  /// The handler it receives is `null` if the error doesn't come from a handler
  /// (a custom [eventIdGenerator], the [tagsProvider], a lazy message or lazy
  /// data, or the `toString()` of the message or of a tag fails).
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
  /// [config] - Optional initial configuration, which turns the handlers on or
  /// off and sets their minimum severity. By default nothing is filtered.
  /// Use [applyConfig] to replace it later.
  /// Shared with the instances created with [getConfiguredInstance].
  ///
  /// [tagsProvider] - Optional function that returns tags to attach to every
  /// log event, read from the current state of the app.
  /// See [EnLoggerTagsProvider] for the examples and for tracing.
  ///
  /// {@macro en_logger_tags_provider_rules}
  ///
  /// {@macro en_logger}
  ///
  /// ## Precedence of the tags
  /// {@macro en_logger_tags_merge}
  ///
  /// ## Values of the tags
  /// {@macro en_logger_tags_values}
  factory EnLogger({
    List<EnLoggerHandler>? handlers,
    PrefixFormat? defaultPrefixFormat,
    Set<Object>? zoneContextKeys,
    bool? includeCallerInfo,
    EnLoggerErrorCallback? onError,
    EnLoggerEventIdGenerator eventIdGenerator = _uuidV4Generator,
    EnLoggerConfig? config,
    EnLoggerTagsProvider? tagsProvider,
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
      sharedState: _EnLoggerSharedState(
        onError: onError,
        eventIdGenerator: eventIdGenerator,
        config: config ?? const EnLoggerConfig(),
        tagsProvider: tagsProvider,
      ),
      includeCallerInfo: includeCallerInfo,
    );
  }

  EnLogger._({
    required List<EnLoggerHandler> handlers,
    required PrefixFormat? defaultPrefixFormat,
    required String? prefix,
    required Set<Object>? zoneContextKeys,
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

  bool _closed;

  /// Whether the logger is closed ([close] has been **called**).
  bool get closed => _closed;

  /// Result of the first [close] call, returned by the following ones too.
  Future<void>? _closeResult;

  /// Set of instances created ([getConfiguredInstance]) from this logger.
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
  /// ## Parameters
  /// [prefix] - Optional default prefix to use for all log messages.
  ///
  /// [zoneContextKeys] - Optional set of keys to extract
  /// from the current execution zone and attach as tags to every log event.
  /// [zoneContextKeys] provided here will be merged with parent logger's keys.
  ///
  /// [includeCallerInfo] - If `true` [EnLoggerEntry.callerInfo] will be
  /// calculated and provided to handlers. If not provided, the value of this
  /// logger is used.
  /// {@macro en_logger_caller_info}
  ///
  /// ## Returns
  /// Returns a new [EnLogger] instance with the configured prefix and handlers.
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
  /// ```
  EnLogger getConfiguredInstance({
    String? prefix,
    Set<Object>? zoneContextKeys,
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
  ///
  /// [tags] - Optional map of additional tags to attach to the log message.
  ///          See [EnLoggerTagsProvider] for how they are merged with the
  ///          tags of the other sources.
  /// {@endtemplate}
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
  ///          See [EnLoggerTagsProvider] for how they are merged with the
  ///          tags of the other sources.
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
  ///          See [EnLoggerTagsProvider] for how they are merged with the
  ///          tags of the other sources.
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
  ///          See [EnLoggerTagsProvider] for how they are merged with the
  ///          tags of the other sources.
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

    final tags = _collectTags(data.tags);

    final richData = data.toData(
      timestamp: DateTime.now(),
      tags: tags,
      eventId: eventId,
      sequenceNumber: _sequenceNumber++,
      isolateName: currentIsolateName,
      callerInfo: _includeCallerInfo ? _callerInfo() : null,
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

  /// Merges the tags of a log: the last source added wins.
  Map<String, dynamic> _collectTags(Map<String, dynamic>? methodTags) {
    final tags = _providerTags();
    for (final key in _zoneContextKeys) {
      final value = Zone.current[key];
      if (value != null) {
        tags[key is Symbol ? key.name : key.toString()] = value;
      }
    }
    return tags..addAll(methodTags ?? {});
  }

  /// A copy of the tags of the provider, without the `null` values.
  ///
  /// Empty if the provider fails: the error is reported.
  Map<String, dynamic> _providerTags() {
    final provider = _sharedState.tagsProvider;

    // The provider, or `onError` for its error, is writing this log: calling
    // the provider again could cause an infinite recursion.
    if (provider == null || _sharedState.readingTagsProvider) {
      return {};
    }

    _sharedState.readingTagsProvider = true;
    try {
      // the copy is inside the `try`: reading the returned map can fail too
      return {
        for (final tag in provider().entries)
          if (tag.value != null) tag.key: tag.value,
      };
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, null);
      return {};
    } finally {
      _sharedState.readingTagsProvider = false;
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
    this.tagsProvider,
  });

  final EnLoggerErrorCallback? onError;

  final EnLoggerEventIdGenerator eventIdGenerator;

  final EnLoggerTagsProvider? tagsProvider;

  /// The configuration in use, replaced by [EnLogger.applyConfig].
  EnLoggerConfig config;

  /// Whether [eventIdGenerator], or [onError] for its error, is running.
  bool generatingEventId = false;

  /// Whether [tagsProvider], or [onError] for its error, is running.
  bool readingTagsProvider = false;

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
  }) {
    return _EnLogDataDto(
      tags: tags,
      timestamp: timestamp,
      eventId: eventId,
      sequenceNumber: sequenceNumber,
      isolateName: isolateName,
      callerInfo: callerInfo,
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
}
