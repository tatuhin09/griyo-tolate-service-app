import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = File('firestore.rules').readAsStringSync();

  group('Firestore rules contract', () {
    test('conversation rules match the Step 3A message model', () {
      expect(rules, contains("'conversationKey'"));
      expect(rules, contains("'hiddenFor'"));
      expect(rules, contains("'hiddenAt'"));
      expect(rules, contains("'blockedAt'"));
      expect(rules, isNot(contains("'blockedUserId'")));
      expect(
        rules,
        contains('request.resource.data.lastMessage.size() <= 2000'),
      );
      expect(
        rules,
        contains("parent.blockedBy.get(parent.participants[0], false) != true"),
      );
      expect(
        rules,
        contains("parent.blockedBy.get(parent.participants[1], false) != true"),
      );
    });

    test('conversation documents cannot be client-deleted', () {
      final start = rules.indexOf('match /conversations/{conversationId}');
      final end = rules.indexOf('// ABUSE REPORTS', start);
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final block = rules.substring(start, end);
      expect(block, contains('allow delete: if false;'));
    });

    test(
      'report submissions use the callable and legacy message writes are scoped',
      () {
        final start = rules.indexOf('match /reports/{reportId}');
        final end = rules.indexOf('match /moderated_posts/', start);
        final reportRules = rules.substring(start, end);
        final moderation = File(
          'functions/src/moderation.ts',
        ).readAsStringSync();
        expect(reportRules, contains('resource.data.reporterUserId == uid()'));
        expect(reportRules, contains('allow write: if false;'));
        expect(moderation, contains('service_provider: {'));
        expect(moderation, contains('user_profile: {'));
        expect(moderation, contains('participants.includes(uid)'));
        expect(moderation, contains('message.senderId !== peer'));
        expect(rules, contains('data.reason.size() <= 300'));
        expect(
          rules,
          contains("'conversationId', 'reportedUserId', 'reporterId'"),
        );
      },
    );

    test('financial ledgers remain client write protected', () {
      final start = rules.indexOf('match /provider_fee_accounts/{providerId}');
      expect(start, greaterThanOrEqualTo(0));
      final tail = rules.substring(start);
      expect(tail, contains('allow create, update, delete: if false;'));
    });
  });
}
