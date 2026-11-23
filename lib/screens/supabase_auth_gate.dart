import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/backend_bootstrap.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import 'supabase_auth_screen.dart';
import '../services/griyo_managed_content.dart';
import 'griyo_managed_content_ui.dart';
import 'supabase_home_screen.dart';

class SupabaseAuthGate extends StatefulWidget {
  const SupabaseAuthGate({super.key, this.onProfileReady});

  final ValueChanged<String?>? onProfileReady;

  @override
  State<SupabaseAuthGate> createState() => _SupabaseAuthGateState();
}

class _SupabaseAuthGateState extends State<SupabaseAuthGate>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _events;
  String? _accountId;
  Future<Map<String, dynamic>>? _profile;
  bool _starting = true;
  bool _recovering = false;
  bool _linkError = false;
  ManagedRow? _settings;
  int? _androidBuild;
  bool _restricted = false;
  int _policyRequest = 0;

  bool get _needsUpdate =>
      (_androidBuild ?? 0) > 0 &&
      (_settings?['min_android_build'] as int? ?? 1) > _androidBuild!;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_syncPolicy());
  }

  Future<void> _syncPolicy() async {
    if (BackendBootstrap.status != BackendStatus.ready) return;
    final generation = ++_policyRequest;
    final account = NativeSupabaseAuth.user?.id;
    try {
      final settings = await GriyoManagedContent.settings();
      final restricted =
          account != null && !await GriyoManagedContent.accountAllowed();
      if (account != null && !restricted) {
        await GriyoManagedContent.loadCatalogue();
      }
      if (!mounted ||
          generation != _policyRequest ||
          account != NativeSupabaseAuth.user?.id) {
        return;
      }
      setState(() {
        _settings = settings;
        _restricted = restricted;
      });
      if (_restricted || settings['maintenance'] == true || _needsUpdate) {
        widget.onProfileReady?.call(null);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        });
      }
    } catch (_) {
      // Keep the last available settings when offline.
    }
  }

  Widget _restrictedScreen(String message, {Widget? action}) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ?action,
            const GriyoSupportLinks(),
            TextButton(
              onPressed: _syncPolicy,
              child: Text(context.tr('Refresh', 'আবার দেখুন')),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    await BackendBootstrap.initialize();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        _androidBuild = await const MethodChannel(
          'griyo/system',
        ).invokeMethod<int>('androidBuild');
      } catch (_) {
        // The policy is available once the Android build can be read.
      }
    }
    if (!mounted) return;

    if (BackendBootstrap.status == BackendStatus.ready) {
      _events = NativeSupabaseAuth.auth.onAuthStateChange.listen(
        _authChanged,
        onError: (Object error) {
          if (!mounted || NativeSupabaseAuth.user != null) return;
          setState(() => _linkError = error is AuthException);
        },
      );
      await _syncPolicy();
      if (!mounted) return;
      _syncProfile();
    }
    setState(() => _starting = false);
  }

  void _syncProfile() {
    final accountId = NativeSupabaseAuth.user?.id;
    if (accountId == _accountId) return;
    _accountId = accountId;
    _profile = accountId == null ? null : NativeSupabaseAuth.loadProfile();
  }

  void _authChanged(AuthState state) {
    if (!mounted) return;
    final reset = state.event == AuthChangeEvent.passwordRecovery;
    final signedOut = state.event == AuthChangeEvent.signedOut;
    setState(() {
      if (reset || signedOut) _recovering = reset;
      if (reset || NativeSupabaseAuth.user != null) _linkError = false;
      _syncProfile();
    });
    unawaited(_syncPolicy());
    if (reset || signedOut) {
      widget.onProfileReady?.call(null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_events?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_starting) return const _Loading();
    if (BackendBootstrap.status != BackendStatus.ready) {
      return Scaffold(
        body: Center(
          child: Text(
            context.tr(
              'The Griyo connection could not start.',
              'Griyo-র সংযোগ চালু করা যায়নি।',
            ),
          ),
        ),
      );
    }

    if (_needsUpdate) {
      return _restrictedScreen(
        context.tr(
          'Update Griyo to continue.',
          'চালিয়ে যেতে Griyo আপডেট করুন।',
        ),
        action: FilledButton(
          onPressed: () => openManagedLink(_settings?['update_url']),
          child: Text(context.tr('Update', 'আপডেট করুন')),
        ),
      );
    }
    if (_settings?['maintenance'] == true) {
      return _restrictedScreen(
        context.tr(
          'Griyo is undergoing maintenance.',
          'Griyo-তে রক্ষণাবেক্ষণের কাজ চলছে।',
        ),
      );
    }
    if (_accountId == null) return SupabaseAuthScreen(linkError: _linkError);
    if (_restricted) {
      return _restrictedScreen(
        context.tr(
          'This account is restricted.',
          'এই অ্যাকাউন্টের ব্যবহার সীমিত করা হয়েছে।',
        ),
        action: TextButton(
          onPressed: () => NativeSupabaseAuth.signOut(),
          child: Text(context.tr('Sign out', 'লগআউট')),
        ),
      );
    }
    if (_recovering) {
      return SupabasePasswordChangeScreen(
        onChanged: () => setState(() => _recovering = false),
      );
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: _profile,
      builder: (context, state) {
        if (state.hasError) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr(
                      'Could not load your profile.',
                      'প্রোফাইল লোড করা যায়নি।',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(
                      () => _profile = NativeSupabaseAuth.loadProfile(),
                    ),
                    child: Text(context.tr('Retry', 'আবার চেষ্টা করুন')),
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        await NativeSupabaseAuth.signOut();
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr(
                                  'Could not sign out.',
                                  'লগআউট করা যায়নি।',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Text(context.tr('Sign out', 'লগআউট')),
                  ),
                ],
              ),
            ),
          );
        }
        if (!state.hasData) return const _Loading();
        return SupabaseHomeScreen(
          key: ValueKey(_accountId),
          profile: state.data!,
          onProfileReady: widget.onProfileReady,
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
