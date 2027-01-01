import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_bootstrap.dart';

class NativeSupabaseAuth {
  static const enabled =
      String.fromEnvironment('GRIYO_AUTH_BACKEND', defaultValue: 'firebase') ==
      'supabase';

  /// Use the mobile deep link on native platforms and same-origin HTTPS routes
  /// on web. The web host is resolved at runtime so preview/custom domains work.
  static String get confirmationUrl => kIsWeb
      ? Uri.base.resolve('/?griyo_auth=confirm').toString()
      : 'bd.griyo.app://auth/confirm';

  static String get recoveryUrl => kIsWeb
      ? Uri.base.resolve('/?griyo_auth=recovery').toString()
      : 'bd.griyo.app://auth/recovery';

  static bool acceptsRedirect(Uri uri) {
    final marker = uri.queryParameters['griyo_auth'];
    if (marker != 'confirm' && marker != 'recovery') return false;

    if (kIsWeb) {
      final current = Uri.base;
      return uri.scheme == current.scheme &&
          uri.host == current.host &&
          uri.port == current.port &&
          (uri.queryParameters.containsKey('code') ||
              uri.queryParameters.containsKey('error') ||
              uri.fragment.startsWith('error='));
    }

    return uri.scheme == 'bd.griyo.app' &&
        uri.host == 'auth' &&
        (uri.queryParameters.containsKey('code') ||
            uri.queryParameters.containsKey('error') ||
            uri.fragment.startsWith('error='));
  }

  static GoTrueClient get auth => BackendBootstrap.client.auth;
  static User? get user {
    if (!enabled || BackendBootstrap.status != BackendStatus.ready) return null;
    final signedIn = auth.currentUser;
    return signedIn?.isAnonymous == true ? null : signedIn;
  }

  static String? _profileOwner;
  static Map<String, dynamic>? _profile;
  static Future<Map<String, dynamic>>? _loadingProfile;

  static Map<String, dynamic>? get _currentProfile =>
      user?.id == _profileOwner ? _profile : null;

  static String? get profileId => _currentProfile?['id'] as String?;

  static String get displayName =>
      _currentProfile?['display_name'] as String? ?? 'Griyo User';

  static String? get photoUrl => _currentProfile?['photo_url'] as String?;

  static Future<AuthResponse> register(
    String name,
    String email,
    String password,
  ) => auth.signUp(
    email: email.trim(),
    password: password,
    data: {'display_name': name.trim()},
    emailRedirectTo: confirmationUrl,
  );

  static Future<AuthResponse> login(String email, String password) =>
      auth.signInWithPassword(email: email.trim(), password: password);

  static Future<void> requestPasswordReset(String email) =>
      auth.resetPasswordForEmail(email.trim(), redirectTo: recoveryUrl);

  static Future<void> resendConfirmation(String email) async {
    await auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: confirmationUrl,
    );
  }

  static Future<void> changePassword(String password) async {
    await auth.updateUser(UserAttributes(password: password));
  }

  static Future<void> signOut() async =>
      auth.signOut(scope: SignOutScope.local);

  static Future<Map<String, dynamic>> loadProfile() async {
    final account = user;
    if (account == null) throw StateError('Sign in to continue.');
    if (_profileOwner != account.id) {
      _profileOwner = account.id;
      _profile = null;
      _loadingProfile = null;
    }
    if (_profile case final profile?) return profile;
    final load = _loadingProfile ??= _load(account);
    try {
      return await load;
    } finally {
      if (identical(_loadingProfile, load)) _loadingProfile = null;
    }
  }

  static Future<Map<String, dynamic>> _load(User account) async {
    final name = account.userMetadata?['display_name'];
    final id = await BackendBootstrap.client.rpc<String>(
      'bootstrap_my_profile',
      params: {
        'requested_display_name': name is String ? name : 'Griyo User',
        'requested_photo_url': null,
      },
    );
    final data = await BackendBootstrap.client
        .from('profiles')
        .select('id,display_name,photo_url,bio,city')
        .eq('id', id)
        .single();
    if (user?.id != account.id) throw StateError('Account changed.');
    return _profile = data;
  }

  static Future<Map<String, dynamic>> updateProfile({
    required String name,
    required String bio,
    required String city,
  }) async {
    final accountId = user?.id;
    final id = (await loadProfile())['id'] as String;
    final updated = await BackendBootstrap.client
        .from('profiles')
        .update({
          'display_name': name.trim(),
          'bio': bio.trim(),
          'city': city.trim().isEmpty ? null : city.trim(),
        })
        .eq('id', id)
        .select('id,display_name,photo_url,bio,city')
        .single();
    if (user?.id != accountId) throw StateError('Account changed.');
    return _profile = updated;
  }
}
