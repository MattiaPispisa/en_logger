import 'dart:async';

import 'package:en_logger/en_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/expect.dart';
import 'package:test/scaffolding.dart';

import 'helpers.dart';

class _User {
  _User(this.id);

  final String id;

  @override
  String toString() => 'User(id: $id)';
}

void main() {
  group(
    'EnLogger',
    () {
      test('should extract zoneContextKeys and pass them as tags', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger(
          zoneContextKeys: {#userId, 'tenant_id'},
        )..addHandler(mockHandler);

        runZoned(
          () {
            logger.debug(
              'test message',
              tags: {
                'custom_tag': 'custom_value',
              },
            );
          },
          zoneValues: {
            #userId: 'user_123',
            'tenant_id': 42,
            #ignoredKey: 'ignoredKey',
          },
        );

        await Future<void>.delayed(Duration.zero);

        final verification = verify(
          () => mockHandler.write(
            'test message',
            prefix: any(named: 'prefix'),
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: captureAny(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        )..called(1);

        final capturedTags =
            verification.captured.first as Map<String, dynamic>;

        expect(capturedTags, isA<Map<String, dynamic>>());
        expect(capturedTags.length, equals(3));

        expect(capturedTags['userId'], equals('user_123'));
        expect(capturedTags['tenant_id'], equals(42));
        expect(capturedTags['custom_tag'], equals('custom_value'));
        expect(capturedTags.containsKey('ignoredKey'), isFalse);
      });

      test('should method tags override zone context tags', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger(
          zoneContextKeys: {#userId, 'tenant_id'},
        )..addHandler(mockHandler);

        runZoned(
          () {
            logger.debug(
              'test message',
              tags: {
                'userId': 'user_123_override',
              },
            );
          },
          zoneValues: {
            #userId: 'user_123',
          },
        );

        await Future<void>.delayed(Duration.zero);

        final verification = verify(
          () => mockHandler.write(
            'test message',
            prefix: any(named: 'prefix'),
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: captureAny(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        )..called(1);

        final capturedTags =
            verification.captured.first as Map<String, dynamic>;

        expect(capturedTags, isA<Map<String, dynamic>>());
        expect(capturedTags['userId'], equals('user_123_override'));
      });

      test('should sanitize tags', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger(
          zoneContextKeys: {#userId, #tenant_id},
        )..addHandler(mockHandler);

        runZoned(
          () {
            logger.debug('test message');
          },
          zoneValues: {
            #userId: _User('user_123'),
            #tenant_id: [_User('tenant_42'), 12, true],
          },
        );

        await Future<void>.delayed(Duration.zero);

        final verification = verify(
          () => mockHandler.write(
            'test message',
            prefix: any(named: 'prefix'),
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: captureAny(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        )..called(1);

        final capturedTags =
            verification.captured.first as Map<String, dynamic>;

        expect(capturedTags, isA<Map<String, dynamic>>());
        expect(capturedTags['userId'], equals('User(id: user_123)'));
        expect(
          capturedTags['tenant_id'],
          equals(
            ['User(id: tenant_42)', 12, true],
          ),
        );
      });

      test('should merge zone context keys in child instances', () async {
        registerFallbackValue(Severity.debug);

        final mockHandler = MockHandler();
        when(
          () => mockHandler.can(
            severity: any(named: 'severity'),
            prefix: any(named: 'prefix'),
          ),
        ).thenReturn(true);

        final logger = EnLogger(
          zoneContextKeys: {#userId},
        )..addHandler(mockHandler);

        final childLogger = logger.getConfiguredInstance(
          prefix: 'child',
          zoneContextKeys: {#tenant_id},
        );

        runZoned(
          () {
            childLogger.debug(
              'test message',
              tags: {
                'custom_tag': 'custom_value',
              },
            );
          },
          zoneValues: {
            #userId: 'user_123',
            #tenant_id: 42,
          },
        );

        await Future<void>.delayed(Duration.zero);
        final verification = verify(
          () => mockHandler.write(
            'test message',
            prefix: 'child',
            severity: any(named: 'severity'),
            stackTrace: any(named: 'stackTrace'),
            timestamp: any(named: 'timestamp'),
            eventId: any(named: 'eventId'),
            sequenceNumber: any(named: 'sequenceNumber'),
            tags: captureAny(named: 'tags'),
            data: any(named: 'data'),
            error: any(named: 'error'),
            callerInfo: any(named: 'callerInfo'),
            isolateName: any(named: 'isolateName'),
          ),
        )..called(1);

        final capturedTags =
            verification.captured.first as Map<String, dynamic>;
        expect(capturedTags, isA<Map<String, dynamic>>());
        expect(capturedTags.length, equals(3));
        expect(capturedTags['userId'], equals('user_123'));
        expect(capturedTags['tenant_id'], equals(42));
        expect(capturedTags['custom_tag'], equals('custom_value'));
      });
    },
  );
}
