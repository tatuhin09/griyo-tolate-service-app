import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/services/user_profile_service.dart').readAsStringSync();
  });

  test('content status update verifies ownership inside a transaction', () {
    final start = source.indexOf('static Future<void> updateContentStatus');
    final end = source.indexOf('static Future<String> relistContent', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));

    final body = source.substring(start, end);
    expect(body, contains("'posts': 'ownerId'"));
    expect(body, contains("'looking_for_posts': 'userId'"));
    expect(body, contains("'service_posts': 'providerId'"));
    expect(body, contains('_firestore.runTransaction'));
    expect(body, contains('transaction.get(ref)'));
    expect(body, contains('data[ownerField]'));
    expect(body, contains('transaction.update(ref'));
  });

  test('follow toggle is atomic and validates target profile existence', () {
    final start = source.indexOf('static Future<bool> toggleFollow');
    final end = source.indexOf('static Future<void> recordProfileView', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));

    final body = source.substring(start, end);
    expect(body, contains('_firestore.runTransaction<bool>'));
    expect(body, contains('transaction.get(targetRef)'));
    expect(body, contains('transaction.get(followRef)'));
    expect(body, contains('transaction.delete(followRef)'));
    expect(body, contains('transaction.set(followRef'));
  });
}
