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
* **Tags from the app state:** `tagsProvider` adds the current screen, the session or the active trace to every log (see [Tags & Zones](#tags--zones) and [Tracing](#tracing)).
* **Caller info** Indicates the exact location in your source code where the log was emitted
* **Syslog Standards:** All log operations strictly adhere to the standard syslog severity levels (Emergency, Alert, Critical, Error, Warning, Notice, Info, Debug).
* **Web support:** Works on every Dart platform, Web included (`isolateName` and `callerInfo` are `null` on Web, and colors are disabled by default).
* **Ready-to-use Console Logger:** Get started immediately with the included `DevLogHandler`, which outputs beautifully colored and formatted messages straight to your developer console.
* **Structured JSON logs:** `JsonLogHandler` writes each log as one JSON object per line.
* **In-memory logs:** `MemoryLogHandler` keeps the latest logs, ready to be read in tests and bug reports.
* **Custom event ids:** Every log has a unique id, a UUID v4 by default or one from your own generator (see [Event id](#event-id)).
* **Independent handler queues:** A slow handler delays only its own logs (see [Handler queues](#handler-queues)).
* **Runtime configuration:** Turn handlers on or off and change their minimum severity while the app is running, also from JSON (see [Runtime configuration](#runtime-configuration)).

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
    - [Tracing](#tracing)
    - [Caller Info](#caller-info)
    - [Event id](#event-id)
    - [Handler queues](#handler-queues)
    - [Runtime configuration](#runtime-configuration)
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

Lazy messages are not evaluated unless at least one handler is going to write them.
Use them to avoid expensive computations when a log level is disabled (e.g. in production, where debug is often turned off).

The message closure is only called when, for at least one handler, the [active configuration](#runtime-configuration) allows the log and `can` returns `true`.

```dart
logger.lazyDebug(() => 'a lazy debug message');
// The closure is not run if debug is disabled for every handler,
// by the configuration or by `can`
```

By default the configuration filters nothing and `can` returns `true`, so all log levels are written.

The message callbacks (e.g. the closure passed to `lazyDebug`) may be asynchronous. Handle exceptions inside the callback, otherwise they are ignored.

### Tags & Zones
EnLogger can automatically extract contextual data (tags) from Dart's [Zone.current] and attach them to every log event.
By providing `zoneContextKeys` to the constructor, the logger will capture only the specified keys from the current execution zone.

State that doesn't belong to a zone, such as the current screen, can be read with `tagsProvider`, a function that returns the tags to add.

Additionally, every logging method accepts its own `tags` parameter. The handlers will receive a single, merged, and sanitized map containing the tags of all these sources.

```dart
var currentScreen = 'home'; // the state of your app

final logger = EnLogger(
  handlers: [JsonLogHandler()],
  zoneContextKeys: {#userId},
  tagsProvider: () => {'screen': currentScreen},
);

runZoned(
  () {
    // tags: screen: home, userId: 123, custom_key: custom_value
    logger.debug(
      'a debug message',
      prefix: 'API Repository',
      tags: {'custom_key': 'custom_value'},
    );
  },
  zoneValues: {
    #userId: 123,
    #tenantId: 'abc', // not in zoneContextKeys: ignored
  },
);

currentScreen = 'cart';
logger.debug('another message'); // tags: screen: cart
```

| The value belongs to... | Use |
| --- | --- |
| a single log | `tags` of the logging method |
| an operation wrapped in a function (request id, user) | `zoneContextKeys` + `runZoned` |
| the current state of the app (current screen, session) | `tagsProvider` |

If the same key is in more than one source, the most specific one wins:

1. `tags` of the logging method: this log;
2. `zoneContextKeys`: the operation that is running, read from the `Zone`;
3. `tagsProvider`: the current state of the app.

A `null` value from the `Zone` or from `tagsProvider` is ignored, so it never hides the value of another source. A `null` passed to the logging method is kept, and replaces the value of the other sources.

About `tagsProvider`:

* It is synchronous and is called in the log call, once for each written log, so it must be fast. It is not called if no handler writes the log.
* It is shared with the instances created with `getConfiguredInstance()`.
* Return strings, numbers or booleans that are already computed, e.g. `span.traceId` and not `span`: other objects are converted with `toString()` later, so the log may contain a newer state of the object.
* To use several sources, join them with the spread operator: `() => {...sessionTags(), ...tracingTags()}`.

### Tracing

To correlate logs with traces, add the ids as tags. `en_logger` doesn't generate ids and has no dedicated fields for them: they come from your tracing SDK or from your code, and you choose the tag names (`trace_id` and `span_id` here).

**Your app opens the operation.** Put the ids in the `Zone`:

```dart
final logger = EnLogger(
  handlers: [JsonLogHandler()],
  zoneContextKeys: {'trace_id', 'span_id'},
);

await runZoned(
  () => orderService.create(id), // logs as usual, unaware of the trace
  zoneValues: {'trace_id': traceId, 'span_id': spanId},
);
```

**Your SDK exposes the active span synchronously.** Read it with `tagsProvider`:

```dart
final logger = EnLogger(
  handlers: [JsonLogHandler()],
  tagsProvider: () {
    // `activeSpan()` is a placeholder for the call of your tracing SDK
    final span = activeSpan();
    return {'trace_id': span?.traceId, 'span_id': span?.spanId};
  },
);
```

Use one of the two for each key: the `Zone` wins over `tagsProvider`. If both set `span_id`, an inner span opened by a library, which only the provider can see, stays hidden by the value in the `Zone`.

**Sentry.** In [`sentry`](https://pub.dev/packages/sentry) 10.10.0, with the default `stream` trace lifecycle, there is no public API to read the active span: the span of `Sentry.startSpan` is in the `Zone` under a private key (`Sentry.getSpan()` returns `null` there), and the navigation and tap spans are global state. For your own operations, copy the ids into the `Zone` inside the callback of `Sentry.startSpan`, with the `zoneContextKeys` shown above:

```dart
await Sentry.startSpan(
  'create order',
  (span) => runZoned(
    () => orderService.create(id),
    zoneValues: {
      'trace_id': span.traceId.toString(),
      'span_id': span.spanId.toString(),
    },
  ),
);
```

The ids are those of the span received by the callback: a span opened inside it doesn't change them. If Sentry doesn't record the span (e.g. tracing is not enabled), the ids are all zeros.

> **Warning:** a handler must not read the active span in `write`, use `entry.tags` instead. `write` runs after the log call, when the span may be closed or another one may be active. This also applies to SDK calls that read it on their own: if a handler calls `Sentry.logger.info` and the span closes right after the log call, the log reaches Sentry without its `span_id`.

### Caller info
`callerInfo` captures the exact location in your source code where a log was emitted. It provides the function name, file path, and line number (e.g., `AuthRepository.login (/lib/auth_repository.dart:142:5)`). 

While an error `stackTrace` shows you where an exception *crashed*, `callerInfo` pinpoints exactly where you *wrote* the log statement.

Because extracting stack traces is a CPU-intensive operation, this feature is disabled by default. You can explicitly enable it when initializing `EnLogger`:

```dart
final logger = EnLogger(includeCallerInfo: true);
```

> `callerInfo` relies on the Dart VM stack trace format, so it is not available on Web (it is always `null`).

### Event id

Every log has an `eventId`, a UUID v4 by default. To use your own ids, pass an `EnLoggerEventIdGenerator` to the logger, as shown in the [example](./example/main.dart).

### Handler queues

Each handler has its own write queue:

* A handler receives its logs in order (FIFO), and the next `write` starts only when the previous one is completed.
* A slow handler delays only its own logs. The other handlers don't wait for it.
* There is no guaranteed order between different handlers. Use `sortedBySequenceNumber()` on a collection of `EnLoggerEntry` to reorder the logs.
* A lazy message or data provider is evaluated once per log, and its result is shared by all the handlers. A slow provider delays only the handlers that receive that log, so the providers of different logs can be running at the same time.
* `close()` waits for the pending logs of all the handlers.

The logs waiting for a slow handler stay in memory until it writes them.

A logger and the instances created from it with `getConfiguredInstance()` share the queue of a handler. Loggers created separately don't coordinate: if they share a handler, their writes to it can be in progress at the same time.

### Runtime configuration

Choose what to log with an injectable configuration, for all the handlers or for a single one. It can be replaced while the app is running:

```dart
final logger = EnLogger(
  handlers: [
    PrintLogHandler(handlerId: 'console'),
    JsonLogHandler(handlerId: 'json'),
  ],
  config: const EnLoggerConfig(
    minSeverity: Severity.warning,
    handlers: {'json': EnLoggerHandlerConfig(enabled: false)},
  ),
);

// later, e.g. from a remote configuration
logger.applyConfig(EnLoggerConfig.fromJson(json));
```

The JSON format and all the rules are described in the documentation of [`EnLoggerConfig`](./lib/src/model/config.dart).

### Error handling

A failing handler never stops the logger: if a handler (or a lazy message/data provider) throws, the other handlers still write the log, and the following logs are written as usual.

Use `onError` to be notified of these errors (`handler` is `null` if the error doesn't come from a handler, e.g. a custom [event id generator](#event-id) fails):

```dart
final logger = EnLogger(
  onError: (error, stackTrace, handler) {
    print('${handler?.runtimeType} failed: $error');
  },
);
```

If the `toString()` of a tag throws, the error is reported to `onError` once, with a `null` `handler`. That log is not written by any handler. The following logs are written as usual.

For [`tagsProvider`](#tags--zones) there are two cases:

* The provider throws: the error is reported to `onError`, with a `null` `handler`, and the log is written without any of the provider's tags.
* The `toString()` of a value it returned throws: as for any other tag, the log is not written.

Return strings, numbers or booleans.

If the provider, or `onError` while it receives the provider's error, writes a log, that log is written without the provider's tags, to avoid an infinite recursion. This has two limits:

* It covers only logs written synchronously: an `onError` that logs after an `await` is not protected.
* It doesn't cover an `onError` that logs when the `toString()` of a returned value fails: if that `toString()` always fails, the loop never ends.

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

Fields without a value are left out, and the prefix is written as it is, without `prefixFormat`. All the keys are described in the documentation of [`EnLoggerEntry.toJson`](./lib/src/model/entry.dart).

Use `JsonLogHandler.custom` to redirect the output:

```dart
import 'dart:io';

final handler = JsonLogHandler.custom(printCallback: stderr.writeln);
```

### MemoryLogHandler

Keeps the last `capacity` logs (default `1000`) in memory, as the `EnLoggerEntry` objects received by `write`. When the capacity is exceeded the oldest entry is dropped. A capacity below 1 throws a `RangeError`.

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

2. Override `write` method with your custom write operation. It receives an `EnLoggerEntry` that holds every value of the log.

```dart
class FileHandler extends EnLoggerHandler {
  @override
  void write(EnLoggerEntry entry) {
    _logToFile(entry.message);
  }
}
```

`write` returns `FutureOr<void>`, so it can be `void` or `Future<void>`. The logger waits for the returned `Future` before writing the next log to the same handler (see [Handler queues](#handler-queues)).

The same entry is passed to all the handlers, so it is read-only: `tags`, the lists inside them and `data` can't be modified. Copy them if you need to change them.

3. Override `can` method to filter logs to complete skip the log evaluation. It is called only for the logs allowed by the [configuration](#runtime-configuration).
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
  Future<void> write(EnLoggerEntry entry) async {
    _batch.add(entry.message);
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

5. Accept `super.handlerId` in the constructor to make the handler [configurable](#runtime-configuration) by id.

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
