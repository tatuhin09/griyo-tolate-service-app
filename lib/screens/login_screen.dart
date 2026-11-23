import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../widgets/auth_form.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _loggingIn = false;
  bool _googleBusy = false;
  String Function(BuildContext)? _error;

  bool get _busy => _loggingIn || _googleBusy;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn({bool google = false}) async {
    if (_busy || (!google && !_form.currentState!.validate())) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _loggingIn = !google;
      _googleBusy = google;
      _error = null;
    });

    try {
      if (google) {
        if (await AuthService.signInWithGoogle() == null) return;
      } else {
        await AuthService.signInWithPhonePassword(
          phoneNumber: _phone.text,
          password: _password.text,
        );
        TextInput.finishAutofillContext();
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = (context) => authErrorMessage(
            context,
            error,
            google
                ? context.tr(
                    'Google sign-in failed. Try again.',
                    'Google দিয়ে লগইন করা যায়নি। আবার চেষ্টা করুন।',
                  )
                : context.tr(
                    'Could not log in. Try again.',
                    'লগইন করা যায়নি। আবার চেষ্টা করুন।',
                  ),
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loggingIn = false;
          _googleBusy = false;
        });
      }
    }
  }

  Future<void> _register() async {
    final registered = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
    if (registered == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _recover() async {
    final phone = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(initialPhone: _phone.text),
      ),
    );
    if (!mounted || phone == null) return;
    _phone.text = phone;
    _password.clear();
    setState(() => _error = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            'Password changed. Log in with your new password.',
            'পাসওয়ার্ড বদলেছে। নতুন পাসওয়ার্ড দিয়ে লগইন করুন।',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: context.tr('Log in to Griyo', 'Griyo-তে লগইন'),
      description: context.tr(
        'Enter your mobile number and password.',
        'আপনার মোবাইল নম্বর ও পাসওয়ার্ড দিয়ে ঢুকুন।',
      ),
      error: _error,
      busy: _busy,
      children: [
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthPhoneField(controller: _phone, enabled: !_busy),
                const SizedBox(height: 14),
                AuthPasswordField(
                  controller: _password,
                  label: context.tr('Password', 'পাসওয়ার্ড'),
                  enabled: !_busy,
                  onSubmitted: (_) => _signIn(),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: _busy ? null : _recover,
            child: Text(
              context.tr('Forgot your password?', 'পাসওয়ার্ড ভুলে গেছেন?'),
            ),
          ),
        ),
        AuthSubmitButton(
          label: context.tr('Log in', 'লগইন করুন'),
          onPressed: _busy ? null : _signIn,
          busy: _loggingIn,
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  context.tr('or', 'অথবা'),
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
              Expanded(child: Divider()),
            ],
          ),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
          onPressed: _busy ? null : () => _signIn(google: true),
          child: _googleBusy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Text(
                  context.tr('Continue with Google', 'Google দিয়ে চালিয়ে যান'),
                ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy ? null : _register,
          child: Text(context.tr('Create an account', 'নতুন অ্যাকাউন্ট খুলুন')),
        ),
      ],
    );
  }
}
