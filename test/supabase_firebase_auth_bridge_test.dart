import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final config = File('supabase/config.toml').readAsStringSync();
  final tokenProvider = File(
    'lib/core/backend/firebase_supabase_token_provider.dart',
  ).readAsStringSync();

  group('Firebase to Supabase auth bridge', () {
    test('local Supabase config records the Firebase project integration', () {
      expect(config, contains('[auth.third_party.firebase]'));
      expect(config, contains('enabled = true'));
      expect(config, contains('project_id = "tolet-app-724a3"'));
    });

    test(
      'Flutter accepts only Firebase tokens carrying authenticated role',
      () {
        expect(tokenProvider, contains('FirebaseAuth.instance.currentUser'));
        expect(tokenProvider, contains("claims?['role'] != 'authenticated'"));
        expect(tokenProvider, contains('getIdTokenResult(true)'));
        expect(tokenProvider, isNot(contains('FirebaseFunctions')));
        expect(tokenProvider, isNot(contains('httpsCallable')));
      },
    );
  });
}
