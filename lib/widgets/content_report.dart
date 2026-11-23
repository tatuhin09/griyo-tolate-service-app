import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../screens/login_screen.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../core/backend/native_supabase_auth.dart';

String reportReasonLabel(BuildContext context, String code) => switch (code) {
  'fraud' => context.tr(
    'Fake or suspected scam',
    'ভুয়া পোস্ট বা প্রতারণার সন্দেহ',
  ),
  'incorrect' => context.tr('Incorrect information', 'ভুল তথ্য'),
  'spam' => context.tr(
    'Spam or repeated posting',
    'স্প্যাম বা একই পোস্ট বারবার',
  ),
  'harassment' => context.tr('Harassment or threats', 'হয়রানি বা হুমকি'),
  'inappropriate' => context.tr('Inappropriate content', 'অনুপযুক্ত বিষয়বস্তু'),
  'unavailable' => context.tr('No longer available', 'এখন আর পাওয়া যাচ্ছে না'),
  'other' => context.tr('Other reason', 'অন্য কারণ'),
  _ => code,
};

Future<void> showContentReport(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  String? messageId,
}) async {
  if (targetId.trim().isEmpty) return;
  if (!AuthService.isSignedIn) {
    if (NativeSupabaseAuth.enabled) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
    if (!context.mounted || !AuthService.isSignedIn) return;
  }

  final duplicate = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ContentReportDialog(
      target: target,
      targetId: targetId,
      messageId: messageId,
    ),
  );
  if (!context.mounted || duplicate == null) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        duplicate
            ? context.tr(
                'You already reported this.',
                'আপনি আগেই এটি রিপোর্ট করেছেন।',
              )
            : context.tr(
                'Report sent for review.',
                'রিপোর্টটি যাচাইয়ের জন্য পাঠানো হয়েছে।',
              ),
      ),
    ),
  );
}

class _ContentReportDialog extends StatefulWidget {
  const _ContentReportDialog({
    required this.target,
    required this.targetId,
    required this.messageId,
  });

  final ReportTarget target;
  final String targetId;
  final String? messageId;

  @override
  State<_ContentReportDialog> createState() => _ContentReportDialogState();
}

class _ContentReportDialogState extends State<_ContentReportDialog> {
  final _form = GlobalKey<FormState>();
  final _details = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final duplicate = await ReportService.submit(
        target: widget.target,
        targetId: widget.targetId,
        reason: _reason!,
        details: _details.text,
        messageId: widget.messageId,
      );
      if (mounted) Navigator.pop(context, duplicate);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error.code == 'not-found'
            ? context.tr(
                'This content is no longer available.',
                'এই পোস্ট বা প্রোফাইলটি আর পাওয়া যাচ্ছে না।',
              )
            : error.code == 'failed-precondition'
            ? context.tr(
                'This content cannot be reported.',
                'এটি রিপোর্ট করা যাবে না।',
              )
            : context.tr(
                'Could not send the report. Please try again.',
                'রিপোর্ট পাঠানো যায়নি। আবার চেষ্টা করুন।',
              );
      });
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = switch (error.code) {
          '42501' => context.tr(
            'This content cannot be reported.',
            'এটি রিপোর্ট করা যাবে না।',
          ),
          '22023' => context.tr(
            'Check the reason and details.',
            'কারণ ও বিবরণ মিলিয়ে দেখুন।',
          ),
          _ => context.tr(
            'Could not send the report. Please try again.',
            'রিপোর্ট পাঠানো যায়নি। আবার চেষ্টা করুন।',
          ),
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = context.tr(
          'Could not send the report. Please try again.',
          'রিপোর্ট পাঠানো যায়নি। আবার চেষ্টা করুন।',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile =
        widget.target == ReportTarget.profile ||
        widget.target == ReportTarget.provider;
    final chat = widget.target == ReportTarget.chat;
    final requiresDetails =
        _reason == ReportReason.other || (chat && widget.messageId == null);
    return PopScope(
      canPop: !_sending,
      child: AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.flag_outlined),
        title: Text(
          chat
              ? widget.messageId == null
                    ? context.tr('Report chat', 'চ্যাট রিপোর্ট করুন')
                    : context.tr('Report message', 'মেসেজ রিপোর্ট করুন')
              : profile
              ? context.tr('Report profile', 'প্রোফাইল রিপোর্ট করুন')
              : context.tr('Report post', 'পোস্ট রিপোর্ট করুন'),
        ),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (chat) ...[
                Text(
                  widget.messageId == null
                      ? context.tr(
                          'Add a description for the moderator. Your chat history stays private.',
                          'মডারেটরের জন্য কী ঘটেছে লিখুন। চ্যাটের মেসেজগুলো ব্যক্তিগত থাকবে।',
                        )
                      : context.tr(
                          'The moderator will see the message you selected.',
                          'বেছে নেওয়া মেসেজটি মডারেটর দেখতে পাবেন।',
                        ),
                ),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<ReportReason>(
                initialValue: _reason,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.tr('Reason', 'কারণ'),
                ),
                items: [
                  for (final reason in ReportReason.values)
                    if (!(profile || chat) ||
                        reason != ReportReason.unavailable)
                      DropdownMenuItem(
                        value: reason,
                        child: Text(reportReasonLabel(context, reason.name)),
                      ),
                ],
                onChanged: _sending
                    ? null
                    : (value) => setState(() => _reason = value),
                validator: (value) => value == null
                    ? context.tr('Select a reason.', 'একটি কারণ বেছে নিন।')
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _details,
                readOnly: _sending,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: requiresDetails
                      ? context.tr('What happened?', 'কী ঘটেছে?')
                      : context.tr('Details (optional)', 'বিস্তারিত (ঐচ্ছিক)'),
                ),
                validator: (value) =>
                    requiresDetails && (value?.trim().isEmpty ?? true)
                    ? context.tr('Describe what happened.', 'কী ঘটেছে লিখুন।')
                    : null,
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: Text(context.tr('Cancel', 'ফিরে যান')),
          ),
          FilledButton(
            onPressed: _sending ? null : _submit,
            child: Text(
              _sending
                  ? context.tr('Sending…', 'পাঠানো হচ্ছে…')
                  : context.tr('Send report', 'রিপোর্ট পাঠান'),
            ),
          ),
        ],
      ),
    );
  }
}
