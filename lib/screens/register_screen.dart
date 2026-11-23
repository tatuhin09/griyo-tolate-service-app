import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../widgets/auth_form.dart';
import 'otp_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _acceptedTerms = false;
  bool _openingOtp = false;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_openingOtp || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final phone = AuthService.normalizeBangladeshPhone(_phone.text);
    final firstName = _firstName.text;
    final lastName = _lastName.text;
    final password = _password.text;

    setState(() => _openingOtp = true);
    final verified = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OtpScreen(
          phoneNumber: phone,
          onVerified: (credential) =>
              AuthService.completePhonePasswordRegistration(
                firstName: firstName,
                lastName: lastName,
                phoneNumber: phone,
                password: password,
                phoneCredential: credential,
              ),
        ),
      ),
    );
    if (!mounted) return;

    setState(() => _openingOtp = false);
    if (verified == true) {
      TextInput.finishAutofillContext();
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: context.tr('Create your account', 'অ্যাকাউন্ট খুলুন'),
      description: context.tr(
        'Verify your number with an SMS code in the next step.',
        'পরের ধাপে SMS কোড দিয়ে আপনার নম্বর যাচাই করুন।',
      ),
      children: [
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _firstName,
                  autofillHints: const [AutofillHints.givenName],
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  validator: (value) => value?.trim().isNotEmpty == true
                      ? null
                      : context.tr('Enter your name.', 'আপনার নাম লিখুন।'),
                  decoration: InputDecoration(
                    labelText: context.tr('First name', 'নাম'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _lastName,
                  autofillHints: const [AutofillHints.familyName],
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: context.tr(
                      'Last name (optional)',
                      'পদবি (ঐচ্ছিক)',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AuthPhoneField(controller: _phone),
                const SizedBox(height: 12),
                AuthPasswordField(
                  controller: _password,
                  label: context.tr('Password', 'পাসওয়ার্ড'),
                  isNew: true,
                ),
                const SizedBox(height: 6),
                FormField<bool>(
                  initialValue: false,
                  validator: (_) => _acceptedTerms
                      ? null
                      : context.tr(
                          'Accept the terms to continue.',
                          'চালিয়ে যেতে সম্মতি দিন।',
                        ),
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _acceptedTerms,
                        onChanged: (value) {
                          setState(() => _acceptedTerms = value == true);
                          field.didChange(_acceptedTerms);
                        },
                        title: Text(
                          context.tr(
                            'I agree to Griyo’s Terms of Service and Privacy Policy.',
                            'আমি Griyo-এর ব্যবহারের শর্ত ও গোপনীয়তা নীতিতে সম্মত।',
                          ),
                        ),
                      ),
                      if (field.errorText != null)
                        Text(
                          field.errorText!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AuthSubmitButton(
          label: context.tr('Send verification code', 'যাচাই কোড পাঠান'),
          onPressed: _continue,
          busy: _openingOtp,
        ),
      ],
    );
  }
}
