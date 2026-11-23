import 'package:firebase_auth/firebase_auth.dart';

/// Supplies the current Firebase Auth ID token to Supabase third-party auth.
///
/// Griyo's current development users receive `role: authenticated` through the
/// trusted local Admin backfill. This provider never mutates Firebase claims.
/// If the required claim is absent after a forced token refresh, it fails
/// closed and Supabase requests remain unavailable while Firebase stays active.
class FirebaseSupabaseTokenProvider {
  FirebaseSupabaseTokenProvider._();

  static Future<String?> accessToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    var result = await user.getIdTokenResult(false);
    if (result.claims?['role'] != 'authenticated') {
      result = await user.getIdTokenResult(true);
    }

    if (result.claims?['role'] != 'authenticated') {
      return null;
    }

    final token = result.token?.trim();
    if (token == null || token.isEmpty) return null;
    return token;
  }
}
