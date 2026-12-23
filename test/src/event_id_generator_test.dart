import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

final _isUuidV4 = matches(
  RegExp(
    '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
    r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  ),
);

void main() {
  group('EnLoggerUuidV4Generator', () {
    // ignore: prefer_const_constructors, run the constructor to cover it
    final generator = EnLoggerUuidV4Generator();

    test('should generate ids in the UUID v4 format', () {
      for (var i = 0; i < 100; i++) {
        expect(generator.generate(), _isUuidV4);
      }
    });

    test('should generate a different id on each call', () {
      final ids = {for (var i = 0; i < 100; i++) generator.generate()};

      expect(ids, hasLength(100));
    });
  });
}
