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

* **Log once, write anywhere:** each log reaches all your handlers. Use the included ones or [write your own](#customhandler) for files, Sentry, Datadog...
* **Ready-to-use handlers:** colored [console](#devloghandler), [print](#printloghandler), [JSON](#jsonloghandler) and [in-memory](#memoryloghandler).
* **[Lazy messages](#lazy-messages):** expensive messages are not computed if no handler writes them.
* **[Tags & Zones](#tags--zones):** context added to every log from the `Zone` or from the app state, [trace ids](#tracing) included.
* **[Runtime configuration](#runtime-configuration):** change handlers and severities while the app is running, also from JSON.
* **[Independent queues](#handler-queues):** a slow handler delays only its own logs.
* **Syslog severities:** Emergency, Alert, Critical, Error, Warning, Notice, Info, Debug.
* **Every platform**, Web included, with no dependencies.

This page shows the main points. All the rules are in the [API documentation][docs], and a complete program is in the [example](./example/main.dart).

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

---

## Installation

```yaml
dependencies:
  en_logger:
```

---

## Configuration

### Fast setup

```dart
final logger = EnLogger()..addHandler(DevLogHandler());

logger.debug('Arrived here');
logger.error('Error deserializing data');
```

---

### Prefix

Logs can have a prefix, with its own style.

```dart
final logger = EnLogger(
  defaultPrefixFormat: const PrefixFormat(
    startFormat: '[',
    endFormat: ']',
    style: PrefixStyle.uppercaseSnakeCase,
  ),
)..addHandler(PrintLogHandler());

logger.debug('get data', prefix: 'Auth repository');
// [AUTH_REPOSITORY] get data
```

---

### Data

Attach serialized data, file contents and more to a log.

```dart
logger.error(
  'error',
  data: [
    EnLoggerData(
      name: 'response',
      content: jsonEncode('BE data'),
      description: 'serialized BE response',
    ),
  ],
);
```

---

### Instances

Create an instance for a scope, such as a repository, to avoid repeating its prefix.

```dart
final apiLogger = logger.getConfiguredInstance(prefix: 'API Repository');

apiLogger.debug('a message'); // prefix: API Repository
apiLogger.debug('a message', prefix: 'Custom'); // prefix: Custom
```

---

### Lazy messages

The closure runs only if at least one handler writes the log. It can be asynchronous.

```dart
logger.lazyDebug(() => 'an expensive message');
```

---

### Tags & Zones

Tags are the context of a log. They come from three sources:

* **provider:** `tagsProvider`, the current state of the app (screen, session);
* **zone:** `zoneContextKeys`, the operation that is running (request id, user);
* **entry:** `tags` of the logging method, this log only.

On equal keys: `provider < zone < entry`.

```dart
var currentScreen = 'home'; // the state of your app

final logger = EnLogger(
  handlers: [JsonLogHandler()],
  tagsProvider: () => {'screen': currentScreen},
  zoneContextKeys: {#userId},
);

runZoned(
  () => logger.debug('a message', tags: {'key': 'value'}),
  zoneValues: {#userId: 123},
);
// tags: screen: home, userId: 123, key: value
```

See [`EnLoggerTagsProvider`][tags_docs] for all the rules.

---

### Tracing

Trace ids are tags: they come from your tracing SDK or from your code. Put them in the `Zone` where the operation starts:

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

If your SDK exposes the active span, read it with a `tagsProvider` instead. See [`EnLoggerTagsProvider`][tags_docs] for the details and for Sentry.

---

### Caller info

`callerInfo` is the place in your code where the log was written, e.g. `AuthRepository.login (/lib/auth_repository.dart:142:5)`. It is expensive, so it is disabled by default. Not available on Web.

```dart
final logger = EnLogger(includeCallerInfo: true);
```

---

### Event id

Every log has an `eventId`, a UUID v4 by default. Pass an [`EnLoggerEventIdGenerator`][event_id_docs] as `eventIdGenerator` to use your own ids.

---

### Handler queues

Each handler writes its logs one at a time, in order, without waiting for the other handlers. There is no order between different handlers: `sortedBySequenceNumber()` restores it.

See [`EnLoggerHandler.write`][write_docs] for all the rules.

---

### Runtime configuration

Choose what to log, for all the handlers or for a single one, and change it while the app is running.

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

See [`EnLoggerConfig`][config_docs] for the JSON format.

---

### Error handling

A failing handler never stops the logger nor the other handlers. Use `onError` to be notified: `handler` is `null` if the error doesn't come from a handler.

```dart
final logger = EnLogger(
  onError: (error, stackTrace, handler) {
    print('${handler?.runtimeType} failed: $error');
  },
);
```

---

### Closing the logger

```dart
await logger.close(); // waits for the pending logs
logger.dispose(); // the same, without waiting: e.g. in a Flutter `dispose`
```

Both also close the instances created with `getConfiguredInstance()`, and call `onClose()` on the handlers to release their resources.

> **Warning:** `write`, `onClose()` and lazy closures must not await `close()`: it waits for them.

See [`close`][close_docs] and [`onClose`][on_close_docs] for all the rules.

---

### DevLogHandler

Writes colored logs to the developer console.

```dart
final devLogHandler = DevLogHandler()
  ..configure({
    Severity.notice: const DevLogColor.green(),
    Severity.debug: const DevLogColor.custom(schema: '\x1B[31m'),
  });
```

Colors are used only where they are supported. Set `useColors` to force them on or off.

---

### PrintLogHandler

Like `DevLogHandler`, but it writes with `print`: useful in CLI tools, scripts and tests.

---

### JsonLogHandler

Writes each log as one JSON object per line.

```dart
final logger = EnLogger()..addHandler(JsonLogHandler());
logger.error('API call failed', prefix: 'API', tags: {'user': 'guest'});
```

```json
{"timestamp":"2026-12-23T10:15:30.123456Z","severity":"error","message":"API call failed","prefix":"API","tags":{"user":"guest"},"eventId":"3f2b8c1e-9a4d-4e7b-a1c2-5d6e7f8a9b0c","sequenceNumber":0,"isolateName":"main"}
```

Use `JsonLogHandler.custom` to redirect the output. See [`EnLoggerEntry.toJson`][to_json_docs] for all the keys.

---

### MemoryLogHandler

Keeps the latest logs in memory, for tests and bug reports.

```dart
final memory = MemoryLogHandler(capacity: 100);
final logger = EnLogger()..addHandler(memory);

logger.error('API call failed');
await logger.close(); // logs are written asynchronously

expect(memory.entries.single.message, 'API call failed');
```

---

### CustomHandler

Extend `EnLoggerHandler` and override `write`. The other members are optional.

```dart
class FileHandler extends EnLoggerHandler {
  // the id makes the handler configurable at runtime
  FileHandler({super.handlerId});

  // which logs to write, all by default
  @override
  bool can({required Severity severity, String? prefix}) =>
      severity.atLeastError;

  // the next log waits for this one
  @override
  Future<void> write(EnLoggerEntry entry) => _logToFile(entry.message);

  // called when the logger closes
  @override
  Future<void> onClose() => _closeFile();
}
```

The entry is read-only and shared by all the handlers. See [`EnLoggerHandler`][handler_docs] for all the rules, and the [example](./example/main.dart) for a Sentry handler.

---

[docs]: https://pub.dev/documentation/en_logger/latest/
[tags_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerTagsProvider.html
[event_id_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerEventIdGenerator-class.html
[write_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerHandler/write.html
[config_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerConfig/EnLoggerConfig.fromJson.html
[close_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLogger/close.html
[on_close_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerHandler/onClose.html
[to_json_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerEntry/toJson.html
[handler_docs]: https://pub.dev/documentation/en_logger/latest/en_logger/EnLoggerHandler-class.html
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
