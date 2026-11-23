import 'package:flutter/material.dart';

import '../widgets/griyo_ui.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/property/property_repositories.dart';
import '../services/report_service.dart';
import '../services/supabase_rental_requests.dart';
import '../services/supabase_services.dart';
import 'supabase_service_bookings_screen.dart';
import 'supabase_chat_screen.dart';
import 'supabase_service_marketplace_screen.dart';
import 'details_screen.dart';
import 'griyo_managed_content_ui.dart';
import 'looking_for_details_screen.dart';
import 'post_type_screen.dart';

class SupabaseRentalRequestsScreen extends StatefulWidget {
  const SupabaseRentalRequestsScreen({super.key, required this.alerts});

  final Stream<GriyoInbox> alerts;

  @override
  State<SupabaseRentalRequestsScreen> createState() =>
      _SupabaseRentalRequestsScreenState();
}

class _SupabaseRentalRequestsScreenState
    extends State<SupabaseRentalRequestsScreen> {
  bool _mine = false;
  Stream<List<RentalRow>> _posts = SupabaseRentalRequests.watch();
  String? _busyId;

  void _reload({bool? mine}) {
    setState(() {
      _mine = mine ?? _mine;
      _posts = SupabaseRentalRequests.watch(
        owner: _mine ? NativeSupabaseAuth.profileId : null,
      );
    });
  }

  Future<void> _open(String id) async {
    if (_busyId != null) return;
    setState(() => _busyId = id);
    try {
      final post = await SupabaseRentalRequests.fetch(id);
      if (!mounted) return;
      if (post == null) {
        _toast('This request has closed.', 'চাহিদাটি বন্ধ হয়েছে।');
        _reload();
        return;
      }
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => LookingForDetailsScreen(postId: id, data: post),
        ),
      );
    } catch (_) {
      if (mounted) {
        _toast('Could not open this request.', 'চাহিদাটি খোলা যায়নি।');
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _setOpen(String id, bool open) async {
    if (_busyId != null) return;
    setState(() => _busyId = id);
    try {
      await SupabaseRentalRequests.setOpen(id, open: open);
    } catch (error) {
      if (mounted) {
        if (ReportService.isModerationHold(error)) {
          _toast(
            'Griyo hid this request during review.',
            'যাচাইয়ের পর Griyo এই চাহিদাটি লুকিয়েছে।',
          );
        } else {
          _toast('Could not update this request.', 'চাহিদাটি আপডেট হয়নি।');
        }
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _toast(String en, String bn) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(en, bn))));
  }

  Future<void> _post() async {
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LookingForPostScreen()),
    );
    if (published == true && mounted) _reload(mine: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Looking for a home', 'বাসা খুঁজছি')),
      actions: [RentalMatchBell(alerts: widget.alerts)],
    ),
    floatingActionButton: FloatingActionButton(
      tooltip: context.tr('Post a home request', 'বাসার চাহিদা পোস্ট করুন'),
      onPressed: _post,
      child: const Icon(Icons.add),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(context.tr('All requests', 'সব চাহিদা')),
              ),
              ButtonSegment(
                value: true,
                label: Text(context.tr('My requests', 'আমার চাহিদা')),
              ),
            ],
            selected: {_mine},
            onSelectionChanged: (selected) => _reload(mine: selected.single),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<RentalRow>>(
            stream: _posts,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: _reload,
                    child: Text(
                      context.tr(
                        'Could not load requests. Retry',
                        'চাহিদা লোড হয়নি। আবার চেষ্টা করুন',
                      ),
                    ),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data ?? [];
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                  children: [
                    if (rows.isEmpty)
                      GriyoEmptyState(
                        icon: Icons.search_rounded,
                        title: context.tr(
                          'No home requests yet',
                          'এখনো কোনো বাসার চাহিদা নেই',
                        ),
                        subtitle: context.tr(
                          'Tell landlords what kind of home you need.',
                          'কী ধরনের বাসা খুঁজছেন, মালিকদের জানান।',
                        ),
                        actionLabel: context.tr(
                          'Post a request',
                          'চাহিদা পোস্ট করুন',
                        ),
                        onAction: _post,
                      ),
                    for (final row in rows) _tile(row),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _tile(RentalRow row) {
    final id = row['id'] as String;
    final open = row['status'] == 'active';
    final owned = row['owner_profile_id'] == NativeSupabaseAuth.profileId;
    final min = row['min_budget'];
    final max = row['max_budget'];
    final budget = switch ((min, max)) {
      (final Object low, final Object high) => '৳$low – ৳$high',
      (null, final Object high) => context.tr(
        'Up to ৳$high',
        'সর্বোচ্চ ৳$high',
      ),
      (final Object low, null) => context.tr('From ৳$low', '৳$low থেকে'),
      _ => '',
    };
    final subtitle = [
      row['preferred_area'],
      row['property_type'],
      if (budget.isNotEmpty) budget,
    ].join(' · ');
    return GriyoSurface(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.person_search_outlined),
        title: Text(
          row['title'].toString(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle),
            const SizedBox(height: 5),
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text(
                open
                    ? context.tr('Active', 'চালু')
                    : context.tr('Closed', 'বন্ধ'),
              ),
            ),
          ],
        ),
        onTap: _busyId == null ? () => _open(id) : null,
        trailing: owned
            ? PopupMenuButton<bool>(
                enabled: _busyId == null,
                onSelected: (value) => _setOpen(id, value),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: !open,
                    child: Text(
                      open
                          ? context.tr('Close request', 'চাহিদা বন্ধ করুন')
                          : context.tr(
                              'Reopen request',
                              'চাহিদা আবার চালু করুন',
                            ),
                    ),
                  ),
                ],
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}

Future<Widget?> resolveGriyoNotification(RentalRow alert) async {
  if (alert['kind'] == 'announcement') {
    return GriyoAnnouncementScreen(announcement: alert);
  }
  Widget? target;
  final service = alert['booking_id'] != null || alert['need_id'] != null;
  final chat = alert['thread_id'] as String?;
  if (chat != null) {
    target = SupabaseChatScreen(threadId: chat);
  } else if (alert['booking_id'] case final String id) {
    target = SupabaseServiceBookingDetails(id: id);
  } else if (alert['need_id'] case final String id) {
    final need = await SupabaseServices.need(id);
    if (need != null) target = ServiceRequestDetails(request: need);
  } else if (alert['kind'] == 'matching_home_request') {
    final id = alert['request_id'] as String;
    final request = await SupabaseRentalRequests.fetch(id);
    if (request != null && request['status'] == 'active') {
      target = LookingForDetailsScreen(postId: id, data: request);
    }
  } else {
    final id = alert['listing_id'] as String;
    final listing = await PropertyRepositories.current.fetchById(id);
    if (listing?.data['status'] == 'active') {
      target = DetailsScreen(post: listing!.toPost());
    }
  }
  if (chat == null) {
    await SupabaseRentalRequests.markRead(
      alert['id'] as String,
      service: service,
    );
  }
  return target;
}

class RentalMatchBell extends StatelessWidget {
  const RentalMatchBell({super.key, required this.alerts});

  final Stream<GriyoInbox> alerts;

  @override
  Widget build(BuildContext context) => StreamBuilder<GriyoInbox>(
    stream: alerts,
    builder: (context, snapshot) {
      final unread = snapshot.data?.unread ?? 0;
      return IconButton(
        tooltip: context.tr('Notifications', 'নোটিফিকেশন'),
        icon: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: const Icon(Icons.notifications_none_rounded),
        ),
        onPressed: () => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => _RentalMatchesScreen(alerts: alerts),
          ),
        ),
      );
    },
  );
}

class _RentalMatchesScreen extends StatefulWidget {
  const _RentalMatchesScreen({required this.alerts});

  final Stream<GriyoInbox> alerts;

  @override
  State<_RentalMatchesScreen> createState() => _RentalMatchesScreenState();
}

class _RentalMatchesScreenState extends State<_RentalMatchesScreen> {
  bool _opening = false;
  bool? _readFilter;

  Future<void> _open(RentalRow alert) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final target = await resolveGriyoNotification(alert);
      if (!mounted) return;
      if (target == null) {
        _toast('This match has closed.', 'মিলে যাওয়া পোস্টটি এখন বন্ধ।');
      } else {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => target),
        );
      }
    } catch (_) {
      if (mounted) {
        _toast('Could not open this notification.', 'নোটিফিকেশনটি খোলা যায়নি।');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _toast(String en, String bn) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(en, bn))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Notifications', 'নোটিফিকেশন'))),
    body: StreamBuilder<GriyoInbox>(
      stream: widget.alerts,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              context.tr(
                'Could not load notifications.',
                'নোটিফিকেশন লোড করা যায়নি।',
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final inbox = snapshot.data!;
        final rows = inbox.rows
            .where(
              (row) =>
                  _readFilter == null ||
                  (row['read_at'] != null) == _readFilter,
            )
            .toList();
        final read = inbox.total - inbox.unread;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (filter, title) in <(bool?, String)>[
                    (
                      null,
                      context.tr('All ${inbox.total}', 'সব ${inbox.total}'),
                    ),
                    (
                      false,
                      context.tr(
                        'Unread ${inbox.unread}',
                        'অপঠিত ${inbox.unread}',
                      ),
                    ),
                    (true, context.tr('Read $read', 'পড়া $read')),
                  ])
                    ChoiceChip(
                      label: Text(title),
                      selected: _readFilter == filter,
                      onSelected: (selected) {
                        if (selected) setState(() => _readFilter = filter);
                      },
                    ),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.tr(
                            'No notifications here yet.',
                            'এখানে এখনো কোনো নোটিফিকেশন নেই।',
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final event = switch (row['kind']) {
                          'chat_message' => context.tr(
                            'New message',
                            'নতুন মেসেজ',
                          ),
                          'pending' => context.tr(
                            'New booking request',
                            'নতুন বুকিংয়ের অনুরোধ এসেছে',
                          ),
                          'selected' => context.tr(
                            'You were selected for this job',
                            'গ্রাহক কাজটির জন্য আপনাকে বেছে নিয়েছেন',
                          ),
                          'accepted' => context.tr(
                            'Your booking was accepted',
                            'সেবাদাতা আপনার বুকিং গ্রহণ করেছেন',
                          ),
                          'scheduled' => context.tr(
                            'Your appointment has been scheduled',
                            'সেবাদাতা কাজের সময় ঠিক করেছেন',
                          ),
                          'in_progress' => context.tr(
                            'Work has started',
                            'সেবাদাতা কাজ শুরু করেছেন',
                          ),
                          'completion_pending' => context.tr(
                            'Work is ready for your confirmation',
                            'সেবাদাতা কাজ শেষ করেছেন। সেবা পেলে নিশ্চিত করুন',
                          ),
                          'completed' => context.tr(
                            'Customer confirmed completion',
                            'গ্রাহক কাজ সম্পন্ন হওয়ার বিষয়টি নিশ্চিত করেছেন',
                          ),
                          'cancelled' => context.tr(
                            'Booking cancelled',
                            'বুকিং বাতিল হয়েছে',
                          ),
                          'rejected' => context.tr(
                            'Booking declined',
                            'সেবাদাতা বুকিং গ্রহণ করেননি',
                          ),
                          'reply' => context.tr(
                            'A provider replied to your request',
                            'আপনার সেবার অনুরোধে উত্তর এসেছে',
                          ),
                          'reply_updated' => context.tr(
                            'A provider updated their reply',
                            'সেবাদাতা তাঁর উত্তর আপডেট করেছেন',
                          ),
                          _ => null,
                        };
                        final owner = row['kind'] == 'matching_home_request';
                        final date = DateTime.tryParse(
                          row['created_at']?.toString() ?? '',
                        )?.toLocal();
                        return Card(
                          child: ListTile(
                            title: Text(
                              event ??
                                  (owner
                                      ? context.tr(
                                          'A home request matches your listing',
                                          'আপনার পোস্টের সঙ্গে একটি বাসার চাহিদা মিলেছে',
                                        )
                                      : context.tr(
                                          'A rental matches your request',
                                          'আপনার চাহিদার সঙ্গে একটি বাসা মিলেছে',
                                        )),
                            ),
                            leading: Icon(
                              row['kind'] == 'chat_message'
                                  ? Icons.chat_bubble_outline
                                  : event != null
                                  ? Icons.handyman_outlined
                                  : owner
                                  ? Icons.person_search_outlined
                                  : Icons.home_work_outlined,
                            ),
                            subtitle: row['subject'] != null
                                ? Text(row['subject'] as String)
                                : date == null
                                ? null
                                : Text(
                                    MaterialLocalizations.of(
                                      context,
                                    ).formatMediumDate(date),
                                  ),
                            trailing: Icon(
                              row['read_at'] == null
                                  ? Icons.fiber_manual_record
                                  : Icons.chevron_right,
                              size: row['read_at'] == null ? 12 : 22,
                            ),
                            onTap: _opening ? null : () => _open(row),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}
