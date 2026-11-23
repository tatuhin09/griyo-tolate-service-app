import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../models/service_need_offer.dart';
import '../models/service_need_post.dart';
import '../services/service_need_offer_service.dart';
import '../services/service_need_service.dart';
import 'service_request_details_screen.dart';

class ServiceNeedOfferActions extends StatefulWidget {
  const ServiceNeedOfferActions({super.key, required this.needId});

  final String needId;

  @override
  State<ServiceNeedOfferActions> createState() =>
      _ServiceNeedOfferActionsState();
}

class _ServiceNeedOfferActionsState extends State<ServiceNeedOfferActions> {
  late final _offer = ServiceNeedOfferService.myOfferForNeedStream(
    widget.needId,
  );
  late final _need = ServiceNeedService.needStream(widget.needId);
  bool _withdrawing = false;

  Future<void> _withdraw() async {
    setState(() => _withdrawing = true);
    try {
      await ServiceNeedOfferService.withdrawOffer(widget.needId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Could not withdraw. Check whether the request is still open.',
              'আগ্রহ প্রত্যাহার হয়নি। চাহিদাটি এখনও খোলা আছে কি না দেখুন।',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _need,
      builder: (context, jobSnapshot) {
        final doc = jobSnapshot.data;
        if (doc == null || !doc.exists) return const SizedBox.shrink();
        final job = ServiceNeedPost.fromDocument(doc);
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _offer,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(context.tr('Reply unavailable', 'উত্তর লোড হয়নি'));
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final offer = snapshot.data!.exists
                ? ServiceNeedOffer.fromDocument(snapshot.data!)
                : null;
            final booking = offer?.serviceRequestId;
            if (offer?.isSelected == true && booking != null) {
              return FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ServiceRequestDetailsScreen(requestId: booking),
                  ),
                ),
                child: Text(context.tr('View booking', 'বুকিং দেখুন')),
              );
            }
            final canEdit = offer?.isActive == true && job.isOpen;
            if (!canEdit && (offer != null || !job.canReceiveOffers)) {
              return Text(
                offer == null
                    ? context.tr('Replies are closed.', 'উত্তর দেওয়ার সময় শেষ।')
                    : (offer.isTerminal
                          ? offer.status.label
                          : job.status.label),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: _withdrawing
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              _OfferDialog(needId: job.id, initial: offer),
                        ),
                  icon: const Icon(Icons.volunteer_activism_outlined),
                  label: Text(
                    canEdit
                        ? context.tr('Edit my reply', 'আমার উত্তর সম্পাদনা')
                        : context.tr('Offer to help', 'কাজে আগ্রহ জানান'),
                  ),
                ),
                if (canEdit)
                  TextButton(
                    onPressed: _withdrawing ? null : _withdraw,
                    child: Text(
                      context.tr('Withdraw reply', 'উত্তর প্রত্যাহার করুন'),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _OfferDialog extends StatefulWidget {
  const _OfferDialog({required this.needId, required this.initial});

  final String needId;
  final ServiceNeedOffer? initial;

  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  final _form = GlobalKey<FormState>();
  String _message = '';
  String _duration = '';
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    _form.currentState!.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ServiceNeedOfferService.sendOrUpdateOffer(
        serviceNeedId: widget.needId,
        message: _message,
        estimatedDuration: _duration,
        availableTime: widget.initial?.availableTime ?? '',
        availableDate: widget.initial?.availableDate,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.tr(
          'Could not send your reply. Check whether the request is still open.',
          'উত্তর পাঠানো যায়নি। চাহিদাটি এখনও খোলা আছে কি না দেখুন।',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(context.tr('Offer to help', 'কাজে আগ্রহ জানান')),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: widget.initial?.message,
              decoration: InputDecoration(
                labelText: context.tr(
                  'How can you help?',
                  'কীভাবে কাজটি করবেন?',
                ),
              ),
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              validator: (value) => (value?.trim().length ?? 0) < 10
                  ? context.tr(
                      'Describe your work in at least 10 characters.',
                      'অন্তত ১০ অক্ষরে কাজটি বর্ণনা করুন।',
                    )
                  : null,
              onSaved: (value) => _message = value?.trim() ?? '',
            ),
            TextFormField(
              initialValue: widget.initial?.estimatedDuration,
              decoration: InputDecoration(
                labelText: context.tr('Estimated duration', 'আনুমানিক সময়'),
                hintText: context.tr('e.g. 2 hours', 'যেমন ২ ঘণ্টা'),
              ),
              maxLength: 80,
              validator: (value) => (value?.trim().length ?? 0) < 2
                  ? context.tr('Add an estimate.', 'একটি আনুমানিক সময় লিখুন।')
                  : null,
              onSaved: (value) => _duration = value?.trim() ?? '',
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
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(context.tr('Close', 'বন্ধ করুন')),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? context.tr('Sending…', 'পাঠানো হচ্ছে…')
                : context.tr('Send reply', 'উত্তর পাঠান'),
          ),
        ),
      ],
    );
  }
}
