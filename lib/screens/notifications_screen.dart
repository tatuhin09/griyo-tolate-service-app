import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../core/maps/listing_pins.dart';
import '../core/property/property_repositories.dart';
import '../models/tolet_post.dart';
import '../services/auth_service.dart';
import '../services/rental_alerts_service.dart';
import '../services/message_service.dart';
import '../services/service_request_service.dart';
import '../theme/app_colors.dart';
import 'details_screen.dart';
import 'looking_for_details_screen.dart';
import 'message_screen.dart';
import 'service_request_details_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final _rentalAlerts = AuthService.uid == null
      ? null
      : RentalAlertsService.alerts(AuthService.uid!);
  late final _conversations = MessageService.conversationsStream();
  late final _customerRequests = ServiceRequestService.customerRequestsStream();
  late final _providerRequests = ServiceRequestService.providerRequestsStream();
  bool _requestingPermission = false;
  bool _openingRental = false;

  Future<void> _enablePhoneAlerts() async {
    setState(() => _requestingPermission = true);
    final enabled = await RentalAlertsService.enablePhoneAlerts();
    if (!mounted) return;
    setState(() => _requestingPermission = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? context.tr(
                  'Phone alerts are enabled.',
                  'ফোনের নোটিফিকেশন চালু হয়েছে।',
                )
              : context.tr(
                  'Could not enable phone alerts. Check notification permissions.',
                  'ফোনের নোটিফিকেশন চালু হয়নি। অনুমতি দেওয়া আছে কি না দেখুন।',
                ),
        ),
      ),
    );
  }

  _NotificationItem? _rentalItem(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> notification,
  ) {
    final data = notification.data();
    final kind = data['kind'];
    if (kind != 'matching_home_request' && kind != 'matching_rental') {
      return null;
    }

    final owner = kind == 'matching_home_request';
    final rent = listingRentLabel(data['rent']?.toString() ?? '');
    final beds = _integer(data['bedrooms']);
    final facts = [
      if (rent != null) context.tr('$rent/month', '$rent/মাস'),
      if (beds > 0) context.tr('$beds bedrooms', '$beds বেডরুম'),
    ].join(' · ');
    return _NotificationItem(
      title: owner
          ? context.tr(
              'Someone nearby is looking for a home',
              'কাছাকাছি একজন বাসা খুঁজছেন',
            )
          : context.tr(
              'A rental matches your home request',
              'আপনার চাহিদার সঙ্গে একটি বাসা মিলেছে',
            ),
      body: owner
          ? context.tr(
              'Your rental matches their area and requirements. View their request.',
              'আপনার বাসার এলাকা ও তথ্য তাঁর চাহিদার সঙ্গে মিলে। পোস্টটি দেখুন।',
            )
          : facts.isNotEmpty
          ? facts
          : context.tr(
              'View the matching rental.',
              'মিলে যাওয়া ভাড়ার পোস্টটি দেখুন।',
            ),
      time: _date(data['createdAt']),
      icon: owner ? Icons.travel_explore_rounded : Icons.home_outlined,
      color: AppColors.primaryDark,
      unread: data['readAt'] == null,
      onTap: () => _openRental(notification, owner: owner),
    );
  }

  Future<void> _openRental(
    QueryDocumentSnapshot<Map<String, dynamic>> notification, {
    required bool owner,
  }) async {
    if (_openingRental) return;
    _openingRental = true;
    unawaited(RentalAlertsService.markRead(notification.reference));
    try {
      final data = notification.data();
      final id = _text(data[owner ? 'requestId' : 'listingId']);
      if (id.isEmpty || id.contains('/')) throw const FormatException();
      final Widget page;
      if (owner) {
        final request = await FirebaseFirestore.instance
            .collection('looking_for_posts')
            .doc(id)
            .get();
        final requestData = request.data();
        if (requestData == null ||
            !ToLetPost.isSearchableStatus(
              _text(requestData['status'], fallback: 'active'),
            )) {
          throw StateError('Request unavailable');
        }
        page = LookingForDetailsScreen(postId: id, data: requestData);
      } else {
        final record = await PropertyRepositories.current.fetchById(id);
        final post = record?.toPost();
        if (post == null ||
            !post.isAvailable ||
            !ToLetPost.isSearchableStatus(post.status)) {
          throw StateError('Rental unavailable');
        }
        page = DetailsScreen(post: post);
      }
      if (mounted) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => page),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'This post could not be opened.',
                'পোস্টটি এখন খোলা যাচ্ছে না।',
              ),
            ),
          ),
        );
      }
    } finally {
      _openingRental = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          context.tr('Notifications', 'নোটিফিকেশন'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (RentalAlertsService.supportsPhoneAlerts)
            IconButton(
              tooltip: context.tr(
                'Enable phone alerts',
                'ফোনের নোটিফিকেশন চালু করুন',
              ),
              onPressed: _requestingPermission ? null : _enablePhoneAlerts,
              icon: const Icon(Icons.notifications_active_outlined),
            ),
        ],
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _rentalAlerts,
        builder: (context, rentalSnapshot) {
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _conversations,
            builder: (context, conversationSnapshot) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _customerRequests,
                builder: (context, customerSnapshot) {
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _providerRequests,
                    builder: (context, providerSnapshot) {
                      final waiting =
                          rentalSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !rentalSnapshot.hasData ||
                          conversationSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !conversationSnapshot.hasData ||
                          customerSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !customerSnapshot.hasData ||
                          providerSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !providerSnapshot.hasData;

                      if (waiting) {
                        return const Center(
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        );
                      }

                      final items = <_NotificationItem>[
                        for (final doc in rentalSnapshot.data?.docs ?? const [])
                          ?_rentalItem(context, doc),
                      ];
                      final uid = AuthService.uid ?? '';

                      for (final doc
                          in conversationSnapshot.data?.docs ?? const []) {
                        final data = doc.data();
                        if (MessageService.isHiddenForCurrentUser(data)) {
                          continue;
                        }
                        final unreadMap = _map(data['unreadCount']);
                        final unread = _integer(unreadMap[uid]);

                        if (unread <= 0) continue;

                        items.add(
                          _NotificationItem(
                            title: unread == 1
                                ? context.tr(
                                    'You have a new message',
                                    'আপনার একটি নতুন মেসেজ আছে',
                                  )
                                : context.tr(
                                    'You have $unread new messages',
                                    'আপনার $unreadটি নতুন মেসেজ আছে',
                                  ),
                            body: _text(
                              data['lastMessage'],
                              fallback: _text(
                                data['postTitle'],
                                fallback: 'Open your Griyo conversation',
                              ),
                            ),
                            time: _date(data['updatedAt']),
                            icon: Icons.chat_bubble_outline_rounded,
                            color: AppColors.primary,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    conversationId: doc.id,
                                    title: _text(
                                      data['postTitle'],
                                      fallback: context.tr(
                                        'Griyo chat',
                                        'Griyo চ্যাট',
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      }

                      for (final doc
                          in customerSnapshot.data?.docs ?? const []) {
                        final data = doc.data();
                        final status = _text(
                          data['status'],
                          fallback: 'pending',
                        );

                        items.add(
                          _NotificationItem(
                            title: _customerStatusTitle(status),
                            body: _text(
                              data['serviceTitle'],
                              fallback: 'Your service request',
                            ),
                            time: _date(
                              data['statusUpdatedAt'] ?? data['updatedAt'],
                            ),
                            icon: Icons.home_repair_service_outlined,
                            color: const Color(0xFF0EA66C),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ServiceRequestDetailsScreen(
                                    requestId: doc.id,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      }

                      for (final doc
                          in providerSnapshot.data?.docs ?? const []) {
                        final data = doc.data();
                        final status = _text(
                          data['status'],
                          fallback: 'pending',
                        );

                        items.add(
                          _NotificationItem(
                            title: status == 'pending'
                                ? 'New service request'
                                : 'Service job updated',
                            body: _text(
                              data['serviceTitle'],
                              fallback: 'A customer needs your service',
                            ),
                            time: _date(
                              data['statusUpdatedAt'] ?? data['updatedAt'],
                            ),
                            icon: Icons.work_outline_rounded,
                            color: AppColors.warning,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ServiceRequestDetailsScreen(
                                    requestId: doc.id,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      }

                      items.sort((a, b) => b.time.compareTo(a.time));

                      final hasError =
                          rentalSnapshot.hasError ||
                          conversationSnapshot.hasError ||
                          customerSnapshot.hasError ||
                          providerSnapshot.hasError;

                      if (items.isEmpty) {
                        return _EmptyNotifications(hasError: hasError);
                      }

                      return RefreshIndicator(
                        onRefresh: () async {
                          await Future<void>.delayed(
                            const Duration(milliseconds: 450),
                          );
                        },
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                          itemCount: items.length + (hasError ? 1 : 0),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (hasError && index == 0) {
                              return const _PartialErrorCard();
                            }

                            final item = items[index - (hasError ? 1 : 0)];
                            return _NotificationCard(item: item);
                          },
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  static String _customerStatusTitle(String status) {
    switch (status) {
      case 'accepted':
        return 'Your request was accepted';
      case 'scheduled':
        return 'Your service is scheduled';
      case 'in_progress':
        return 'Your service has started';
      case 'completion_pending':
        return 'Service completion needs review';
      case 'completed':
        return 'Service completed';
      case 'rejected':
        return 'Provider could not accept the request';
      case 'cancelled':
        return 'Service request cancelled';
      default:
        return 'Service request sent';
    }
  }
}

class _NotificationItem {
  const _NotificationItem({
    required this.title,
    required this.body,
    required this.time,
    required this.icon,
    required this.color,
    required this.onTap,
    this.unread = false,
  });

  final String title;
  final String body;
  final DateTime time;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool unread;
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item});

  final _NotificationItem item;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: item.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(item.icon, color: item.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _relativeTime(item.time),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.unread)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.circle, size: 8, color: AppColors.primary),
                )
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textLight,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.hasError});

  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasError
                  ? Icons.cloud_off_outlined
                  : Icons.notifications_none_rounded,
              size: 54,
              color: AppColors.textLight,
            ),
            const SizedBox(height: 14),
            Text(
              hasError
                  ? 'Notifications could not be fully loaded'
                  : 'You are all caught up',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasError
                  ? 'Check your internet connection and try again.'
                  : 'Messages and service-request updates will appear here.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartialErrorCard extends StatelessWidget {
  const _PartialErrorCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, color: Color(0xFFEA580C)),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Some updates could not be loaded. The available updates are shown below.',
              style: TextStyle(
                color: Color(0xFF9A3412),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map<String, dynamic>) return value;

  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }

  return const <String, dynamic>{};
}

String _text(dynamic value, {String fallback = ''}) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

int _integer(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime _date(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return DateTime.fromMillisecondsSinceEpoch(0);
}

String _relativeTime(DateTime value) {
  if (value.millisecondsSinceEpoch == 0) return 'Recently';

  final difference = DateTime.now().difference(value);

  if (difference.inMinutes < 1) return 'Just now';
  if (difference.inHours < 1) return '${difference.inMinutes}m ago';
  if (difference.inDays < 1) return '${difference.inHours}h ago';
  if (difference.inDays < 7) return '${difference.inDays}d ago';

  return '${value.day}/${value.month}/${value.year}';
}
