import 'package:en_logger/en_logger.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

void main() {
  group(
    'severity',
    () {
      test('level', () {
        expect(Severity.emergency.atLeastError, true);
        expect(Severity.alert.atLeastError, true);
        expect(Severity.critical.atLeastError, true);
        expect(Severity.error.atLeastError, true);
        expect(Severity.warning.atLeastError, false);
        expect(Severity.notice.atLeastError, false);
        expect(Severity.informational.atLeastError, false);
        expect(Severity.debug.atLeastError, false);
      });

      test('atLeast should accept the same severity and the more critical ones',
          () {
        expect(
          Severity.values.where((s) => s.atLeast(Severity.warning)),
          [
            Severity.emergency,
            Severity.alert,
            Severity.critical,
            Severity.error,
            Severity.warning,
          ],
        );
      });

      test('atMost should accept the same severity and the less critical ones',
          () {
        expect(
          Severity.values.where((s) => s.atMost(Severity.warning)),
          [
            Severity.warning,
            Severity.notice,
            Severity.informational,
            Severity.debug,
          ],
        );
      });

      test('each getter should be true only for its severity', () {
        final getters = <Severity, bool Function(Severity)>{
          Severity.emergency: (s) => s.isEmergency,
          Severity.alert: (s) => s.isAlert,
          Severity.critical: (s) => s.isCritical,
          Severity.error: (s) => s.isError,
          Severity.warning: (s) => s.isWarning,
          Severity.notice: (s) => s.isNotice,
          Severity.informational: (s) => s.isInformational,
          Severity.debug: (s) => s.isDebug,
        };

        expect(getters.keys, Severity.values);
        for (final MapEntry(key: severity, value: getter) in getters.entries) {
          expect(Severity.values.where(getter), [severity]);
        }
      });
    },
  );
}
