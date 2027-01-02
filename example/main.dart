// ignore_for_file: avoid_print just for example

import 'dart:async';
import 'dart:convert';

import 'package:en_logger/en_logger.dart';
import 'package:sentry/sentry.dart';

void main(List<String> args) async {
  // a custom handler that under the hood use sentry
  // final sentry = await SentryHandler.init();

  // default handler configured
  // the handlerId is used to configure the handler at runtime
  final devLogHandler = DevLogHandler(handlerId: 'dev')
    ..configure({
      Severity.notice: const DevLogColor.green(),
    });

  // a print-based handler, useful for CLI tools, scripts, and tests
  final printLogHandler = PrintLogHandler(handlerId: 'print');

  // one JSON object per line
  final jsonLogHandler = JsonLogHandler(handlerId: 'json');

  // keeps the latest logs in memory
  final memoryLogHandler = MemoryLogHandler(capacity: 100);

  // the state of the app, e.g. updated by the navigation
  var currentScreen = 'home';

  // an enLogger with a default prefix format
  final logger = EnLogger(
    zoneContextKeys: {#userId},
    includeCallerInfo: true,
    // called for each written log
    tagsProvider: () => {'screen': currentScreen},
    // by default the ids are UUIDs (version 4)
    eventIdGenerator: SessionEventIdGenerator('session-42'),
    defaultPrefixFormat: const PrefixFormat(
      startFormat: '[',
      endFormat: ']',
    ),
  )
    ..addHandlers([
      // sentry,
      VerbosePrintHandler(handlerId: 'verbose'),
      devLogHandler,
      printLogHandler,
      jsonLogHandler,
      memoryLogHandler,
      BatchPrintHandler(),
    ])

    // debug log
    ..debug('a debug message')

    // error with data
    ..error(
      'error',
      data: [
        EnLoggerData(
          name: 'response',
          content: jsonEncode('BE data'),
          description: 'serialized BE response',
        ),
      ],
    );

  // the tags of the next logs have the new screen
  currentScreen = 'cart';
  logger.info('item added to the cart');

  runZoned(
    () {
      // In addition to the method tags, the zoneContextKeys
      // values will be extracted from the zones

      // logger instance with prefix
      logger.getConfiguredInstance(prefix: 'API Repository')

        // [API Repository] a debug message
        ..debug('a debug message')

        // [Custom prefix] a debug message
        ..error(
          'error',
          prefix: 'Custom prefix',
        );
    },
    zoneValues: {#userId: '123'},
  );

  // Lazy: closure is only run if at least one handler will write
  // (e.g. can(severity) is true)
  logger
    ..lazyDebug(() => 'expensive debug message')
    ..lazyError(() => 'error from sync computation')
    // lazy callback can be asynchronous
    ..lazyInfo(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return 'heavy computation';
    });

  // replace the configuration while the app is running: it can be read from
  // a file, a remote configuration, ...
  const source = '''
{
  "minSeverity": "warning",
  "handlers": {
    "print": { "minSeverity": "debug" },
    "verbose": { "enabled": false },
    "json": { "enabled": false }
  }
}
''';
  logger
    ..applyConfig(
      EnLoggerConfig.fromJson(jsonDecode(source) as Map<String, Object?>),
    )
    // only the print handler writes it
    ..debug('a debug message after the new configuration')
    // verbose and json handlers are turned off
    ..warning('a warning after the new configuration');

  // close the logger
  // wait for all pending logs to be written before closing the logger
  await logger.close();

  // logger is closed, so this message won't be written
  logger.debug('a debug message');

  print(logger.closed); // true

  // entries are still available after close
  print('${memoryLogHandler.entries.length} logs in memory');
  print(jsonEncode(memoryLogHandler.entries.first.toJson()));
}

/// Ids made of a session id and a counter.
class SessionEventIdGenerator implements EnLoggerEventIdGenerator {
  SessionEventIdGenerator(this.sessionId);

  final String sessionId;
  int _count = 0;

  @override
  String generate() => '$sessionId-${_count++}';
}

/// Collects the messages and prints them all when the logger closes.
class BatchPrintHandler extends EnLoggerHandler {
  final List<String> _batch = [];

  @override
  void write(EnLoggerEntry entry) {
    _batch.add(entry.message);
  }

  @override
  void onClose() {
    print('batch of ${_batch.length} logs: ${_batch.join(', ')}');
    _batch.clear();
  }
}

class SentryHandler extends EnLoggerHandler {
  SentryHandler._();

  static Future<SentryHandler> init() async {
    await Sentry.init(
      (options) {
        options.dsn = 'https://example@sentry.io/example';
      },
    );
    return SentryHandler._();
  }

  @override
  void write(EnLoggerEntry entry) {
    // just a simple example
    // fine tune your implementation...
    if (entry.severity.atLeastError) {
      Sentry.captureException(entry.message, stackTrace: entry.stackTrace);
      return;
    }
    Sentry.captureMessage(entry.message);
  }
}

/// Prints every value of the entry as indented JSON.
class VerbosePrintHandler extends EnLoggerHandler {
  VerbosePrintHandler({super.handlerId});

  @override
  void write(EnLoggerEntry entry) {
    print(const JsonEncoder.withIndent('  ').convert(entry.toJson()));
  }
}
