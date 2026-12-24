@TestOn('vm')
library;

import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

class _NoopHandler extends EnLoggerHandler {
  @override
  bool can({required Severity severity, String? prefix}) => true;

  @override
  void write(EnLoggerEntry entry) {}
}

/// Separate function: the test must not hold the instance.
Future<WeakReference<EnLogger>> _useAndCloseInstance(EnLogger parent) async {
  final instance = parent.getConfiguredInstance(prefix: 'request')
    ..info('message');
  await instance.close();
  return WeakReference(instance);
}

void main() {
  test('a closed instance should not be retained by its open parent', () async {
    final parent = EnLogger(handlers: [_NoopHandler()]);
    final reference = await _useAndCloseInstance(parent);

    // allocates memory until the garbage collector runs
    for (var i = 0; i < 200 && reference.target != null; i++) {
      List.generate(64, (_) => List.filled(16 * 1024, i));
      await Future<void>.delayed(Duration.zero);
    }

    expect(reference.target, isNull);
    expect(parent.closed, isFalse);
    await parent.close();
  });
}
