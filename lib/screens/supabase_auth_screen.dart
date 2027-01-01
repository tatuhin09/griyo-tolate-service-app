import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../widgets/auth_form.dart';

enum _AuthMode { login, signup, reset }

class SupabaseAuthScreen extends StatefulWidget {
  const SupabaseAuthScreen({super.key, this.linkError = false});

  final bool linkError;

  @override
  State<SupabaseAuthScreen> createState() => _SupabaseAuthScreenState();
}

class _SupabaseAuthScreenState extends State<SupabaseAuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _AuthMode _mode = _AuthMode.login;
  bool _busy = false;
  bool _confirmation = false;
  String Function(BuildContext)? _error;
  String Function(BuildContext)? _status;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switch(_AuthMode mode) {
    setState(() {
      _mode = mode;
      _confirmation = false;
      _error = null;
      _status = null;
      _password.clear();
    });
  }

  Future<void> _submit() async {
    if (_busy || _form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    await _run(() async {
      switch (_mode) {
        case _AuthMode.login:
          final response = await NativeSupabaseAuth.login(
            _email.text,
            _password.text,
          );
          if (response.session == null) throw StateError('Missing session.');
        case _AuthMode.signup:
          final response = await NativeSupabaseAuth.register(
            _name.text,
            _email.text,
            _password.text,
          );
          if (mounted && response.session == null) {
            _password.clear();
            setState(() {
              _confirmation = true;
              _status = (context) => context.tr(
                kIsWeb
                    ? 'Open the verification link sent to your email in this browser.'
                    : 'Open the verification link sent to your email on this phone.',
                kIsWeb
                    ? 'ইমেইলে পাঠানো যাচাইয়ের লিংক এই ব্রাউজারে খুলুন।'
                    : 'ইমেইলে পাঠানো যাচাইয়ের লিংক এই ফোনে খুলুন.',
              );
            });
          }
        case _AuthMode.reset:
          await NativeSupabaseAuth.requestPasswordReset(_email.text);
          if (mounted) {
            setState(
              () => _status = (context) => context.tr(
                kIsWeb
                    ? 'If an account uses this email, a password reset link will arrive shortly. Open it in this browser.'
                    : 'If an account uses this email, a password reset link will arrive shortly. Open it on this phone.',
                kIsWeb
                    ? 'এই ইমেইলে অ্যাকাউন্ট থাকলে পাসওয়ার্ড বদলানোর লিংক পাবেন। লিংকটি এই ব্রাউজারে খুলুন।'
                    : 'এই ইমেইলে অ্যাকাউন্ট থাকলে পাসওয়ার্ড বদলানোর লিংক পাবেন। লিংকটি এই ফোনে খুলুন।',
              ),
            );
          }
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == 'email_not_confirmed') _confirmation = true;
        _error = (context) => switch (error.code) {
          'invalid_credentials' => context.tr(
            'The email or password is incorrect.',
            'ইমেইল বা পাসওয়ার্ড ভুল।',
          ),
          'email_not_confirmed' => context.tr(
            'Verify your email before signing in.',
            'লগইনের আগে ইমেইল যাচাই করুন।',
          ),
          'over_email_send_rate_limit' ||
          'over_request_rate_limit' => context.tr(
            'Wait a little before trying again.',
            'কিছুক্ষণ পর আবার চেষ্টা করুন।',
          ),
          'weak_password' => context.tr(
            'Choose a stronger password.',
            'আরও শক্তিশালী পাসওয়ার্ড দিন।',
          ),
          _ => context.tr(
            'Could not complete the request. Try again.',
            'অনুরোধটি সম্পন্ন হয়নি। আবার চেষ্টা করুন।',
          ),
        };
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = (context) => context.tr(
            'Could not connect. Try again.',
            'সংযোগ হয়নি। আবার চেষ্টা করুন।',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_mode) {
      _AuthMode.login => context.tr('Log in', 'লগইন করুন'),
      _AuthMode.signup => context.tr(
        'Create an account',
        'নতুন অ্যাকাউন্ট খুলুন',
      ),
      _AuthMode.reset => context.tr('Reset password', 'পাসওয়ার্ড বদলান'),
    };
    return AuthPage(
      title: title,
      description: context.tr(
        'Use your email address to access Griyo.',
        'Griyo ব্যবহার করতে আপনার ইমেইল দিন।',
      ),
      busy: _busy,
      error:
          _error ??
          (widget.linkError
              ? (context) => context.tr(
                  kIsWeb
                      ? 'This link could not be opened. Request a fresh one in this browser.'
                      : 'This link could not be opened. Request a fresh one on this phone.',
                  kIsWeb
                      ? 'লিংকটি খোলা যায়নি। এই ব্রাউজার থেকে নতুন লিংক চান।'
                      : 'লিংকটি খোলা যায়নি। এই ফোন থেকে নতুন লিংক চান।',
                )
              : null),
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode == _AuthMode.signup) ...[
                  TextFormField(
                    controller: _name,
                    enabled: !_busy,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: context.tr('Name', 'নাম'),
                      counterText: '',
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? context.tr('Enter your name.', 'আপনার নাম লিখুন।')
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(
                    labelText: context.tr('Email', 'ইমেইল'),
                  ),
                  validator: (value) =>
                      RegExp(
                        r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                      ).hasMatch((value ?? '').trim())
                      ? null
                      : context.tr(
                          'Enter a valid email address.',
                          'সঠিক ইমেইল লিখুন।',
                        ),
                ),
                if (_mode != _AuthMode.reset) ...[
                  const SizedBox(height: 12),
                  AuthPasswordField(
                    controller: _password,
                    enabled: !_busy,
                    isNew: _mode == _AuthMode.signup,
                    label: context.tr('Password', 'পাসওয়ার্ড'),
                    onSubmitted: (_) => _submit(),
                  ),
                ],
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  Text(_status!(context)),
                ],
                const SizedBox(height: 16),
                AuthSubmitButton(
                  label: _mode == _AuthMode.reset
                      ? context.tr('Send reset link', 'লিংক পাঠান')
                      : title,
                  busy: _busy,
                  onPressed: _busy ? null : _submit,
                ),
                if (_confirmation)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            final email = _email.text.trim();
                            if (!RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(email)) {
                              return;
                            }
                            _run(() async {
                              await NativeSupabaseAuth.resendConfirmation(
                                email,
                              );
                              if (mounted) {
                                setState(
                                  () => _status = (context) => context.tr(
                                    'Check your email for the verification link.',
                                    'যাচাইয়ের লিংকের জন্য ইমেইল দেখুন।',
                                  ),
                                );
                              }
                            });
                          },
                    child: Text(
                      context.tr(
                        'Resend verification link',
                        'যাচাইয়ের লিংক আবার পাঠান',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_mode == _AuthMode.login) ...[
          TextButton(
            onPressed: _busy ? null : () => _switch(_AuthMode.reset),
            child: Text(
              context.tr('Forgot password?', 'পাসওয়ার্ড ভুলে গেছেন?'),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : () => _switch(_AuthMode.signup),
            child: Text(
              context.tr('Create an account', 'নতুন অ্যাকাউন্ট খুলুন'),
            ),
          ),
        ] else
          TextButton(
            onPressed: _busy ? null : () => _switch(_AuthMode.login),
            child: Text(context.tr('Back to login', 'লগইনে ফিরুন')),
          ),
      ],
    );
  }
}

class SupabasePasswordChangeScreen extends StatefulWidget {
  const SupabasePasswordChangeScreen({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<SupabasePasswordChangeScreen> createState() =>
      _SupabasePasswordChangeScreenState();
}

class _SupabasePasswordChangeScreenState
    extends State<SupabasePasswordChangeScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await NativeSupabaseAuth.changePassword(_first.text);
      if (mounted) widget.onChanged();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthPage(
    title: context.tr('Set a new password', 'নতুন পাসওয়ার্ড দিন'),
    description: context.tr(
      'Choose at least 8 characters.',
      'অন্তত ৮ অক্ষরের পাসওয়ার্ড বেছে নিন।',
    ),
    busy: _busy,
    error: _failed
        ? (context) => context.tr(
            'Password could not be changed. Try again or request a new link.',
            'পাসওয়ার্ড বদলানো যায়নি। আবার চেষ্টা করুন বা নতুন লিংক চান।',
          )
        : null,
    children: [
      Form(
        key: _form,
        child: Column(
          children: [
            AuthPasswordField(
              controller: _first,
              enabled: !_busy,
              isNew: true,
              label: context.tr('New password', 'নতুন পাসওয়ার্ড'),
            ),
            const SizedBox(height: 12),
            AuthPasswordField(
              controller: _second,
              enabled: !_busy,
              isNew: true,
              label: context.tr('Confirm password', 'পাসওয়ার্ড আবার লিখুন'),
              validator: (value) => value != _first.text
                  ? context.tr(
                      'Passwords do not match.',
                      'দুইটি পাসওয়ার্ড মিলছে না।',
                    )
                  : null,
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      AuthSubmitButton(
        busy: _busy,
        onPressed: _busy ? null : _save,
        label: context.tr('Save password', 'পাসওয়ার্ড সেভ করুন'),
      ),
    ],
  );
}
