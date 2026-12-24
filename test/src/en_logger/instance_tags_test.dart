import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:test/test.dart';

class _RecordingHandler extends EnLoggerHandler {
  final List<EnLoggerEntry> entries = [];

  /// The tags of each log, by message.
  Map<String, Map<String, Object?>> get tags => {
        for (final e in entries) e.message: e.tags,
      };

  @override
  bool can({required Severity severity, String? prefix}) => true;

  @override
  void write(EnLoggerEntry entry) => entries.add(entry);
}

class _User {
  const _User(this.id);

  final String id;

  @override
  String toString() => 'User(id: $id)';
}

void main() {
  group('EnLogger instance tags', () {
    late _RecordingHandler handler;

    setUp(() => handler = _RecordingHandler());

    test('should be in every log, lazy ones too', () async {
      final logger = EnLogger(handlers: [handler], tags: {'app': 'shop'})
        ..info('eager')
        ..error('with call tags', tags: {'code': 42})
        ..lazyInfo(() async => 'lazy');
      await logger.close();

      expect(handler.tags, {
        'eager': {'app': 'shop'},
        'with call tags': {'app': 'shop', 'code': 42},
        'lazy': {'app': 'shop'},
      });
    });

    test('should be inherited by the instances, which win on equal keys',
        () async {
      final logger = EnLogger(
        handlers: [handler],
        tags: {'app': 'shop', 'level': 'parent'},
      );
      final child = logger.getConfiguredInstance(
        tags: {'requestId': 'r-1', 'level': 'child'},
      );
      final grandchild = child.getConfiguredInstance(
        tags: {'step': 1, 'level': 'grandchild'},
      );
      final withoutTags = grandchild.getConfiguredInstance(prefix: 'p');

      child.info('child');
      grandchild.info('grandchild');
      withoutTags.info('without tags');
      await logger.close();

      const grandchildTags = {
        'app': 'shop',
        'requestId': 'r-1',
        'step': 1,
        'level': 'grandchild',
      };
      expect(handler.tags, {
        'child': {'app': 'shop', 'requestId': 'r-1', 'level': 'child'},
        'grandchild': grandchildTags,
        'without tags': grandchildTags,
      });
    });

    test('should not be in the logs of the parent nor of the siblings',
        () async {
      final logger = EnLogger(handlers: [handler], tags: {'app': 'shop'});
      final first = logger.getConfiguredInstance(tags: {'first': 1});
      final second = logger.getConfiguredInstance(tags: {'second': 2});

      first.info('first');
      second.info('second');
      logger.info('parent');
      await logger.close();

      expect(handler.tags, {
        'first': {'app': 'shop', 'first': 1},
        'second': {'app': 'shop', 'second': 2},
        'parent': {'app': 'shop'},
      });
    });

    test('should override the Zone, and the call should override them',
        () async {
      final logger = EnLogger(
        handlers: [handler],
        zoneContextKeys: {#a, #b, #c, #d},
        tags: {'b': 'parent', 'c': 'parent', 'd': 'parent'},
      );
      final child = logger.getConfiguredInstance(
        tags: {'c': 'child', 'd': 'child'},
      );

      runZoned(
        () {
          child.info('child', tags: {'d': 'call'});
          logger.info('parent', tags: {'d': 'call'});
        },
        zoneValues: {#a: 'zone', #b: 'zone', #c: 'zone', #d: 'zone'},
      );
      await logger.close();

      expect(handler.tags, {
        'child': {'a': 'zone', 'b': 'parent', 'c': 'child', 'd': 'call'},
        'parent': {'a': 'zone', 'b': 'parent', 'c': 'parent', 'd': 'call'},
      });
    });

    test('should not change if the original map changes', () async {
      final parentTags = <String, dynamic>{'app': 'shop'};
      final childTags = <String, dynamic>{'requestId': 'r-1'};
      final logger = EnLogger(handlers: [handler], tags: parentTags);
      final child = logger.getConfiguredInstance(tags: childTags);

      parentTags
        ..['app'] = 'changed'
        ..['added'] = true;
      childTags.clear();

      logger.info('parent');
      child.info('child');
      await logger.close();

      expect(handler.tags, {
        'parent': {'app': 'shop'},
        'child': {'app': 'shop', 'requestId': 'r-1'},
      });
    });

    test('should be sanitized like the other tags', () async {
      final logger = EnLogger(
        handlers: [handler],
        tags: {
          'user': const _User('1'),
          'users': [const _User('2'), 3, true],
        },
      )..info('a');
      await logger.close();

      expect(handler.tags, {
        'a': {
          'user': 'User(id: 1)',
          'users': ['User(id: 2)', 3, true],
        },
      });
    });
  });
}
