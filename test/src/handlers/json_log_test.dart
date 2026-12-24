import 'dart:async';
import 'dart:convert';

import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

class _ErrorJsonLogHandler extends JsonLogHandler {
  _ErrorJsonLogHandler(PrintLogCallback printCallback)
      : super.custom(printCallback: printCallback);

  @override
  bool can({required Severity severity, String? prefix}) =>
      severity.atLeastError;
}

Map<String, dynamic> _decode(String line) =>
    jsonDecode(line) as Map<String, dynamic>;

void _write(
  EnLoggerHandler handler, {
  String message = 'message',
  String? prefix,
  Object? error,
  StackTrace? stackTrace,
}) {
  handler.write(
    EnLoggerEntry(
      message: message,
      severity: Severity.error,
      timestamp: DateTime.utc(2025),
      eventId: 'id',
      tags: {},
      sequenceNumber: 0,
      prefix: prefix,
      error: error,
      stackTrace: stackTrace,
    ),
  );
}

void main() {
  group('JsonLogHandler', () {
    late List<String> lines;
    late JsonLogHandler handler;

    void capture(Object? object) => lines.add(object.toString());

    setUp(() {
      lines = [];
      handler = JsonLogHandler.custom(printCallback: capture);
    });

    test('should write a multiline log on a single line', () {
      _write(
        handler,
        message: 'first\nsecond\r\nthird',
        error: 'error\nmore',
        stackTrace: StackTrace.fromString('#0 a\n#1 b'),
      );

      expect(lines, hasLength(1));
      expect(lines.single, isNot(contains('\n')));
      expect(lines.single, isNot(contains('\r')));
      final json = _decode(lines.single);
      expect(json['message'], 'first\nsecond\r\nthird');
      expect(json['error'], 'error\nmore');
      expect(json['stackTrace'], '#0 a\n#1 b');
    });

    test('should write the raw prefix', () {
      handler.prefixFormat = const PrefixFormat.snakeSquare();

      _write(handler, prefix: 'My prefix');

      expect(_decode(lines.single)['prefix'], 'My prefix');
    });

    test('should write through print by default', () {
      runZoned(
        () => _write(JsonLogHandler()),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => lines.add(line),
        ),
      );

      expect(_decode(lines.single)['message'], 'message');
    });

    test('should be filtered by a subclass overriding can', () async {
      final logger = EnLogger()
        ..addHandler(_ErrorJsonLogHandler(capture))
        ..debug('debug')
        ..error('error');
      await logger.close();

      expect(_decode(lines.single)['message'], 'error');
    });

    test('should write the tags and data of a logger', () async {
      final logger = EnLogger()
        ..addHandler(handler)
        ..error(
          'message',
          prefix: 'prefix',
          tags: {'user': 'me', 'count': 2},
          data: const [
            EnLoggerData(
              name: 'name',
              content: 'content',
              description: 'description',
            ),
          ],
        );
      await logger.close();

      final json = _decode(lines.single);
      expect(json['severity'], 'error');
      expect(json['message'], 'message');
      expect(json['prefix'], 'prefix');
      expect(json['tags'], {'user': 'me', 'count': 2});
      expect(json['data'], [
        {'name': 'name', 'description': 'description', 'content': 'content'},
      ]);
      expect(json['timestamp'], endsWith('Z'));
      expect(json['eventId'], isNotEmpty);
      expect(json['sequenceNumber'], isA<int>());
    });

    test('should have no handlerId by default', () {
      expect(
        JsonLogHandler().handlerId,
        isNull,
      );
      expect(
        JsonLogHandler.custom(
          printCallback: (_) {},
        ).handlerId,
        isNull,
      );
    });

    test('should keep the handlerId', () {
      expect(JsonLogHandler(handlerId: 'id').handlerId, 'id');
      expect(
        JsonLogHandler.custom(
          printCallback: (_) {},
          handlerId: 'id',
        ).handlerId,
        'id',
      );
    });
  });
}
