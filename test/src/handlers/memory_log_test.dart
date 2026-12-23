import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

void _write(
  EnLoggerHandler handler, {
  String message = 'message',
  Map<String, dynamic>? tags,
  List<EnLoggerData>? data,
}) {
  handler.write(
    EnLoggerEntry(
      message: message,
      severity: Severity.debug,
      timestamp: DateTime.utc(2025),
      eventId: 'id',
      tags: tags ?? {},
      sequenceNumber: 0,
      data: data,
    ),
  );
}

List<String> _messages(MemoryLogHandler handler) =>
    [for (final entry in handler.entries) entry.message];

void main() {
  group('MemoryLogHandler', () {
    late MemoryLogHandler handler;

    setUp(() {
      handler = MemoryLogHandler();
    });

    test('should keep every write field', () {
      final error = StateError('boom');
      final stackTrace = StackTrace.fromString('#0 a');
      final timestamp = DateTime(2025, 1, 2, 3, 4, 5);
      const data = EnLoggerData(
        name: 'name',
        content: 'content',
        description: 'description',
      );

      handler.write(
        EnLoggerEntry(
          message: 'message',
          severity: Severity.error,
          timestamp: timestamp,
          eventId: 'event',
          tags: {'key': 1},
          sequenceNumber: 7,
          prefix: 'prefix',
          error: error,
          stackTrace: stackTrace,
          data: [data],
          isolateName: 'isolate',
          callerInfo: 'caller',
        ),
      );

      final entry = handler.entries.single;
      expect(entry.message, 'message');
      expect(entry.severity, Severity.error);
      expect(entry.timestamp, same(timestamp));
      expect(entry.eventId, 'event');
      expect(entry.tags, {'key': 1});
      expect(entry.sequenceNumber, 7);
      expect(entry.prefix, 'prefix');
      expect(entry.error, same(error));
      expect(entry.stackTrace, same(stackTrace));
      expect(entry.data, [same(data)]);
      expect(entry.isolateName, 'isolate');
      expect(entry.callerInfo, 'caller');
    });

    test('should keep the entries from the oldest to the newest', () {
      _write(handler, message: 'first');
      _write(handler, message: 'second');
      _write(handler, message: 'third');

      expect(_messages(handler), ['first', 'second', 'third']);
    });

    test('should drop the oldest entries beyond the capacity', () {
      final handler = MemoryLogHandler(capacity: 2);

      _write(handler, message: 'first');
      _write(handler, message: 'second');
      _write(handler, message: 'third');
      _write(handler, message: 'fourth');

      expect(handler.capacity, 2);
      expect(_messages(handler), ['third', 'fourth']);
    });

    test('should keep only the newest entry with a capacity of 1', () {
      final handler = MemoryLogHandler(capacity: 1);

      _write(handler, message: 'first');
      _write(handler, message: 'second');

      expect(_messages(handler), ['second']);
    });

    test('should have a default capacity of 1000', () {
      for (var i = 0; i <= 1000; i++) {
        _write(handler, message: '$i');
      }

      expect(handler.capacity, 1000);
      expect(handler.entries, hasLength(1000));
      expect(handler.entries.first.message, '1');
      expect(handler.entries.last.message, '1000');
    });

    test('should throw a RangeError with a capacity below 1', () {
      expect(() => MemoryLogHandler(capacity: 0), throwsRangeError);
      expect(() => MemoryLogHandler(capacity: -1), throwsRangeError);
    });

    test('should return entries that cannot be modified', () {
      _write(handler);
      final entries = handler.entries;

      expect(entries.clear, throwsUnsupportedError);
      expect(() => entries.add(entries.single), throwsUnsupportedError);
      expect(() => entries[0] = entries.single, throwsUnsupportedError);
      expect(handler.entries, hasLength(1));
    });

    test('should not change a list read earlier', () {
      _write(handler, message: 'first');
      final entries = handler.entries;

      _write(handler, message: 'second');

      expect(entries.map((entry) => entry.message), ['first']);
    });

    test('should not be affected by later changes to tags and data', () {
      const item = EnLoggerData(
        name: 'name',
        content: 'content',
        description: 'description',
      );
      final tags = <String, dynamic>{'key': 'value'};
      final data = [item];

      _write(handler, tags: tags, data: data);
      tags['other'] = 'value';
      data.add(item);

      final entry = handler.entries.single;
      expect(entry.tags, {'key': 'value'});
      expect(entry.data, [same(item)]);
      expect(entry.tags.clear, throwsUnsupportedError);
      expect(entry.data!.clear, throwsUnsupportedError);
    });

    test('should be empty after clear and keep logging', () {
      _write(handler, message: 'first');

      handler.clear();
      expect(handler.entries, isEmpty);

      _write(handler, message: 'second');
      expect(_messages(handler), ['second']);
    });

    test('should keep the entries readable after the logger closes', () async {
      final error = StateError('boom');
      final logger = EnLogger()
        ..addHandler(handler)
        ..debug('first')
        ..error('second', error: error);
      await logger.close();

      expect(_messages(handler), ['first', 'second']);
      expect(handler.entries.last.error, same(error));
    });
  });
}
