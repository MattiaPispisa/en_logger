import 'dart:convert';

import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

class _Custom {
  @override
  String toString() => 'custom value';
}

EnLoggerEntry _entry({
  Map<String, dynamic> tags = const {},
  String? prefix,
  List<EnLoggerData>? data,
  DateTime? timestamp,
  Object? error,
  StackTrace? stackTrace,
  int sequenceNumber = 0,
  EnLoggerTraceContext? traceContext,
}) {
  return EnLoggerEntry(
    message: 'message',
    severity: Severity.debug,
    timestamp: timestamp ?? DateTime.utc(2025),
    eventId: 'id',
    tags: tags,
    sequenceNumber: sequenceNumber,
    prefix: prefix,
    data: data,
    error: error,
    stackTrace: stackTrace,
    traceContext: traceContext,
  );
}

void main() {
  group('EnLoggerEntry', () {
    test('should convert all the fields to json in a fixed order', () {
      final json = EnLoggerEntry(
        message: 'message',
        severity: Severity.error,
        timestamp: DateTime.utc(2025, 1, 2, 3, 4, 5, 6),
        eventId: 'id',
        tags: {
          'string': 'value',
          'bool': true,
          'int': 1,
          'double': 1.5,
          'null': null,
          'list': ['a', 2],
          'message': 'not the built-in one',
        },
        sequenceNumber: 7,
        prefix: 'prefix',
        error: 'error',
        stackTrace: StackTrace.fromString('stack'),
        data: const [
          EnLoggerData(
            name: 'name',
            content: 'content',
            description: 'description',
          ),
        ],
        isolateName: 'main',
        callerInfo: 'file.dart:1',
      ).toJson();

      expect(json, {
        'timestamp': '2025-01-02T03:04:05.006Z',
        'severity': 'error',
        'message': 'message',
        'prefix': 'prefix',
        'error': 'error',
        'stackTrace': 'stack',
        'tags': {
          'string': 'value',
          'bool': true,
          'int': 1,
          'double': 1.5,
          'null': null,
          'list': ['a', 2],
          'message': 'not the built-in one',
        },
        'data': [
          {'name': 'name', 'description': 'description', 'content': 'content'},
        ],
        'eventId': 'id',
        'sequenceNumber': 7,
        'isolateName': 'main',
        'callerInfo': 'file.dart:1',
      });
      expect(json.keys.toList(), [
        'timestamp',
        'severity',
        'message',
        'prefix',
        'error',
        'stackTrace',
        'tags',
        'data',
        'eventId',
        'sequenceNumber',
        'isolateName',
        'callerInfo',
      ]);
      final data = json['data']! as List<Object?>;
      expect(
        (data.single! as Map<String, Object?>).keys.toList(),
        ['name', 'description', 'content'],
      );
    });

    test('should leave out the missing optional fields', () {
      final json = _entry().toJson();

      expect(json, {
        'timestamp': '2025-01-01T00:00:00.000Z',
        'severity': 'debug',
        'message': 'message',
        'eventId': 'id',
        'sequenceNumber': 0,
      });
      expect(json.keys.toList(), [
        'timestamp',
        'severity',
        'message',
        'eventId',
        'sequenceNumber',
      ]);
    });

    test('should leave out empty data and keep an empty prefix', () {
      final json = _entry(data: [], prefix: '').toJson();

      expect(json.containsKey('data'), isFalse);
      expect(json['prefix'], '');
    });

    test('should convert a local timestamp to UTC', () {
      final timestamp = DateTime(2025, 6, 1, 12);

      final json = _entry(timestamp: timestamp).toJson();

      expect(json['timestamp'], timestamp.toUtc().toIso8601String());
      expect(json['timestamp'], endsWith('Z'));
    });

    test('should convert error and stack trace only in the json', () {
      final error = _Custom();
      final stackTrace = StackTrace.fromString('stack');
      final entry = _entry(error: error, stackTrace: stackTrace);

      final json = entry.toJson();

      expect(json['error'], 'custom value');
      expect(json['stackTrace'], 'stack');
      expect(entry.error, same(error));
      expect(entry.stackTrace, same(stackTrace));
    });

    test('should convert the tag values json does not accept', () {
      final entry = _entry(
        tags: {
          'nan': double.nan,
          'infinity': double.infinity,
          'list': [
            double.nan,
            double.negativeInfinity,
            _Custom(),
            'a',
            null,
            [double.infinity],
          ],
          'custom': _Custom(),
        },
      );

      final json = entry.toJson();

      expect(json['tags'], {
        'nan': 'NaN',
        'infinity': 'Infinity',
        'list': [
          'NaN',
          '-Infinity',
          'custom value',
          'a',
          null,
          ['Infinity'],
        ],
        'custom': 'custom value',
      });
      expect(() => jsonEncode(json), returnsNormally);
      expect(entry.tags['custom'], isA<_Custom>());
    });

    test('should write the trace as the last keys', () {
      final json = EnLoggerEntry(
        message: 'message',
        severity: Severity.debug,
        timestamp: DateTime.utc(2025),
        eventId: 'id',
        tags: const {},
        sequenceNumber: 0,
        isolateName: 'main',
        callerInfo: 'file.dart:1',
        traceContext: const EnLoggerTraceContext(
          traceId: '4bf92f3577b34da6a3ce929d0e0e4736',
          spanId: '00f067aa0ba902b7',
          traceFlags: 1,
        ),
      ).toJson();

      expect(json['trace_id'], '4bf92f3577b34da6a3ce929d0e0e4736');
      expect(json['span_id'], '00f067aa0ba902b7');
      expect(json['trace_flags'], '01');
      expect(json.keys.toList(), [
        'timestamp',
        'severity',
        'message',
        'eventId',
        'sequenceNumber',
        'isolateName',
        'callerInfo',
        'trace_id',
        'span_id',
        'trace_flags',
      ]);
    });

    test('should write the trace flags as two lowercase hex digits', () {
      for (final (flags, expected) in [(0, '00'), (10, '0a'), (255, 'ff')]) {
        final json = _entry(
          traceContext: EnLoggerTraceContext(
            traceId: '4bf92f3577b34da6a3ce929d0e0e4736',
            traceFlags: flags,
          ),
        ).toJson();

        expect(json['trace_flags'], expected);
      }
    });

    test('should leave out the missing span id and trace flags', () {
      final json = _entry(
        traceContext: const EnLoggerTraceContext(
          traceId: '4bf92f3577b34da6a3ce929d0e0e4736',
        ),
      ).toJson();

      expect(json['trace_id'], '4bf92f3577b34da6a3ce929d0e0e4736');
      expect(json.containsKey('span_id'), isFalse);
      expect(json.containsKey('trace_flags'), isFalse);
    });

    test('should leave out all the trace keys without a trace', () {
      final json = _entry().toJson();

      expect(json.containsKey('trace_id'), isFalse);
      expect(json.containsKey('span_id'), isFalse);
      expect(json.containsKey('trace_flags'), isFalse);
    });
  });

  group('EnLoggerEntryIterable', () {
    test('should sort the entries in the order the logs were created', () {
      final entries = [
        for (final number in [2, 0, 3, 1]) _entry(sequenceNumber: number),
      ];

      final sorted = entries.sortedBySequenceNumber();

      expect([for (final e in sorted) e.sequenceNumber], [0, 1, 2, 3]);
      expect(
        [for (final e in entries) e.sequenceNumber],
        [2, 0, 3, 1],
        reason: 'the original list must not change',
      );
    });

    test('should sort an empty iterable', () {
      expect(const <EnLoggerEntry>[].sortedBySequenceNumber(), isEmpty);
    });
  });
}
