import 'dart:convert';

import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

void _expectDefaults(EnLoggerConfig config) {
  expect(config.enabled, isTrue);
  expect(config.minSeverity, isNull);
  expect(config.handlers, isEmpty);
}

Matcher _throwsFormatExceptionAt(String path) {
  return throwsA(
    isA<FormatException>().having(
      (e) => e.message,
      'message',
      contains('"$path"'),
    ),
  );
}

void main() {
  group('EnLoggerConfig', () {
    test('should have default values', () {
      // ignore: prefer_const_constructors, run the constructor to cover it
      _expectDefaults(EnLoggerConfig());
    });

    test('should keep the provided values', () {
      const handler = EnLoggerHandlerConfig(
        enabled: false,
        minSeverity: Severity.debug,
      );
      const config = EnLoggerConfig(
        enabled: false,
        minSeverity: Severity.error,
        handlers: {'console': handler},
      );

      expect(config.enabled, isFalse);
      expect(config.minSeverity, Severity.error);
      expect(config.handlers, {'console': same(handler)});
      expect(handler.enabled, isFalse);
      expect(handler.minSeverity, Severity.debug);
    });
  });

  group('EnLoggerHandlerConfig', () {
    test('should use the global values by default', () {
      // ignore: prefer_const_constructors, run the constructor to cover it
      final config = EnLoggerHandlerConfig();

      expect(config.enabled, isNull);
      expect(config.minSeverity, isNull);
    });
  });

  group('EnLoggerConfig.copyWith', () {
    const console = EnLoggerHandlerConfig(minSeverity: Severity.debug);
    const config = EnLoggerConfig(
      enabled: false,
      minSeverity: Severity.error,
      handlers: {'console': console},
    );

    test('should keep the values that are not provided', () {
      final copy = config.copyWith();

      expect(copy, isNot(same(config)));
      expect(copy.enabled, isFalse);
      expect(copy.minSeverity, Severity.error);
      expect(copy.handlers, {'console': same(console)});
    });

    test('should replace the provided values', () {
      const sentry = EnLoggerHandlerConfig(enabled: false);
      final copy = config.copyWith(
        enabled: true,
        minSeverity: Severity.warning,
        handlers: {...config.handlers, 'sentry': sentry},
      );

      expect(copy.enabled, isTrue);
      expect(copy.minSeverity, Severity.warning);
      expect(copy.handlers, {'console': same(console), 'sentry': same(sentry)});

      // the original one doesn't change
      expect(config.enabled, isFalse);
      expect(config.minSeverity, Severity.error);
      expect(config.handlers.keys, ['console']);
    });

    test('should not share the handlers map', () {
      final original = {'console': console};
      final provided = {'sentry': console};

      final copies = [
        EnLoggerConfig(handlers: original).copyWith(),
        config.copyWith(handlers: provided),
      ];
      original.clear();
      provided.clear();

      expect(copies[0].handlers, {'console': same(console)});
      expect(copies[1].handlers, {'sentry': same(console)});
      for (final copy in copies) {
        expect(copy.handlers.clear, throwsUnsupportedError);
      }
    });
  });

  group('EnLoggerHandlerConfig.copyWith', () {
    const config = EnLoggerHandlerConfig(
      enabled: false,
      minSeverity: Severity.error,
    );

    test('should keep the values that are not provided', () {
      final copy = config.copyWith();

      expect(copy, isNot(same(config)));
      expect(copy.enabled, isFalse);
      expect(copy.minSeverity, Severity.error);
    });

    test('should replace the provided values', () {
      final copy = config.copyWith(enabled: true, minSeverity: Severity.debug);

      expect(copy.enabled, isTrue);
      expect(copy.minSeverity, Severity.debug);
    });
  });

  group('EnLoggerConfig.fromJson', () {
    test('should read a complete JSON', () {
      final json = jsonDecode('''
        {
          "enabled": false,
          "minSeverity": "warning",
          "handlers": {
            "console": { "minSeverity": "debug" },
            "sentry": { "enabled": false },
            "file": { "enabled": true, "minSeverity": "informational" }
          }
        }
      ''') as Map<String, Object?>;

      final config = EnLoggerConfig.fromJson(json);

      expect(config.enabled, isFalse);
      expect(config.minSeverity, Severity.warning);
      expect(config.handlers.keys, ['console', 'sentry', 'file']);
      expect(config.handlers['console']!.enabled, isNull);
      expect(config.handlers['console']!.minSeverity, Severity.debug);
      expect(config.handlers['sentry']!.enabled, isFalse);
      expect(config.handlers['sentry']!.minSeverity, isNull);
      expect(config.handlers['file']!.enabled, isTrue);
      expect(config.handlers['file']!.minSeverity, Severity.informational);
    });

    test('should read every severity by its name', () {
      for (final severity in Severity.values) {
        final config = EnLoggerConfig.fromJson({'minSeverity': severity.name});

        expect(config.minSeverity, severity);
      }
    });

    test('should use the defaults when the JSON is empty', () {
      _expectDefaults(EnLoggerConfig.fromJson({}));
    });

    test('should treat null values as missing keys', () {
      _expectDefaults(
        EnLoggerConfig.fromJson({
          'enabled': null,
          'minSeverity': null,
          'handlers': null,
        }),
      );

      final handlers = EnLoggerConfig.fromJson({
        'handlers': {
          'console': {'enabled': null, 'minSeverity': null},
          'sentry': null,
        },
      }).handlers;

      expect(handlers.keys, ['console']);
      expect(handlers['console']!.enabled, isNull);
      expect(handlers['console']!.minSeverity, isNull);
    });

    test('should ignore unknown keys at every level', () {
      final config = EnLoggerConfig.fromJson({
        'unknown': 1,
        'handlers': {
          'console': {'unknown': 1, 'enabled': true},
        },
      });

      expect(config.enabled, isTrue);
      expect(config.minSeverity, isNull);
      expect(config.handlers.keys, ['console']);
      expect(config.handlers['console']!.enabled, isTrue);
      expect(config.handlers['console']!.minSeverity, isNull);
    });

    test('should accept nested maps with dynamic keys', () {
      final config = EnLoggerConfig.fromJson({
        'handlers': <dynamic, dynamic>{
          'console': <dynamic, dynamic>{'minSeverity': 'debug'},
        },
      });

      expect(config.handlers['console']!.minSeverity, Severity.debug);
    });

    test('should create an unmodifiable handlers map', () {
      final configs = [
        EnLoggerConfig.fromJson({}),
        EnLoggerConfig.fromJson({
          'handlers': {'console': <String, Object?>{}},
        }),
      ];

      for (final config in configs) {
        expect(
          () => config.handlers['sentry'] = const EnLoggerHandlerConfig(),
          throwsUnsupportedError,
        );
      }
    });

    final invalid = <String, (Map<String, Object?>, String)>{
      'enabled is not a boolean': ({'enabled': 'true'}, 'enabled'),
      'minSeverity is not a string': ({'minSeverity': 40}, 'minSeverity'),
      'minSeverity is unknown': ({'minSeverity': 'verbose'}, 'minSeverity'),
      'minSeverity has a different case': (
        {'minSeverity': 'Warning'},
        'minSeverity',
      ),
      'handlers is not a map': ({'handlers': <Object?>[]}, 'handlers'),
      'a handler key is not a string': (
        {
          'handlers': {1: <String, Object?>{}},
        },
        'handlers.1',
      ),
      'a handler is not a map': (
        {
          'handlers': {'sentry': false},
        },
        'handlers.sentry',
      ),
      'enabled of a handler is not a boolean': (
        {
          'handlers': {
            'sentry': {'enabled': 0},
          },
        },
        'handlers.sentry.enabled',
      ),
      'minSeverity of a handler is not a string': (
        {
          'handlers': {
            'sentry': {'minSeverity': 40},
          },
        },
        'handlers.sentry.minSeverity',
      ),
      'minSeverity of a handler is unknown': (
        {
          'handlers': {
            'sentry': {'minSeverity': 'verbose'},
          },
        },
        'handlers.sentry.minSeverity',
      ),
    };

    for (final MapEntry(key: reason, value: (json, path)) in invalid.entries) {
      test('should throw a FormatException when $reason', () {
        expect(
          () => EnLoggerConfig.fromJson(json),
          _throwsFormatExceptionAt(path),
        );
      });
    }
  });
}
