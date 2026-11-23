import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File(
      'lib/services/service_request_service.dart',
    ).readAsStringSync();
  });

  test('request and initial timeline are committed atomically before chat', () {
    final createStart = source.indexOf(
      'static Future<ServiceRequestCreationResult> createRequest',
    );
    final ensureStart = source.indexOf(
      'static Future<String> ensureConversation',
    );

    expect(createStart, greaterThanOrEqualTo(0));
    expect(ensureStart, greaterThan(createStart));

    final createBody = source.substring(createStart, ensureStart);
    final batchIndex = createBody.indexOf('final batch = _firestore.batch();');
    final requestWriteIndex = createBody.indexOf(
      'batch.set(requestRef, data);',
    );
    final timelineWriteIndex = createBody.indexOf('batch.set(timelineRef,');
    final commitIndex = createBody.indexOf('await batch.commit();');
    final chatIndex = createBody.indexOf('MessageService.createConversation(');

    expect(batchIndex, greaterThanOrEqualTo(0));
    expect(requestWriteIndex, greaterThan(batchIndex));
    expect(timelineWriteIndex, greaterThan(requestWriteIndex));
    expect(commitIndex, greaterThan(timelineWriteIndex));
    expect(chatIndex, greaterThan(commitIndex));
    expect(createBody, isNot(contains('_addTimelineEvent(')));
  });

  test(
    'request starts without a chat id and links chat only after creation',
    () {
      final createStart = source.indexOf(
        'static Future<ServiceRequestCreationResult> createRequest',
      );
      final ensureStart = source.indexOf(
        'static Future<String> ensureConversation',
      );
      final createBody = source.substring(createStart, ensureStart);

      expect(createBody, contains("'conversationId': null"));
      expect(
        createBody,
        contains("'conversationId': conversationId"),
        reason:
            'The stored request must be linked after chat creation succeeds.',
      );
    },
  );

  test('ensureConversation reloads the request before creating a chat', () {
    final ensureStart = source.indexOf(
      'static Future<String> ensureConversation',
    );
    final nextMethod = source.indexOf(
      'static Future<void> acceptRequest',
      ensureStart,
    );
    final ensureBody = source.substring(ensureStart, nextMethod);

    final latestRead = ensureBody.indexOf('await requestRef.get()');
    final createChat = ensureBody.indexOf('MessageService.createConversation(');

    expect(latestRead, greaterThanOrEqualTo(0));
    expect(createChat, greaterThan(latestRead));
    expect(ensureBody, contains('latest.isRequester(uid)'));
    expect(ensureBody, contains('latest.isProvider(uid)'));
  });
}
