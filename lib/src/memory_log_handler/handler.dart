import 'dart:collection';

import 'package:en_logger/en_logger.dart';

/// {@template memory_log_handler}
/// # MemoryLogHandler
/// ## Description
/// Concrete implementation of [EnLoggerHandler].
///
/// Keeps the last [capacity] logs in memory, as [EnLoggerEntry] objects, so
/// they can be read back in tests and bug reports.
/// When the capacity is exceeded the oldest entry is dropped.
///
/// Logs are written asynchronously: a log isn't in [entries] right after the
/// logging call. It is there once the event loop has run, or after
/// `await logger.close()`. Closing the logger doesn't empty the handler.
///
/// Entries keep their error objects in memory until they are dropped or
/// [clear] is called.
///
/// The [prefixFormat] is ignored: the prefix is kept as it is.
///
/// ## Example:
/// Check the logs in a test:
/// ```dart
/// final memory = MemoryLogHandler();
/// final logger = EnLogger()..addHandler(memory);
///
/// logger.error('API call failed');
/// await logger.close();
///
/// expect(memory.entries.single.message, 'API call failed');
/// ```
///
/// Attach the logs to a bug report, one JSON object per line:
/// ```dart
/// final report = memory.entries
///     .map((entry) => jsonEncode(entry.toJson()))
///     .join('\n');
/// ```
/// {@endtemplate}
class MemoryLogHandler extends EnLoggerHandler {
  /// # Constructor
  /// ## Description
  /// Creates a new [MemoryLogHandler] instance.
  ///
  /// ## Parameters
  /// [capacity] - Maximum number of entries to keep. Defaults to `1000`.
  /// A value below 1 throws a [RangeError].
  ///
  /// {@macro memory_log_handler}
  MemoryLogHandler({this.capacity = 1000}) {
    if (capacity < 1) {
      throw RangeError.range(capacity, 1, null, 'capacity');
    }
  }

  /// Maximum number of entries kept.
  final int capacity;

  final ListQueue<EnLoggerEntry> _entries = ListQueue<EnLoggerEntry>();

  /// The logs kept, from the oldest to the newest.
  ///
  /// The list can't be modified and doesn't change after new logs:
  /// read the property again to see them.
  List<EnLoggerEntry> get entries => List<EnLoggerEntry>.unmodifiable(_entries);

  /// Removes all the entries.
  void clear() => _entries.clear();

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
    _entries.add(
      EnLoggerEntry(
        message: message,
        severity: severity,
        timestamp: timestamp,
        eventId: eventId,
        tags: Map<String, dynamic>.unmodifiable(tags),
        sequenceNumber: sequenceNumber,
        prefix: prefix,
        error: error,
        stackTrace: stackTrace,
        data: data == null ? null : List<EnLoggerData>.unmodifiable(data),
        isolateName: isolateName,
        callerInfo: callerInfo,
      ),
    );

    if (_entries.length > capacity) {
      _entries.removeFirst();
    }
  }
}
