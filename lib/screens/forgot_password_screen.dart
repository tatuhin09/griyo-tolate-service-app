import 'dart:async';

import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../widgets/auth_form.dart';
import 'otp_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialPhone = ''});

  final String initialPhone;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(
    text: AuthService.currentUser?.phoneNumber ?? widget.initialPhone,
  );
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  PasswordRecovery? _recovery;
  String? _verifiedPhone;
  String Function(BuildContext)? _error;
  bool _busy = false;

  @override
  void dispose() {
    unawaited(_closeRecovery());
    _phone.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _closeRecovery() async {
    final recovery = _recovery;
    _recovery = null;
    try {
      await recovery?.close();
    } catch (_) {
      // The secondary app is still deleted if signing out fails.
    }
  }

  Future<void> _verifyPhone() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final phone = AuthService.normalizeBangladeshPhone(_phone.text);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final recovery = await PasswordRecovery.open();
      if (!mounted) {
        await recovery.close();
        return;
      }
      _recovery = recovery;
      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => OtpScreen(
            phoneNumber: phone,
            auth: recovery.auth,
            onVerified: (credential) => recovery.verify(phone, credential),
          ),
        ),
      );
      if (verified != true) {
        await _closeRecovery();
        return;
      }
      if (mounted) setState(() => _verifiedPhone = phone);
    } catch (error) {
      await _closeRecovery();
      if (mounted) {
        setState(
          () => _error = (context) => authErrorMessage(
            context,
            error,
            context.tr(
              'Could not start verification. Try again.',
              'যাচাই শুরু করা যায়নি। আবার চেষ্টা করুন।',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePassword() async {
    if (_busy || !_form.currentState!.validate()) return;
    final recovery = _recovery;
    if (recovery == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await recovery.updatePassword(_password.text);
      await _closeRecovery();
      TextInput.finishAutofillContext();
      if (!mounted) return;
      if (AuthService.isSignedIn) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Password changed.', 'পাসওয়ার্ড বদলেছে।')),
          ),
        );
      }
      Navigator.pop(context, _verifiedPhone);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = (context) => authErrorMessage(
          context,
          error,
          context.tr(
            'Could not change your password. Try again.',
            'পাসওয়ার্ড বদলানো যায়নি। আবার চেষ্টা করুন।',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restart() async {
    setState(() {
      _verifiedPhone = null;
      _error = null;
      _busy = true;
      _password.clear();
      _confirmation.clear();
    });
    await _closeRecovery();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final verified = _verifiedPhone != null;
    return AuthPage(
      title: verified
          ? context.tr('Choose a new password', 'নতুন পাসওয়ার্ড দিন')
          : context.tr('Reset your password', 'পাসওয়ার্ড রিসেট'),
      description: verified
          ? context.tr(
              'Your number is verified. Choose at least 8 characters.',
              'নম্বর যাচাই হয়েছে। অন্তত ৮ অক্ষরের পাসওয়ার্ড বেছে নিন।',
            )
          : context.tr(
              'We’ll send a verification code to your account’s mobile number.',
              'অ্যাকাউন্টের মোবাইল নম্বরে একটি যাচাই কোড পাঠানো হবে।',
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
                if (verified) ...[
                  AuthPasswordField(
                    controller: _password,
                    enabled: !_busy,
                    label: context.tr('New password', 'নতুন পাসওয়ার্ড'),
                    isNew: true,
                  ),
                  const SizedBox(height: 12),
                  AuthPasswordField(
                    controller: _confirmation,
                    enabled: !_busy,
                    label: context.tr(
                      'Confirm new password',
                      'নতুন পাসওয়ার্ড আবার লিখুন',
                    ),
                    isNew: true,
                    validator: (value) => value == _password.text
                        ? null
                        : context.tr(
                            'The passwords do not match.',
                            'দুই পাসওয়ার্ড মিলছে না।',
                          ),
                    onSubmitted: (_) => _savePassword(),
                  ),
                ] else
                  AuthPhoneField(
                    controller: _phone,
                    enabled: !_busy,
                    onSubmitted: (_) => _verifyPhone(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        AuthSubmitButton(
          label: verified
              ? context.tr('Change password', 'পাসওয়ার্ড বদলান')
              : context.tr('Send verification code', 'যাচাই কোড পাঠান'),
          onPressed: verified ? _savePassword : _verifyPhone,
          busy: _busy,
        ),
        if (verified) ...[
          const SizedBox(height: 6),
          TextButton(
            onPressed: _busy ? null : _restart,
            child: Text(
              context.tr('Verify your number again', 'আবার নম্বর যাচাই করুন'),
            ),
          ),
        ],
      ],
    );
  }
}
