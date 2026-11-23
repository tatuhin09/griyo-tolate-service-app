import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/localization/bangladesh_mobile.dart';
import '../widgets/auth_form.dart';

class SupabasePhoneOtpScreen extends StatefulWidget {
  const SupabasePhoneOtpScreen({
    super.key,
    this.linking = false,
    this.request = NativeSupabaseAuth.requestOtp,
    this.verify = NativeSupabaseAuth.verifyOtp,
  });

  final bool linking;
  final Future<void> Function(String phone) request;
  final Future<void> Function(String phone, String code) verify;

  @override
  State<SupabasePhoneOtpScreen> createState() => _SupabasePhoneOtpScreenState();
}

class _SupabasePhoneOtpScreenState extends State<SupabasePhoneOtpScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  Timer? _timer;
  String? _sentTo;
  int _remaining = 0;
  bool _busy = false;
  String Function(BuildContext)? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit({bool resend = false}) async {
    if (_busy || (resend && _remaining > 0)) return;
    final authenticating = _sentTo != null && !resend;
    final String phone;
    try {
      phone = _sentTo ?? normalizeBangladeshMobile(_phone.text);
    } on FormatException {
      setState(
        () => _error = (context) => context.tr(
          'Enter a valid Bangladesh mobile number.',
          'বাংলাদেশের একটি সঠিক মোবাইল নম্বর দিন।',
        ),
      );
      return;
    }
    final code = _code.text.trim().replaceAllMapped(
      RegExp(r'[০-৯]'),
      (match) => (match[0]!.codeUnitAt(0) - '০'.codeUnitAt(0)).toString(),
    );
    if (authenticating && !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _error = (context) => context.tr(
          'Enter the six-digit SMS code.',
          'এসএমএসের ছয় সংখ্যার কোড দিন।',
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    var verified = false;
    try {
      if (authenticating) {
        await widget.verify(phone, code);
        verified = true;
      } else {
        await widget.request(phone);
        if (!mounted) return;
        setState(() {
          _sentTo = phone;
          _code.clear();
          _remaining = 60;
        });
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          final remaining = (60 - timer.tick).clamp(0, 60);
          if (!mounted || remaining <= 0) timer.cancel();
          if (mounted) setState(() => _remaining = remaining);
        });
      }
    } catch (error) {
      if (mounted) {
        final limited =
            error is AuthException &&
            (error.statusCode == '429' ||
                error.code == 'over_sms_send_rate_limit' ||
                error.code == 'over_request_rate_limit');
        setState(
          () => _error = (context) => limited
              ? context.tr(
                  'Too many attempts. Please wait and retry.',
                  'অনেকবার চেষ্টা করা হয়েছে। কিছুক্ষণ পর আবার চেষ্টা করুন।',
                )
              : authenticating
              ? context.tr(
                  'The code could not be verified. Check it or request another.',
                  'কোড যাচাই হয়নি। মিলিয়ে দেখুন বা নতুন কোড নিন।',
                )
              : context.tr(
                  'SMS could not be sent. Please try again.',
                  'এসএমএস পাঠানো যায়নি। আবার চেষ্টা করুন।',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (verified && mounted) {
      // PopScope observes the busy state on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop(true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipient = _sentTo;
    return AuthPage(
      title: recipient == null
          ? widget.linking
                ? context.tr(
                    'Link your mobile number',
                    'মোবাইল নম্বর যুক্ত করুন',
                  )
                : context.tr('Sign in with phone', 'ফোন নম্বর দিয়ে লগইন')
          : context.tr('Verify your number', 'ফোন নম্বর যাচাই করুন'),
      description: recipient == null
          ? context.tr(
              'We will text you a six-digit code.',
              'আপনার ফোনে ছয় সংখ্যার একটি কোড পাঠাব।',
            )
          : context.tr(
              'Enter the code sent to $recipient.',
              '$recipient নম্বরে পাঠানো কোডটি দিন।',
            ),
      busy: _busy,
      error: _error,
      children: [
        if (recipient == null)
          TextField(
            controller: _phone,
            enabled: !_busy,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: InputDecoration(
              labelText: context.tr('Mobile number', 'মোবাইল নম্বর'),
              hintText: '01712345678',
            ),
            onSubmitted: (_) => _submit(),
          )
        else
          TextField(
            controller: _code,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            decoration: InputDecoration(
              labelText: context.tr('SMS code', 'এসএমএস কোড'),
            ),
            onSubmitted: (_) => _submit(),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            recipient == null
                ? context.tr('Send code', 'কোড পাঠান')
                : context.tr('Verify code', 'কোড যাচাই করুন'),
          ),
        ),
        if (recipient != null)
          TextButton(
            onPressed: _busy || _remaining > 0
                ? null
                : () => _submit(resend: true),
            child: Text(
              _remaining == 0
                  ? context.tr('Resend code', 'আবার কোড পাঠান')
                  : context.tr(
                      'Resend in $_remaining s',
                      '$_remaining সেকেন্ড পর আবার পাঠান',
                    ),
            ),
          ),
      ],
    );
  }
}
