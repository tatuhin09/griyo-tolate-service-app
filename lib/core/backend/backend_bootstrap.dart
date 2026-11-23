import 'dart:developer' as developer;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_config.dart';
import 'firebase_supabase_token_provider.dart';
import 'native_supabase_auth.dart';

enum BackendStatus {
  disabled,
  initializing,
  ready,
  invalidConfiguration,
  failed,
}

/// Creates the Supabase client when the app is built with both backend keys.
/// Ready means the SDK initialized; it does not prove remote connectivity.
class BackendBootstrap {
  BackendBootstrap._();

  static BackendStatus _status = BackendStatus.disabled;
  static Future<void>? _initialization;

  static BackendStatus get status => _status;

  static SupabaseClient get client {
    if (_status != BackendStatus.ready) {
      throw StateError('The optional Supabase backend is not ready.');
    }
    return Supabase.instance.client;
  }

  static Future<void> initialize() => _initialization ??= _initialize();

  static Future<void> _initialize() async {
    final BackendConfig config;
    try {
      config = BackendConfig.fromEnvironment();
    } on FormatException {
      _status = BackendStatus.invalidConfiguration;
      developer.log(
        'Supabase configuration is invalid; Firebase remains active.',
        name: 'griyo.backend',
        level: 1000,
      );
      return;
    }
    if (!config.enabled) return;

    _status = BackendStatus.initializing;
    try {
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.publicKey,
        debug: false,
        accessToken: NativeSupabaseAuth.enabled
            ? null
            : FirebaseSupabaseTokenProvider.accessToken,
        authOptions: NativeSupabaseAuth.enabled
            ? const FlutterAuthClientOptions(
                authFlowType: AuthFlowType.pkce,
                detectSessionInUriPredicate: NativeSupabaseAuth.acceptsRedirect,
              )
            : const FlutterAuthClientOptions(
                detectSessionInUri: false,
                autoRefreshToken: false,
                localStorage: EmptyLocalStorage(),
              ),
      );
      _status = BackendStatus.ready;
      developer.log('Supabase SDK initialized.', name: 'griyo.backend');
    } catch (_) {
      _status = BackendStatus.failed;
      // SDK exceptions may include URLs/tokens. Log no raw exception payload.
      developer.log(
        'Optional Supabase initialization failed; Firebase remains active.',
        name: 'griyo.backend',
        level: 1000,
      );
    }
  }
}
