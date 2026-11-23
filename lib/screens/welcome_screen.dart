import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';

import '../widgets/auth_form.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: context.tr('Find your next home', 'আপনার নতুন ঠিকানা খুঁজুন'),
      description: context.tr(
        'Find rentals, post listings, and book home services.',
        'বাসা ভাড়া খুঁজুন, পোস্ট দিন আর প্রয়োজনীয় সেবা বুক করুন।',
      ),
      children: [
        AuthSubmitButton(
          label: context.tr('Log in', 'লগইন করুন'),
          onPressed: () => Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
          onPressed: () => Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const RegisterScreen()),
          ),
          child: Text(context.tr('Create an account', 'নতুন অ্যাকাউন্ট খুলুন')),
        ),
      ],
    );
  }
}
