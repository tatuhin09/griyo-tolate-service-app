import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend/backend_bootstrap.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/property/supabase_property_repository.dart';

class SupabasePhonePush {
  static const _enabledKey = 'griyo.supabasePush.enabled';
  static const _installationKey = 'griyo.supabasePush.installation';
  static StreamSubscription<String>? _refresh;
  static Future<void> _operations = Future.value();
  static String? _profile;
  static String _language = 'bn';

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get available => isAndroid && Firebase.apps.isNotEmpty;

  static Future<T> _queue<T>(Future<T> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  static void bind(String profile, String language) {
    if (!available) return;
    _profile = profile;
    _language = language == 'en' ? 'en' : 'bn';
    _refresh ??= FirebaseMessaging.instance.onTokenRefresh.listen(
      (token) => unawaited(sync(token)),
      onError: (Object _) {},
    );
    unawaited(sync());
  }

  static Future<bool> preference() async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? false;

  static Future<bool> sync([String? token]) => _queue(() async {
    try {
      return await _register(token);
    } catch (_) {
      return false;
    }
  });

  static Future<bool> _register([
    String? refreshedToken,
    bool enabling = false,
  ]) async {
    final profile = _profile;
    if (!available ||
        profile == null ||
        profile != NativeSupabaseAuth.profileId) {
      return false;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!enabling && prefs.getBool(_enabledKey) != true) return false;

    final messaging = FirebaseMessaging.instance;
    final permission = await messaging.getNotificationSettings().timeout(
      const Duration(seconds: 6),
    );
    if (permission.authorizationStatus != AuthorizationStatus.authorized) {
      return false;
    }
    final token =
        refreshedToken ??
        await messaging.getToken().timeout(const Duration(seconds: 8));
    if (token == null ||
        profile != _profile ||
        profile != NativeSupabaseAuth.profileId) {
      return false;
    }

    var installation = prefs.getString(_installationKey);
    if (installation == null) {
      installation = SupabasePropertyRepository.draftId();
      await prefs.setString(_installationKey, installation);
    }

    await BackendBootstrap.client
        .rpc(
          'register_android_push',
          params: {
            'device': installation,
            'fcm_token': token,
            'locale': _language,
          },
        )
        .timeout(const Duration(seconds: 8));
    return true;
  }

  static Future<bool> setEnabled(bool enabled) => _queue(() async {
    if (!available) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!enabled) {
      await prefs.setBool(_enabledKey, false);
      return _unlink(prefs);
    }

    final permission = await FirebaseMessaging.instance.requestPermission();
    if (permission.authorizationStatus != AuthorizationStatus.authorized) {
      return false;
    }
    if (!await _register(null, true)) return false;
    await prefs.setBool(_enabledKey, true);
    return true;
  });

  static Future<void> unbind() => _queue(() async {
    _profile = null;
    if (available) await _unlink(await SharedPreferences.getInstance());
  });

  static Future<bool> _unlink(SharedPreferences prefs) async {
    final installation = prefs.getString(_installationKey);
    if (installation == null) return true;
    var revoked = false;
    try {
      await BackendBootstrap.client
          .rpc('unregister_android_push', params: {'device': installation})
          .timeout(const Duration(seconds: 4));
      revoked = true;
    } catch (_) {
      // Invalidating the Firebase token can also stop delivery.
    }
    try {
      await FirebaseMessaging.instance.deleteToken().timeout(
        const Duration(seconds: 4),
      );
      return true;
    } catch (_) {
      return revoked;
    }
  }
}
