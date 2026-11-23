import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File(
      'lib/services/provider_account_service.dart',
    ).readAsStringSync();
  });

  test(
    'first provider-mode enable updates the account without publishing a draft',
    () {
      final start = source.indexOf('static Future<void> enableProviderMode()');
      final end = source.indexOf(
        'static Future<void> pauseProviderMode()',
        start,
      );

      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));

      final body = source.substring(start, end);

      expect(body, contains('transaction.update(ref,'));
      expect(body, contains("'providerModeEnabled': true"));
      expect(body, contains("'activeMode': 'service_provider'"));
      expect(body, contains('if (providerProfile.exists &&'));
      expect(body, isNot(contains('transaction.set(providerRef,')));
    },
  );

  test('resuming preserves drafts and republishes completed profiles', () {
    final start = source.indexOf('static Future<void> enableProviderMode()');
    final end = source.indexOf(
      'static Future<void> pauseProviderMode()',
      start,
    );
    final body = source.substring(start, end);

    expect(
      body,
      contains("providerProfile.data()?['profileStatus'] != 'draft'"),
    );
    expect(body, contains('transaction.update(providerRef,'));
    expect(body, contains("'enabled': true"));
    expect(body, isNot(contains("'profileStatus': 'published'")));
  });
}
