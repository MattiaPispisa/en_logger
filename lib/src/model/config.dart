import 'package:en_logger/en_logger.dart';

/// {@template en_logger_config}
/// # EnLoggerConfig
/// ## Description
/// An immutable configuration that decides which logs are written: it turns
/// the logs on or off and sets their minimum severity, for all the handlers
/// or for a single one.
///
/// The values in [handlers] override the global [enabled] and [minSeverity].
///
/// It is an additional filter: a log rejected by [EnLoggerHandler.can] is not
/// written, whatever the configuration says.
///
/// Pass it to the [EnLogger] constructor, or replace the current one at any
/// time with [EnLogger.applyConfig].
///
/// ## Example:
/// ```dart
/// const config = EnLoggerConfig(
///   minSeverity: Severity.warning,
///   handlers: {
///     'console': EnLoggerHandlerConfig(minSeverity: Severity.debug),
///     'sentry': EnLoggerHandlerConfig(enabled: false),
///   },
/// );
/// ```
/// {@endtemplate}
final class EnLoggerConfig {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerConfig] instance.
  /// By default all the logs are written.
  ///
  /// The [handlers] map is not copied: do not modify it afterwards.
  ///
  /// {@macro en_logger_config}
  const EnLoggerConfig({
    this.enabled = true,
    this.minSeverity,
    this.handlers = const {},
  });

  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerConfig] instance from a decoded JSON object.
  ///
  /// The format, where every key is optional:
  ///
  /// ```json
  /// {
  ///   "enabled": true,
  ///   "minSeverity": "warning",
  ///   "handlers": {
  ///     "console": { "minSeverity": "debug" },
  ///     "sentry": { "enabled": false }
  ///   }
  /// }
  /// ```
  ///
  /// - `enabled`: a boolean.
  /// - `minSeverity`: the exact name of a [Severity], as written by
  ///   [EnLoggerEntry.toJson], e.g. `error` or `informational`.
  /// - `handlers`: an object with the id of each handler as key, and an object
  ///   with `enabled` and `minSeverity` as value.
  ///
  /// A key with a `null` value is the same as a missing key. Unknown keys are
  /// ignored.
  ///
  /// Throws a [FormatException] if a value is not valid. The message contains
  /// the path of the key, e.g. `handlers.sentry.minSeverity`.
  ///
  /// The created [handlers] map is unmodifiable.
  ///
  /// ## Example:
  /// ```dart
  /// final json = jsonDecode(source) as Map<String, Object?>;
  /// final config = EnLoggerConfig.fromJson(json);
  /// logger.applyConfig(config);
  /// ```
  factory EnLoggerConfig.fromJson(Map<String, Object?> json) {
    return EnLoggerConfig(
      enabled: _parseEnabled(json['enabled'], 'enabled') ?? true,
      minSeverity: _parseSeverity(json['minSeverity'], 'minSeverity'),
      handlers: _parseHandlers(json['handlers'], 'handlers'),
    );
  }

  /// Whether the logs are written.
  ///
  /// Used by the handlers that do not set [EnLoggerHandlerConfig.enabled].
  final bool enabled;

  /// The least critical severity that is written.
  ///
  /// Logs with this severity or a more critical one pass, that is when
  /// `severity.level <= minSeverity.level`.
  /// If `null`, logs are not filtered by severity.
  ///
  /// Used by the handlers that do not set [EnLoggerHandlerConfig.minSeverity].
  final Severity? minSeverity;

  /// The configuration of the single handlers, by
  /// [EnLoggerHandler.handlerId].
  ///
  /// Handlers without an id, or not listed, use the global values. Ids that do
  /// not match any handler are ignored. Handlers with the same id share the
  /// same configuration.
  final Map<String, EnLoggerHandlerConfig> handlers;

  /// Creates a copy of this [EnLoggerConfig] with the given fields replaced.
  ///
  /// [enabled] - New value. If null, uses the current value.
  ///
  /// [minSeverity] - New minimum severity. If null, uses the current value:
  /// pass [Severity.debug] to stop filtering by severity.
  ///
  /// [handlers] - New map, which replaces the whole current one.
  /// If null, uses the current value. In both cases the map is copied, and the
  /// one of the new instance is unmodifiable.
  ///
  /// Returns a new [EnLoggerConfig] instance with the updated values.
  ///
  /// Example:
  /// ```dart
  /// // turn off a handler and keep the rest of the configuration
  /// logger.applyConfig(
  ///   logger.config.copyWith(
  ///     handlers: {
  ///       ...logger.config.handlers,
  ///       'sentry': const EnLoggerHandlerConfig(enabled: false),
  ///     },
  ///   ),
  /// );
  /// ```
  EnLoggerConfig copyWith({
    bool? enabled,
    Severity? minSeverity,
    Map<String, EnLoggerHandlerConfig>? handlers,
  }) {
    return EnLoggerConfig(
      enabled: enabled ?? this.enabled,
      minSeverity: minSeverity ?? this.minSeverity,
      handlers: Map.unmodifiable(handlers ?? this.handlers),
    );
  }
}

/// {@template en_logger_handler_config}
/// # EnLoggerHandlerConfig
/// ## Description
/// The configuration of a single handler, provided in
/// [EnLoggerConfig.handlers].
///
/// A `null` value means "use the global value" of [EnLoggerConfig].
///
/// ## Example:
/// ```dart
/// const EnLoggerHandlerConfig(minSeverity: Severity.error);
/// ```
/// {@endtemplate}
final class EnLoggerHandlerConfig {
  /// # Constructor
  /// ## Description
  /// Creates a new [EnLoggerHandlerConfig] instance.
  ///
  /// {@macro en_logger_handler_config}
  const EnLoggerHandlerConfig({this.enabled, this.minSeverity});

  /// Whether the handler writes logs.
  /// If `null`, [EnLoggerConfig.enabled] is used.
  final bool? enabled;

  /// The least critical severity that the handler writes.
  ///
  /// Logs with this severity or a more critical one pass, that is when
  /// `severity.level <= minSeverity.level`.
  /// If `null`, [EnLoggerConfig.minSeverity] is used.
  ///
  /// Use [Severity.debug] to cancel the global minimum for this handler.
  final Severity? minSeverity;

  /// Creates a copy of this [EnLoggerHandlerConfig] with the given fields
  /// replaced.
  ///
  /// [enabled] - New value. If null, uses the current value.
  ///
  /// [minSeverity] - New minimum severity. If null, uses the current value.
  ///
  /// To go back to a global value, create a new [EnLoggerHandlerConfig]
  /// without it.
  ///
  /// Returns a new [EnLoggerHandlerConfig] instance with the updated values.
  EnLoggerHandlerConfig copyWith({bool? enabled, Severity? minSeverity}) {
    return EnLoggerHandlerConfig(
      enabled: enabled ?? this.enabled,
      minSeverity: minSeverity ?? this.minSeverity,
    );
  }
}

bool? _parseEnabled(Object? value, String path) {
  if (value is bool?) {
    return value;
  }
  throw FormatException('"$path" must be a boolean, got: $value');
}

Severity? _parseSeverity(Object? value, String path) {
  if (value == null) {
    return null;
  }
  for (final severity in Severity.values) {
    if (severity.name == value) {
      return severity;
    }
  }
  final names = Severity.values.map((s) => s.name).join(', ');
  throw FormatException('"$path" must be one of $names, got: $value');
}

Map<String, EnLoggerHandlerConfig> _parseHandlers(Object? value, String path) {
  final handlers = <String, EnLoggerHandlerConfig>{};

  for (final entry in _parseMap(value, path).entries) {
    final id = entry.key;
    final handlerPath = '$path.$id';

    if (id is! String) {
      throw FormatException('"$handlerPath" must have a string as key');
    }
    if (entry.value == null) {
      continue;
    }

    final handler = _parseMap(entry.value, handlerPath);
    handlers[id] = EnLoggerHandlerConfig(
      enabled: _parseEnabled(handler['enabled'], '$handlerPath.enabled'),
      minSeverity: _parseSeverity(
        handler['minSeverity'],
        '$handlerPath.minSeverity',
      ),
    );
  }

  return Map.unmodifiable(handlers);
}

Map<Object?, Object?> _parseMap(Object? value, String path) {
  if (value == null) {
    return const {};
  }
  if (value is Map) {
    return value;
  }
  throw FormatException('"$path" must be an object, got: $value');
}
