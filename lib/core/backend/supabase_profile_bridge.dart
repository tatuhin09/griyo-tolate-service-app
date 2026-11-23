import 'dart:developer' as developer;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'backend_bootstrap.dart';

enum SupabaseProfileBridgeStatus { skipped, verified, failed }

class SupabaseProfileBridgeResult {
  const SupabaseProfileBridgeResult._({required this.status, this.profileId});

  const SupabaseProfileBridgeResult.skipped()
    : this._(status: SupabaseProfileBridgeStatus.skipped);

  const SupabaseProfileBridgeResult.failed()
    : this._(status: SupabaseProfileBridgeStatus.failed);

  const SupabaseProfileBridgeResult.verified(String profileId)
    : this._(
        status: SupabaseProfileBridgeStatus.verified,
        profileId: profileId,
      );

  final SupabaseProfileBridgeStatus status;
  final String? profileId;
}

/// Optional Firebase -> Supabase identity/profile bridge.
///
/// Firebase remains the active application backend. This bridge only proves
/// that the current Firebase JWT is accepted by Supabase, bootstraps the
/// matching domain profile, and verifies the profile through RLS.
class SupabaseProfileBridge {
  SupabaseProfileBridge._();

  static final Map<String, Future<SupabaseProfileBridgeResult>> _attempts =
      <String, Future<SupabaseProfileBridgeResult>>{};

  static Future<SupabaseProfileBridgeResult> ensureForFirebaseUser(User user) {
    final uid = user.uid;
    final existing = _attempts[uid];
    if (existing != null) return existing;

    final attempt = _run(user);
    _attempts[uid] = attempt;

    attempt.then((result) {
      if (result.status == SupabaseProfileBridgeStatus.failed &&
          identical(_attempts[uid], attempt)) {
        _attempts.remove(uid);
      }
    });

    return attempt;
  }

  static Future<SupabaseProfileBridgeResult> _run(User user) async {
    await BackendBootstrap.initialize();

    if (BackendBootstrap.status != BackendStatus.ready) {
      return const SupabaseProfileBridgeResult.skipped();
    }

    try {
      if (user.isAnonymous) return const SupabaseProfileBridgeResult.skipped();
      final idToken = await user.getIdTokenResult();
      if (idToken.claims?['role'] != 'authenticated') {
        await FirebaseFunctions.instanceFor(
          region: 'asia-south1',
        ).httpsCallable('ensureSupabaseAuthenticatedRole').call();
        await user.getIdTokenResult(true);
      }
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        return const SupabaseProfileBridgeResult.skipped();
      }

      final dynamic rpcValue = await BackendBootstrap.client.rpc(
        'bootstrap_my_profile',
        params: <String, dynamic>{
          'requested_display_name': _displayName(user),
          'requested_photo_url': _photoUrl(user),
        },
      );

      final profileId = rpcValue?.toString().trim() ?? '';
      if (profileId.isEmpty) {
        throw const FormatException('Profile bootstrap returned no id.');
      }

      final profile = await BackendBootstrap.client
          .from('profiles')
          .select('id')
          .eq('id', profileId)
          .single();

      if (profile['id']?.toString() != profileId) {
        throw const FormatException('Profile verification did not match.');
      }

      developer.log(
        'Supabase identity/profile bridge verified.',
        name: 'griyo.backend',
      );
      return SupabaseProfileBridgeResult.verified(profileId);
    } catch (_) {
      // Never log raw Supabase/Firebase exceptions here because they may
      // include URLs, headers, or token-adjacent diagnostics.
      developer.log(
        'Optional Supabase profile bridge failed; Firebase remains active.',
        name: 'griyo.backend',
        level: 1000,
      );
      return const SupabaseProfileBridgeResult.failed();
    }
  }

  static String _displayName(User user) {
    final value = user.displayName?.trim() ?? '';
    return value.isEmpty ? 'Griyo User' : value;
  }

  static String? _photoUrl(User user) {
    final value = user.photoURL?.trim() ?? '';
    return value.isEmpty ? null : value;
  }
}
