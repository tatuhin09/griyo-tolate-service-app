import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../widgets/auth_form.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phoneNumber,
    required this.onVerified,
    this.auth,
  });

  final String phoneNumber;
  final Future<void> Function(PhoneAuthCredential) onVerified;
  final FirebaseAuth? auth;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  Timer? _timer;
  int _seconds = 0;
  int _request = 0;
  int? _resendToken;
  String? _verificationId;
  String Function(BuildContext)? _error;
  bool _sending = false;
  bool _verifying = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_sendCode());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  bool _isCurrent(int request) => mounted && !_finished && request == _request;

  void _cooldown() {
    _timer?.cancel();
    _seconds = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _seconds--);
      if (_seconds == 0) timer.cancel();
    });
  }

  Future<void> _sendCode() async {
    if (_sending || _verifying || _seconds > 0) return;
    final request = ++_request;
    setState(() {
      _sending = true;
      _error = null;
    });

    void fail(Object error) {
      if (!_isCurrent(request) || _verifying) return;
      setState(() {
        _sending = false;
        _error = (context) => authErrorMessage(
          context,
          error,
          context.tr(
            'Could not send a code. Try again.',
            'কোড পাঠানো যায়নি। আবার চেষ্টা করুন।',
          ),
        );
      });
    }

    try {
      await AuthService.verifyPhoneNumber(
        phoneNumber: widget.phoneNumber,
        auth: widget.auth,
        resendToken: _resendToken,
        onAutoVerified: (credential) {
          if (_isCurrent(request)) unawaited(_verify(credential));
        },
        onCodeSent: (id, token) {
          if (!_isCurrent(request)) return;
          setState(() {
            _verificationId = id;
            _resendToken = token;
            _sending = false;
            _code.clear();
            _cooldown();
          });
        },
        onVerificationFailed: fail,
        onCodeAutoRetrievalTimeout: (id) {
          if (!_isCurrent(request)) return;
          setState(() {
            _verificationId ??= id;
            _sending = false;
          });
        },
      );
    } catch (error) {
      fail(error);
    }
  }

  Future<void> _submitCode() async {
    final id = _verificationId;
    if (_sending ||
        _verifying ||
        id == null ||
        !_form.currentState!.validate()) {
      return;
    }
    await _verify(
      PhoneAuthProvider.credential(verificationId: id, smsCode: _code.text),
    );
  }

  Future<void> _verify(PhoneAuthCredential credential) async {
    if (_verifying || _finished) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await widget.onVerified(credential);
      if (!mounted) return;
      _finished = true;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = (context) => authErrorMessage(
          context,
          error,
          context.tr(
            'Verification failed. Try again.',
            'যাচাই করা যায়নি। আবার চেষ্টা করুন।',
          ),
        );
        if (error is FirebaseAuthException &&
            (error.code == 'session-expired' ||
                error.code == 'invalid-verification-id')) {
          _verificationId = null;
          _seconds = 0;
          _timer?.cancel();
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _verifying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: context.tr('Verify your mobile number', 'মোবাইল নম্বর যাচাই'),
      description: context.tr(
        'Enter the 6-digit code sent to ${widget.phoneNumber}.',
        '${widget.phoneNumber} নম্বরে পাঠানো ৬ সংখ্যার কোড দিন।',
      ),
      error: _error,
      busy: _verifying,
      children: [
        Form(
          key: _form,
          child: TextFormField(
            controller: _code,
            enabled: !_verifying && !_sending && _verificationId != null,
            autofillHints: const [AutofillHints.oneTimeCode],
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              TextInputFormatter.withFunction((_, value) {
                final code = value.text.replaceAllMapped(
                  RegExp(r'[০-৯]'),
                  (match) =>
                      (match[0]!.codeUnitAt(0) - '০'.codeUnitAt(0)).toString(),
                );
                return value.copyWith(text: code);
              }),
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            validator: (value) => value?.length == 6
                ? null
                : context.tr('Enter the 6-digit code.', '৬ সংখ্যার কোডটি দিন।'),
            onFieldSubmitted: (_) => _submitCode(),
            decoration: InputDecoration(
              labelText: context.tr('Verification code', 'যাচাই কোড'),
              prefixIcon: Icon(Icons.sms_outlined),
            ),
          ),
        ),
        const SizedBox(height: 16),
        AuthSubmitButton(
          label: context.tr('Verify code', 'কোড যাচাই করুন'),
          onPressed: _verificationId == null || _sending ? null : _submitCode,
          busy: _verifying,
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _seconds == 0 && !_sending && !_verifying
              ? _sendCode
              : null,
          child: Text(
            _sending
                ? context.tr('Sending code…', 'কোড পাঠানো হচ্ছে…')
                : _seconds > 0
                ? context.tr(
                    'Resend (${_seconds}s)',
                    'আবার পাঠান (${_seconds}s)',
                  )
                : context.tr('Resend code', 'আবার কোড পাঠান'),
          ),
        ),
      ],
    );
  }
}
