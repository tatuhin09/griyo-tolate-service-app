import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final authGate = File('lib/screens/auth_gate.dart').readAsStringSync();
  final bridge = File(
    'lib/core/backend/supabase_profile_bridge.dart',
  ).readAsStringSync();
  final tokenProvider = File(
    'lib/core/backend/firebase_supabase_token_provider.dart',
  ).readAsStringSync();

  group('Supabase profile bridge contract', () {
    test('signed-in UI renders immediately and bootstraps in background', () {
      expect(authGate, contains('_AuthenticatedAppBootstrap'));
      expect(authGate, contains('unawaited('));
      expect(authGate, contains('return const MainNavigation();'));
      expect(authGate, contains('SupabaseProfileBridge.ensureForFirebaseUser'));
    });

    test('bridge waits for optional backend and never owns Firebase UI', () {
      expect(bridge, contains('await BackendBootstrap.initialize()'));
      expect(
        bridge,
        contains('BackendBootstrap.status != BackendStatus.ready'),
      );
      expect(bridge, contains('SupabaseProfileBridgeStatus.skipped'));
      expect(bridge, contains('SupabaseProfileBridgeStatus.failed'));
    });

    test('bootstrap RPC is followed by an RLS profile read', () {
      expect(bridge, contains("'bootstrap_my_profile'"));
      expect(bridge, contains("'requested_display_name'"));
      expect(bridge, contains("'requested_photo_url'"));
      expect(bridge, contains(".from('profiles')"));
      expect(bridge, contains(".select('id')"));
      expect(bridge, contains(".eq('id', profileId)"));
      expect(bridge, contains('.single()'));
    });

    test('same Firebase uid is deduplicated but failures may retry', () {
      expect(
        bridge,
        contains(
          'static final Map<String, Future<SupabaseProfileBridgeResult>> '
          '_attempts',
        ),
      );
      expect(bridge, contains('_attempts[uid]'));
      expect(bridge, contains('_attempts.remove(uid)'));
    });

    test('token provider fails closed without an undeployed callable', () {
      expect(tokenProvider, contains('getIdTokenResult(true)'));
      expect(tokenProvider, contains("claims?['role'] != 'authenticated'"));
      expect(tokenProvider, isNot(contains('FirebaseFunctions')));
      expect(tokenProvider, isNot(contains('httpsCallable')));
    });
  });
}
