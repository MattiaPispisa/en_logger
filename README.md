# En Logger

[![package badge][package_badge]][pub_link]
[![pub points][pub_points_badge]][pub_link]
[![pub likes][pub_likes_badge]][pub_link]
[![codecov][codecov_badge]][codecov_link]
[![ci badge][ci_badge]][ci_link]
[![license][license_badge]][license_link]
[![pub publisher][pub_publisher_badge]][pub_publisher_link]

Welcome to **EnLogger**—a highly flexible and extensible logging system designed to adapt to your application's unique needs. 

Instead of restricting you to the standard debug console, `EnLogger` acts as a central hub. It broadcasts your log messages to a customizable list of `EnLoggerHandler`s. You simply log your message once, and let your attached handlers decide where and how that data is processed.

**Key Features:**

* **Plug-and-Play Architecture:** **Log once, write anywhere**. You can easily implement custom handlers based on your specific requirements:
  * *Need local persistence?* Implement a handler that writes logs to a local file.
  * *Need remote crash reporting?* Create a handler that pipes messages directly to Sentry, Crashlytics, or Datadog.
* **Lazy Evaluation:** Boost your app's performance with "lazy" logging. Wrap expensive string interpolations or data serializations in closures; if the log level is disabled, the computation is completely skipped (see the [Lazy messages](#lazy-messages) section for details).
* **Zone:** Automatically extract contextual data (tags) from `Zone.current` and attach them to every log event.
* **Caller info** Indicates the exact location in your source code where the log was emitted
* **Syslog Standards:** All log operations strictly adhere to the standard syslog severity levels (Emergency, Alert, Critical, Error, Warning, Notice, Info, Debug).
* **Web support:** Works on every Dart platform, Web included (`isolateName` and `callerInfo` are `null` on Web, and colors are disabled by default).
* **Ready-to-use Console Logger:** Get started immediately with the included `DevLogHandler`, which outputs beautifully colored and formatted messages straight to your developer console.
* **Structured JSON logs:** `JsonLogHandler` writes each log as one JSON object per line.
* **In-memory logs:** `MemoryLogHandler` keeps the latest logs, ready to be read in tests and bug reports.

To see these features in action, check out the [example project](./example/main.dart).

- [En Logger](#en-logger)
  - [Installation](#installation)
  - [Configuration](#configuration)
    - [Fast setup](#fast-setup)
    - [Prefix](#prefix)
    - [Data](#data)
    - [Instances](#instances)
    - [Lazy messages](#lazy-messages)
    - [Tags & Zones](#tags--zones)
    - [Caller Info](#caller-info)
    - [Error handling](#error-handling)
    - [Closing the logger](#closing-the-logger)
    - [DevLogHandler](#devloghandler)
    - [PrintLogHandler](#printloghandler)
    - [JsonLogHandler](#jsonloghandler)
    - [MemoryLogHandler](#memoryloghandler)
    - [CustomHandler](#customhandler)


## Installation

```yaml
dependencies:
  en_logger:
```

## Configuration

### Fast setup

- Create en `EnLogger` instance: `final logger = EnLogger()`
- Add handlers to your logger: `logger.addHandler(DevLogHandler())`
- Write log: `logger.debug('Arrived here');`, `logger.error('Error deserializing data')`

### Prefix

Logs can have a prefix. A style can be applied to this prefix.

```dart
final logger = EnLogger(defaultPrefixFormat: PrefixFormat(
    startFormat: '[',
    endFormat: ']',
    style: PrefixStyle.uppercaseSnakeCase,
  ))
  ..addHandler(DevLogHandler())
  ..debug('get data',prefix: "API repository")

  // output --> '[API_REPOSITORY] get data'
```

### Data

Messages can include attachments such as serialized data, file contents, and more.

```dart
// error with data
logger.error(
  "error",
  data: [
    EnLoggerData(
      name: "response",
      content: jsonEncode("BE data"),
      description: "serialized BE response",
    ),
  ],
);
```

### Instances

To avoid having to rewrite the prefix each time, you can create instances based on `EnLogger`. For instance, if you have a specific scope (like the API repository), you can instantiate a `EnLogger` with the prefix "API repository," and this prefix will be included in every log unless you explicitly override it.

```dart
final instLogger = logger.getConfiguredInstance(prefix: 'API Repository');
instLogger.debug('a debug message'); // [API Repository] a debug message
instLogger.error(
  'error',
  prefix: 'Custom prefix',
); // [Custom prefix] a debug message
```

### Lazy messages

Lazy messages are not evaluated until at least one handler is going to write them.
Use them to avoid expensive computations when a log level is disabled (e.g. in production, where debug is often turned off).

The message closure is only called when at least one handler returns `true` from `can(severity)` for that log.

```dart
logger.lazyDebug(() => 'a lazy debug message');
// The closure is not run if debug is disabled (every handler's `can` returns `false`)
```

By default, `can` returns `true` for every handler, so all log levels are written unless you override it.

The message callbacks (e.g. the closure passed to `lazyDebug`) may be asynchronous. Handle exceptions inside the callback, otherwise they are ignored.

### Tags & Zones
EnLogger can automatically extract contextual data (tags) from Dart's [Zone.current] and attach them to every log event.
By providing `zoneContextKeys` to the constructor, the logger will capture only the specified keys from the current execution zone.

Additionally, every logging method accepts its own `tags` parameter. The handlers will receive a single, merged, and sanitized map containing both the requested zone tags and the method-specific tags.


```dart
final logger = EnLogger(
   zoneContextKeys: {#userId},
   ...
);

runZoned(
   () {
     // In addition to the method tags, the zoneContextKeys 
     // values will be extracted from the zones
     logger
       .debug('a debug message',
          prefix: 'API Repository',
          tags: {'custom_key':'custom_value'},
          );
   },
  zoneValues: {
    #userId: 123,
    #tenantId: 'abc'
  },
 );
```

### Caller info
`callerInfo` captures the exact location in your source code where a log was emitted. It provides the function name, file path, and line number (e.g., `AuthRepository.login (/lib/auth_repository.dart:142:5)`). 

While an error `stackTrace` shows you where an exception *crashed*, `callerInfo` pinpoints exactly where you *wrote* the log statement.

Because extracting stack traces is a CPU-intensive operation, this feature is disabled by default. You can explicitly enable it when initializing `EnLogger`:

```dart
final logger = EnLogger(includeCallerInfo: true);
```

> `callerInfo` relies on the Dart VM stack trace format, so it is not available on Web (it is always `null`).

### Error handling

A failing handler never stops the logger: if a handler (or a lazy message/data provider) throws, the other handlers still write the log, and the following logs are written as usual.

Use `onError` to be notified of these errors (`handler` is `null` when a lazy provider failed):

```dart
final logger = EnLogger(
  onError: (error, stackTrace, handler) {
    print('${handler?.runtimeType} failed: $error');
  },
);
```

### Closing the logger

When you are done using an `EnLogger` instance, you should clean up its resources. `EnLogger` provides a graceful shutdown mechanism that safely stops accepting new logs and **waits for any pending asynchronous writes or lazy evaluations to finish** before clearing its handlers, ensuring no data is lost.

You can trigger this shutdown using two methods depending on your architectural needs:

* **`close()`**: The preferred, asynchronous method. You can `await` it to guarantee all pending logs have been fully processed and written before proceeding.
* **`dispose()`**: A synchronous wrapper around `close()`. It immediately marks the logger as closed and handles the graceful shutdown in the background (fire-and-forget).

*Note: Both methods are safe to call multiple times (idempotent: a repeated `close()` returns the same future as the first one) and automatically cascade the shutdown to any child instances created via `getConfiguredInstance()`.*

```dart
// Asynchronous (Graceful Shutdown)
await logger.close();

// Synchronous (e.g., inside Flutter lifecycle)
@override
void dispose() {
  logger.dispose();
  super.dispose();
}
```

#### onClose

Override `onClose()` in a handler to release its resources (e.g. send the last batch, close a file). The default implementation does nothing.

* It runs after the pending writes to the handler are completed. `close()` waits for it, `dispose()` doesn't.
* A logger and the instances created from it with `getConfiguredInstance()` can share a handler: the hook runs once, when the last open logger holding it closes. Closing a child never closes a handler its parent still holds, while a handler added only to a child is released when that child closes.
* Loggers created separately don't know about each other: a handler shared by them gets one call from each, so the hook should be safe to run more than once.
* Removing a handler (`removeHandler`, `removeHandlers`, `removeAllHandlers`) doesn't call the hook: whoever removes a handler releases it.
* An error thrown by the hook is reported to `onError` together with the handler. The other handlers are still closed and `close()` completes normally.

> **Warning:** `write`, `onClose()` and lazy providers must not await `close()` on any logger of the family (the logger, its parent and child instances): `close()` waits for them, so it could wait for itself. Calling it without awaiting is safe.

### DevLogHandler

A default Develop console log handler colored.
There is a basic color setup that can be updated.

```dart
  final devLogHandler = DevLogHandler()
    ..configure({Severity.notice: DevLogColor.green()});

```

You can also create custom colors.

```dart
DevLogColor.custom(schema: '\x1B[31m')
```

Colors are only emitted when the current environment is detected to
support ANSI escape codes (based on `stdout.supportsAnsiEscapes`, `false`
on Web). Use `useColors` to override this detection:

```dart
DevLogHandler(useColors: false) // never emit colors
DevLogHandler(useColors: true) // always emit colors
```

### PrintLogHandler

A console log handler that writes with `print` instead of `dart:developer`'s
`log`. Useful in contexts where `developer.log` is not ideal, such as CLI
tools, scripts, and tests.

It shares the same color system, `writeIfContains`/`writeIfNotContains`
filters, and `useColors` override as `DevLogHandler`.

```dart
  final printLogHandler = PrintLogHandler()
    ..configure({Severity.notice: DevLogColor.green()});
```

### JsonLogHandler

Writes each log as one JSON object on one line, using `print`.

```dart
final logger = EnLogger()..addHandler(JsonLogHandler());
logger.error('API call failed', prefix: 'API', tags: {'user': 'guest'});
```

```json
{"timestamp":"2026-12-23T10:15:30.123456Z","severity":"error","message":"API call failed","prefix":"API","tags":{"user":"guest"},"eventId":"3f2b8c1e-9a4d-4e7b-a1c2-5d6e7f8a9b0c","sequenceNumber":0,"isolateName":"main"}
```

The keys, in this order:

| Key | Content | Left out when |
| --- | --- | --- |
| `timestamp` | UTC time in ISO 8601 format | never |
| `severity` | the severity name, e.g. `error` | never |
| `message` | the message | never |
| `prefix` | the prefix, not formatted (`prefixFormat` is ignored) | `null` |
| `error` | the error as a string | `null` |
| `stackTrace` | the stack trace as a string | `null` |
| `tags` | an object | empty |
| `data` | a list of `{name, description, content}` | `null` or empty |
| `eventId` | unique identifier of the event | never |
| `sequenceNumber` | creation order of the log | never |
| `isolateName` | name of the isolate | `null` |
| `callerInfo` | where the log was emitted | `null` |

Use `JsonLogHandler.custom` to redirect the output:

```dart
import 'dart:io';

final handler = JsonLogHandler.custom(printCallback: stderr.writeln);
```

### MemoryLogHandler

Keeps the last `capacity` logs (default `1000`) in memory as `EnLoggerEntry` objects, which hold every value received by `write`. When the capacity is exceeded the oldest entry is dropped. A capacity below 1 throws a `RangeError`.

Logs are written asynchronously: read `entries` after `await logger.close()` (or once the event loop has run). Closing the logger doesn't empty the handler, while `clear()` does.

In a test:

```dart
final memory = MemoryLogHandler();
final logger = EnLogger()..addHandler(memory);

logger.error('API call failed');
await logger.close();

expect(memory.entries.single.message, 'API call failed');
```

In a bug report, one JSON object per line:

```dart
final report = memory.entries
    .map((entry) => jsonEncode(entry.toJson()))
    .join('\n');
```

### CustomHandler

1. Create a custom handler that extends `EnLoggerHandler`;

2. Override `write` method with your custom write operation.

```dart
class FileHandler extends EnLoggerHandler {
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
    _logToFile(message);
  }
}
```

3. Override `can` method to filter logs to complete skip the log evaluation.
```dart
@override
bool can({required Severity severity, String? prefix}) {
  if (isProduction) {
    return severity.atLeastError; // only error and above are evaluated and written
  }
  return true; // every log is evaluated and written (default behavior)
}
```

4. Override `onClose` to release resources when the logger closes, e.g. to send the last batch.
```dart
class BatchHandler extends EnLoggerHandler {
  final List<String> _batch = [];

  @override
  Future<void> write(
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
  }) async {
    _batch.add(message);
    if (_batch.length >= 50) {
      await _flush();
    }
  }

  @override
  Future<void> onClose() => _flush();

  Future<void> _flush() async {
    if (_batch.isEmpty) {
      return;
    }
    final batch = List.of(_batch);
    _batch.clear();
    await _sendLogs(batch); // your transport
  }
}
```

Some examples are shown in the [example](./example/main.dart) project.


[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[package_badge]: https://img.shields.io/pub/v/en_logger.svg
[codecov_badge]: https://img.shields.io/codecov/c/github/MattiaPispisa/en_logger/main?logo=codecov
[codecov_link]: https://app.codecov.io/gh/MattiaPispisa/en_logger/tree/main/packages/en_logger
[ci_badge]: https://img.shields.io/github/actions/workflow/status/MattiaPispisa/en_logger/main.yaml
[ci_link]: https://github.com/MattiaPispisa/en_logger/actions/workflows/main.yaml
[pub_points_badge]: https://img.shields.io/pub/points/en_logger
[pub_link]: https://pub.dev/packages/en_logger
[pub_publisher_badge]: https://img.shields.io/pub/publisher/en_logger
[pub_publisher_link]: https://pub.dev/packages?q=publisher%3Amattiapispisa.it
[pub_likes_badge]: https://img.shields.io/pub/likes/en_logger
