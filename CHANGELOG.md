## [3.2.0] - 2027-01-02

### Added

- `EnLogger(tagsProvider: ...)`: tags read from the current state of the app, such as the current screen, the session or the active trace. The provider is called synchronously in the log call, once for each written log, and is shared with the instances created with `getConfiguredInstance`. On equal keys the `tags` of the logging method win, then the `Zone`, then the provider; `null` values of the provider are ignored. If the provider throws, the error is reported to `onError` and the log is written without its tags. If the `toString()` of a value it returned throws, the log is not written.
- `EnLoggerTagsProvider`: the type of the provider.

## [3.1.0] - 2026-12-24

### Added

- `EnLogger(eventIdGenerator: ...)`: custom `eventId` generator, through the `EnLoggerEventIdGenerator` interface. `EnLoggerUuidV4Generator` is the default. If the generator throws, the error is reported to `onError` and the log is not written.
- `EnLoggerConfig` and `EnLogger.applyConfig`: turn the logs on or off and set their minimum severity at runtime, for all the handlers or for a single one. It can be read from JSON with `EnLoggerConfig.fromJson`.
- `EnLoggerHandler.handlerId`: id used by the configuration to refer to a handler. Classes that `implements EnLoggerHandler` by hand, instead of extending it, need to add `handlerId`.
- `sortedBySequenceNumber()`: extension on `Iterable<EnLoggerEntry>` that returns the logs in the order they were created.
- `Severity.atLeast` and `Severity.atMost`, to compare two severities, and a getter for each severity (e.g. `isError`).

### Changed

- Each handler now has its own write queue: a slow handler no longer blocks the others, and the order between different handlers is not guaranteed.
- Lazy providers of different logs can now be evaluated at the same time.

## [3.0.0] - 2026-12-23

### Changed

- **BREAKING:** `EnLoggerHandler.write` now receives a single `EnLoggerEntry` and returns `FutureOr<void>`.
- **BREAKING:** The entry is shared by all the handlers: its `tags` and `data` are read-only.
- **BREAKING:** `EnLoggerEntry` and `EnLoggerData` are now `final` classes.
- **BREAKING:** The minimum SDK is now Dart 3.0.
- A tag whose `toString()` throws is now reported to `onError` only once, with a `null` `handler`.

## [2.2.0] - 2026-12-23

### Added

- `JsonLogHandler`: writes each log as one JSON object on one line, with `print` or a custom callback.
- `MemoryLogHandler`: keeps the latest logs in memory, for tests and bug reports.
- `EnLoggerEntry`: a single log event, with `toJson()`.
- `EnLoggerHandler.onClose`: hook called when the logger closes, to release the resources held by a handler. Classes that `implements EnLoggerHandler` by hand, instead of extending it, need to add `onClose()`.

### Changed

- A repeated `close()` now waits for the first one to finish, so code inside a handler or a lazy provider must not await it.

## [2.1.0] - 2026-10-04

### Added

- `EnLogger(onError: ...)`: optional callback invoked when a handler (`write` or `can`) or a lazy message/data provider throws. Shared with the instances created with `getConfiguredInstance`.
- `PrintLogHandler`: a console log handler that writes with `print`. Useful for CLI tools, scripts, and tests. Shares the same color system and message filters as `DevLogHandler`.

### Fixed

- A handler or a lazy provider throwing no longer stops the logger: previously every following log was silently dropped, for all handlers. Now each handler is isolated: a failing handler doesn't prevent the other handlers, nor the following logs, from being written.
- `EnLogger` now works on Web: `Isolate.current` is no longer accessed on platforms without `dart:isolate` (it threw `Unsupported operation: Isolate.current` on every log). `isolateName` is `null` there.
- `DevLogHandler` now colors every line of a multi-line message, instead of only coloring the first line in consoles that render each line as a separate event (e.g. a browser's expanded console view).
- ANSI color codes are now only emitted when the current environment is detected to support them (or when `useColors: true` is explicitly set). Previously, colors were always emitted, which could leak raw ANSI escape codes into consoles that don't interpret them.

## [2.0.0] - 2026-05-28

### Added

- **BREAKING:** `Handler.write` now receives additional parameters: `error`, `tags`, `eventId`, `timestamp`, and `sequenceNumber`.
- **Core Observability Enhancements:** Every log event now automatically generates and forwards the following to the `Handler`:
  - A unique `eventId`.
  - A `callerInfo`, where the user call the log method
  - A `isolateName`, the `debugName` of the isolate where the log method is executed
  - A `timestamp`, captured immediately before any async queueing or lazy processing.
  - A globally incrementing `sequenceNumber` to guarantee the absolute chronological creation order of the logs.
- **Error Disambiguation:** Separated the `error` object from the text `message` for logs with a severity of `error` or higher by introducing a dedicated `error` property.
- **Tags:** Added `tags`, an optional map of additional encodable key-value pairs to attach to log messages.
- **Zone Context Extraction:** Added `zoneContextKeys`. `EnLogger` can now automatically extract specified keys from the current `Zone`, merge them with method-specific `tags`, and forward the unified map to the `Handler`.

### Changed

- **Breaking**: Rename ~~PrinterHandler~~ to `DevLogHandler`, ~~PrinterColorConfiguration~~ to `DevLogColorConfiguration`, ~~PrinterColor~~ to `DevLogColor`
- Preserve logs order (fifo) when lazy methods are used 


## [1.3.0] - 2026-02-24

### Added

- Added `lazy` behavior to `EnLogger`
- Added `dispose` and `close` methods to `EnLogger`

### Changed

- chore: improved documentation (README and code documentation)

## [1.2.1] - 2026-01-17

### Changed

- chore: Improved documentation

## [1.2.0] - 2025-02-09

### Added

- new `PrefixFormat` constructor: `PrefixFormat-snakeSquare`

### Changed

- Added default prefixFormat on `PrinterHandler`
- chore: Improved example, readme
- chore: More tests

## [1.1.1] - 2024-07-25

### Fix

- chore: Documented new public api

## [1.1.0] - 2024-07-25

### Added

- test for 100% coverage

## [1.0.1] - 2024-07-20

### Fixed

- fixed `PrinterHandler.write`

## [1.0.0] - 2024-07-20

### First release

- EnLogger
- PrinterHandler