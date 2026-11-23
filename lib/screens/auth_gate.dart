import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/backend/supabase_profile_bridge.dart';
import '../services/auth_service.dart';
import '../services/rental_alerts_service.dart';
import '../theme/app_colors.dart';
import '../core/localization/app_language.dart';
import '../widgets/griyo_ui.dart';
import 'main_navigation.dart';
import 'welcome_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthLoadingScreen();
        }

        return ValueListenableBuilder<bool>(
          valueListenable: AuthService.preparingSession,
          builder: (context, preparing, _) {
            if (preparing) return const _AuthLoadingScreen();
            final user = AuthService.currentUser;
            if (user != null) {
              return _AuthenticatedAppBootstrap(user: user);
            }
            return const WelcomeScreen();
          },
        );
      },
    );
  }
}

class _AuthenticatedAppBootstrap extends StatefulWidget {
  const _AuthenticatedAppBootstrap({required this.user});

  final User user;

  @override
  State<_AuthenticatedAppBootstrap> createState() =>
      _AuthenticatedAppBootstrapState();
}

class _AuthenticatedAppBootstrapState
    extends State<_AuthenticatedAppBootstrap> {
  @override
  void initState() {
    super.initState();
    _startBridge();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindRentalAlerts();
  }

  void _bindRentalAlerts() {
    RentalAlertsService.bind(
      widget.user.uid,
      Localizations.localeOf(context).languageCode,
    );
  }

  @override
  void didUpdateWidget(covariant _AuthenticatedAppBootstrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _startBridge();
      _bindRentalAlerts();
    }
  }

  void _startBridge() {
    unawaited(SupabaseProfileBridge.ensureForFirebaseUser(widget.user));
  }

  @override
  Widget build(BuildContext context) {
    return const MainNavigation();
  }
}

class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GriyoLogo(size: 72),
              SizedBox(height: 18),
              Text(
                'Griyo',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textDark,
                  letterSpacing: -0.7,
                ),
              ),
              SizedBox(height: 6),
              Text(
                context.tr('Opening Griyo…', 'Griyo চালু হচ্ছে…'),
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 22),
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
