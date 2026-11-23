import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import 'griyo_ui.dart';
import 'language_picker.dart';
import '../theme/app_colors.dart';

class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.description,
    required this.children,
    this.error,
    this.busy = false,
  });

  final String title;
  final String description;
  final List<Widget> children;
  final String Function(BuildContext)? error;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: AppColors.primarySoft,
        body: SafeArea(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (Navigator.of(context).canPop())
                            IconButton(
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).backButtonTooltip,
                              icon: const BackButtonIcon(),
                              onPressed: busy
                                  ? null
                                  : () => Navigator.maybePop(context),
                            ),
                          Expanded(child: LanguagePicker(enabled: !busy)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.all(compact ? 16 : 22),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFF0E6FF), Color(0xFFFFFFFF)],
                          ),
                          border: Border.all(color: const Color(0xFFE5D8FC)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GriyoLogo(size: compact ? 46 : 62),
                                const SizedBox(width: 12),
                                Text(
                                  'Griyo',
                                  style: theme.textTheme.titleLarge,
                                ),
                              ],
                            ),
                            SizedBox(height: compact ? 12 : 22),
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: theme.textTheme.displaySmall,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              description,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Material(
                        color: AppColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (error != null) ...[
                                Semantics(
                                  liveRegion: true,
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.dangerSoft,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      error!(context),
                                      style: const TextStyle(
                                        color: Color(0xFF922328),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              ...children,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthPhoneField extends StatelessWidget {
  const AuthPhoneField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      autofillHints: const [AutofillHints.telephoneNumber],
      onFieldSubmitted: onSubmitted,
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return context.tr('Enter your mobile number.', 'মোবাইল নম্বর দিন।');
        }
        try {
          AuthService.normalizeBangladeshPhone(value);
          return null;
        } on FormatException {
          return context.tr(
            'Enter a valid Bangladeshi mobile number.',
            'সঠিক বাংলাদেশি মোবাইল নম্বর দিন।',
          );
        }
      },
      decoration: InputDecoration(
        labelText: context.tr('Mobile number', 'মোবাইল নম্বর'),
        hintText: '01XXXXXXXXX',
        prefixIcon: Icon(Icons.phone_outlined),
      ),
    );
  }
}

class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.isNew = false,
    this.validator,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final bool isNew;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _obscured,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [
        widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
      textInputAction: widget.onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onFieldSubmitted: widget.onSubmitted,
      validator:
          widget.validator ??
          (value) {
            if (value == null || value.isEmpty) {
              return context.tr('Enter your password.', 'পাসওয়ার্ড দিন।');
            }
            if (widget.isNew && value.trim().runes.length < 8) {
              return context.tr(
                'Use at least 8 characters.',
                'অন্তত ৮ অক্ষরের পাসওয়ার্ড দিন।',
              );
            }
            return null;
          },
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: _obscured
              ? context.tr('Show password', 'পাসওয়ার্ড দেখান')
              : context.tr('Hide password', 'পাসওয়ার্ড লুকান'),
          onPressed: widget.enabled
              ? () => setState(() => _obscured = !_obscured)
              : null,
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
      child: busy
          ? Semantics(
              label: context.tr('Please wait', 'অপেক্ষা করুন'),
              child: const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          : Text(label),
    );
  }
}

String authErrorMessage(BuildContext context, Object error, String fallback) {
  if (error is! FirebaseAuthException) return fallback;
  return switch (error.code) {
    'invalid-credential' || 'wrong-password' || 'user-not-found' => context.tr(
      'The mobile number or password is incorrect.',
      'মোবাইল নম্বর বা পাসওয়ার্ড মিলছে না।',
    ),
    'auth-in-progress' => context.tr(
      'Wait for the current attempt to finish and try again.',
      'আগের চেষ্টা শেষ হলে আবার চেষ্টা করুন।',
    ),
    'invalid-phone-number' => context.tr(
      'Enter a valid Bangladeshi mobile number.',
      'সঠিক বাংলাদেশি মোবাইল নম্বর দিন।',
    ),
    'invalid-verification-code' => context.tr(
      'The code is incorrect. Try again.',
      'কোডটি সঠিক নয়। আবার চেষ্টা করুন।',
    ),
    'session-expired' || 'invalid-verification-id' => context.tr(
      'The code has expired. Request another code.',
      'কোডের মেয়াদ শেষ। নতুন কোড পাঠান।',
    ),
    'too-many-requests' || 'quota-exceeded' => context.tr(
      'Too many attempts. Try again in a few minutes.',
      'এই মুহূর্তে চেষ্টা করা যাচ্ছে না। কিছুক্ষণ পরে আবার চেষ্টা করুন।',
    ),
    'network-request-failed' => context.tr(
      'Check your connection and try again.',
      'ইন্টারনেট সংযোগ দেখে আবার চেষ্টা করুন।',
    ),
    'user-disabled' => context.tr(
      'This account is disabled.',
      'এই অ্যাকাউন্টটি বর্তমানে বন্ধ আছে।',
    ),
    'weak-password' => context.tr(
      'Choose a stronger password.',
      'আরও শক্তিশালী পাসওয়ার্ড দিন।',
    ),
    'account-exists' ||
    'email-already-in-use' ||
    'credential-already-in-use' => context.tr(
      'This number already has an account. Log in or reset your password.',
      'এই নম্বরে অ্যাকাউন্ট আছে। লগইন করুন বা পাসওয়ার্ড রিসেট করুন।',
    ),
    'recovery-unavailable' => context.tr(
      'No phone-and-password account was found for this number.',
      'এই নম্বরে পাসওয়ার্ড দিয়ে লগইন করার অ্যাকাউন্ট পাওয়া যায়নি।',
    ),
    'requires-recent-login' => context.tr(
      'For your security, request another code and try again.',
      'নিরাপত্তার জন্য আবার কোড নিয়ে চেষ্টা করুন।',
    ),
    _ => fallback,
  };
}
