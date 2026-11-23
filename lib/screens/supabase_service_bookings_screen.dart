import 'package:flutter/material.dart';
import '../widgets/griyo_ui.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_services.dart';
import 'supabase_service_ui.dart';
import '../services/supabase_chat.dart';
import 'supabase_chat_screen.dart';

class SupabaseServiceBookingsScreen extends StatefulWidget {
  const SupabaseServiceBookingsScreen({super.key, this.asProvider = false});

  final bool asProvider;

  @override
  State<SupabaseServiceBookingsScreen> createState() =>
      _SupabaseServiceBookingsScreenState();
}

class _SupabaseServiceBookingsScreenState
    extends State<SupabaseServiceBookingsScreen> {
  static const _pageSize = 30;
  late bool _provider = widget.asProvider;
  int _limit = _pageSize;
  late var _bookings = _watchBookings();

  Stream<List<ServiceRow>> _watchBookings() =>
      SupabaseServices.bookings(provider: _provider, limit: _limit + 1);

  void _reload() => setState(() => _bookings = _watchBookings());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('My bookings', 'আমার বুকিং'))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(context.tr('As customer', 'গ্রাহক হিসেবে')),
              ),
              ButtonSegment(
                value: true,
                label: Text(context.tr('As provider', 'সেবাদাতা হিসেবে')),
              ),
            ],
            selected: {_provider},
            onSelectionChanged: (selection) => setState(() {
              _provider = selection.single;
              _limit = _pageSize;
              _bookings = _watchBookings();
            }),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _bookings,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: serviceMessage(
                    context,
                    'Could not load bookings.',
                    'বুকিং খোলা যায়নি।',
                    retry: _reload,
                  ),
                );
              }
              final results = snapshot.data ?? [];
              final hasMore = results.length > _limit;
              final rows = results.take(_limit).toList(growable: false);
              if (rows.isEmpty) {
                return Center(
                  child: serviceMessage(
                    context,
                    'No bookings yet.',
                    'এখনো কোনো বুকিং নেই।',
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: rows.length + (hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == rows.length) {
                      return Center(
                        child: TextButton(
                          onPressed: () => setState(() {
                            _limit += _pageSize;
                            _bookings = _watchBookings();
                          }),
                          child: Text(context.tr('Load more', 'আরও দেখুন')),
                        ),
                      );
                    }
                    final row = rows[index];
                    return GriyoSurface(
                      padding: EdgeInsets.zero,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.event_note_outlined),
                        title: Text(row['service_title'] as String),
                        subtitle: Text(serviceStatus(context, row['status'])),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openServicePage(
                          context,
                          SupabaseServiceBookingDetails(
                            id: row['id'] as String,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class SupabaseServiceBookingDetails extends StatefulWidget {
  const SupabaseServiceBookingDetails({super.key, required this.id});

  final String id;

  @override
  State<SupabaseServiceBookingDetails> createState() =>
      _SupabaseServiceBookingDetailsState();
}

class _SupabaseServiceBookingDetailsState
    extends State<SupabaseServiceBookingDetails> {
  late var _booking = SupabaseServices.booking(widget.id);
  Future<ServiceRow?>? _review;
  String? _otherUser;
  Future<String?>? _name;
  bool _busy = false;
  bool _openingChat = false;

  Future<void> _update(String action) async {
    if (_busy) return;
    if (action == 'cancel' || action == 'confirm' || action == 'reject') {
      final (title, description) = switch (action) {
        'confirm' => (
          context.tr('Confirm completed work?', 'কাজ সম্পন্ন হয়েছে?'),
          context.tr(
            'Confirm once you have received the service.',
            'সেবা পাওয়ার পর কাজ সম্পন্ন হয়েছে বলে নিশ্চিত করুন।',
          ),
        ),
        'reject' => (
          context.tr('Decline this booking?', 'এই বুকিং প্রত্যাখ্যান করবেন?'),
          context.tr(
            'The customer will see that this request was declined.',
            'গ্রাহক দেখবেন যে অনুরোধটি প্রত্যাখ্যান করা হয়েছে।',
          ),
        ),
        _ => (
          context.tr('Cancel this booking?', 'এই বুকিং বাতিল করবেন?'),
          context.tr(
            'Both participants will see the cancellation.',
            'গ্রাহক ও সেবাদাতা দুজনেই বাতিলের তথ্য দেখতে পাবেন।',
          ),
        ),
      };
      final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Go back', 'ফিরে যান')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Confirm', 'নিশ্চিত করুন')),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await SupabaseServices.advance(widget.id, action);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        serviceToast(
          context,
          'Could not update the booking. Try again.',
          'বুকিং আপডেট করা যায়নি। আবার চেষ্টা করুন।',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reload() => setState(() {
    _booking = SupabaseServices.booking(widget.id);
    _review = null;
  });

  Future<void> _schedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (!mounted || time == null) return;
    final appointment = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!appointment.isAfter(DateTime.now())) {
      serviceToast(
        context,
        'Choose a future date and time.',
        'সামনের একটি দিন ও সময় বেছে নিন।',
      );
      return;
    }
    final success = await serviceForm(
      context,
      title: context.tr('Set appointment', 'সেবার সময় ঠিক করুন'),
      action: context.tr('Save appointment', 'সময় সেভ করুন'),
      fields: [
        ServiceField(
          'note',
          context.tr(
            'Note for customer (optional)',
            'গ্রাহকের জন্য নোট (ঐচ্ছিক)',
          ),
          max: 600,
          lines: 2,
        ),
      ],
      submit: (fields, _) => SupabaseServices.advance(
        widget.id,
        'schedule',
        appointment: appointment,
        note: fields['note'],
      ),
    );
    if (success && mounted) _reload();
  }

  Future<void> _addReview() async {
    final success = await serviceForm(
      context,
      title: context.tr('Review the service', 'সেবার রিভিউ দিন'),
      action: context.tr('Post review', 'রিভিউ পোস্ট করুন'),
      fields: [
        ServiceField(
          'stars',
          context.tr('Rating', 'রেটিং'),
          options: {for (var i = 1; i <= 5; i++) '$i': '★ $i / 5'},
        ),
        ServiceField(
          'comment',
          context.tr('Your experience (optional)', 'আপনার অভিজ্ঞতা (ঐচ্ছিক)'),
          max: 800,
          lines: 3,
        ),
      ],
      submit: (fields, _) => SupabaseServices.review(
        widget.id,
        int.parse(fields['stars']!),
        fields['comment']!,
      ),
    );
    if (success && mounted) {
      setState(() => _review = SupabaseServices.bookingReview(widget.id));
    }
  }

  Future<void> _openChat() async {
    setState(() => _openingChat = true);
    try {
      await openGriyoChat(context, 'booking', widget.id);
    } catch (_) {
      if (mounted) {
        serviceToast(context, 'Could not open chat.', 'চ্যাট খোলা যায়নি।');
      }
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Booking details', 'বুকিংয়ের বিবরণ')),
    ),
    body: StreamBuilder(
      stream: _booking,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: serviceMessage(
              context,
              'Could not open booking.',
              'বুকিং খোলা যায়নি।',
              retry: _reload,
            ),
          );
        }
        final row = snapshot.data?.firstOrNull;
        if (row == null) {
          return Center(
            child: serviceMessage(
              context,
              'This booking is unavailable.',
              'এই বুকিংটি উপলভ্য নেই।',
            ),
          );
        }
        final status = row['status'];
        final provider = row['provider_id'] == SupabaseServices.me;
        final otherUser =
            row[provider ? 'customer_id' : 'provider_id'] as String;
        if (_otherUser != otherUser) {
          _otherUser = otherUser;
          _name = SupabaseServices.displayName(otherUser);
        }
        final localizations = MaterialLocalizations.of(context);
        final time = DateTime.tryParse(
          row['scheduled_at']?.toString() ?? '',
        )?.toLocal();
        final appointment = time == null
            ? null
            : [
                localizations.formatMediumDate(time),
                localizations.formatTimeOfDay(TimeOfDay.fromDateTime(time)),
              ].join(' · ');
        final note = row['status_note'] as String?;
        final (action, label) = switch ((provider, status)) {
          (true, 'pending') => (
            'accept',
            context.tr('Accept request', 'অনুরোধ গ্রহণ করুন'),
          ),
          (true, 'accepted') => (
            'schedule',
            context.tr('Set appointment', 'সময় ঠিক করুন'),
          ),
          (true, 'scheduled') => (
            'start',
            context.tr('Start work', 'কাজ শুরু করুন'),
          ),
          (true, 'in_progress') => (
            'finish',
            context.tr('Mark work finished', 'কাজ শেষ হয়েছে জানান'),
          ),
          (false, 'completion_pending') => (
            'confirm',
            context.tr('Confirm work is done', 'কাজ সম্পন্ন নিশ্চিত করুন'),
          ),
          _ => (null, null),
        };
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card.filled(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row['service_title'] as String,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Chip(label: Text(serviceStatus(context, status))),
                    FutureBuilder(
                      future: _name,
                      builder: (context, person) => person.data == null
                          ? const SizedBox.shrink()
                          : ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.person_outline),
                              title: Text(person.data!),
                              subtitle: Text(
                                provider
                                    ? context.tr('Customer', 'গ্রাহক')
                                    : context.tr('Provider', 'সেবাদাতা'),
                              ),
                            ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(row['area'] as String),
                    ),
                    if (appointment != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_outlined),
                        title: Text(appointment),
                        subtitle: note == null ? null : Text(note),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(row['details'] as String),
            const SizedBox(height: 16),
            if (SupabaseChat.bookingAllowsChat(status))
              OutlinedButton.icon(
                onPressed: _openingChat ? null : _openChat,
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(context.tr('Message', 'মেসেজ')),
              ),
            if (action != null)
              FilledButton(
                onPressed: _busy
                    ? null
                    : action == 'schedule'
                    ? _schedule
                    : () => _update(action),
                child: Text(label!),
              ),
            if (status == 'pending' && provider)
              OutlinedButton(
                onPressed: _busy ? null : () => _update('reject'),
                child: Text(context.tr('Decline', 'প্রত্যাখ্যান করুন')),
              ),
            if (['pending', 'accepted', 'scheduled'].contains(status) &&
                !(status == 'pending' && provider))
              OutlinedButton(
                onPressed: _busy ? null : () => _update('cancel'),
                child: Text(context.tr('Cancel booking', 'বুকিং বাতিল করুন')),
              ),
            if (status == 'completed')
              FutureBuilder(
                future: _review ??= SupabaseServices.bookingReview(widget.id),
                builder: (context, review) {
                  if (review.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (review.hasError) {
                    return serviceMessage(
                      context,
                      'Could not load review.',
                      'রিভিউ খোলা যায়নি।',
                      retry: () => setState(
                        () =>
                            _review = SupabaseServices.bookingReview(widget.id),
                      ),
                    );
                  }
                  final value = review.data;
                  if (value == null) {
                    return provider
                        ? const SizedBox.shrink()
                        : FilledButton.icon(
                            onPressed: _addReview,
                            icon: const Icon(Icons.star_outline),
                            label: Text(
                              context.tr('Leave a review', 'রিভিউ দিন'),
                            ),
                          );
                  }
                  final comment = value['comment'] as String;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.star_outline),
                    title: Text('${value['rating']}/5'),
                    subtitle: comment.isEmpty ? null : Text(comment),
                  );
                },
              ),
          ],
        );
      },
    ),
  );
}
