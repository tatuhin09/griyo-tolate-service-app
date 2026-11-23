import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/localization/app_language.dart';
import '../models/service_request.dart';
import '../services/auth_service.dart';
import '../services/service_request_service.dart';
import '../theme/app_colors.dart';
import 'message_screen.dart';

class ServiceRequestDetailsScreen extends StatefulWidget {
  const ServiceRequestDetailsScreen({super.key, required this.requestId});

  final String requestId;

  @override
  State<ServiceRequestDetailsScreen> createState() =>
      _ServiceRequestDetailsScreenState();
}

class _ServiceRequestDetailsScreenState
    extends State<ServiceRequestDetailsScreen> {
  late final _request = ServiceRequestService.requestStream(widget.requestId);
  late final _timeline = ServiceRequestService.timelineStream(widget.requestId);
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.textDark,
              elevation: 0,
              title: const Text('Request Details'),
            ),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: Text(
                  'This service request is unavailable.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            ),
          );
        }

        final request = ServiceRequestRecord.fromDocument(snapshot.data!);

        return _buildPage(request);
      },
    );
  }

  Widget _buildPage(ServiceRequestRecord request) {
    final uid = AuthService.uid;

    final isProvider = request.isProvider(uid);

    final isRequester = request.isRequester(uid);

    final counterpart = request.counterpartName(uid);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        scrolledUnderElevation: .5,
        title: const Text(
          'Request Details',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHero(request),
                  const SizedBox(height: 12),
                  _buildProgress(request.status, isProvider: isProvider),
                  const SizedBox(height: 12),
                  _buildPeopleCard(
                    request,
                    counterpart: counterpart,
                    isProvider: isProvider,
                  ),
                  const SizedBox(height: 12),
                  _section(
                    title: 'Request Information',
                    icon: Icons.fact_check_outlined,
                    child: Column(
                      children: [
                        _detailRow(
                          icon: Icons.location_on_outlined,
                          label: 'Service location',
                          value: request.location.isEmpty
                              ? 'Not specified'
                              : request.location,
                        ),
                        _divider(),
                        _detailRow(
                          icon: Icons.event_outlined,
                          label: 'Preferred date',
                          value: _formatDateTime(
                            request.preferredDate,
                            dateOnly: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    title: 'Job Description',
                    icon: Icons.notes_rounded,
                    child: Text(
                      request.details.isEmpty
                          ? 'No additional details were provided.'
                          : request.details,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.55,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildScheduleCard(request),
                  const SizedBox(height: 12),
                  _buildTimeline(),
                  if (request.status == ServiceRequestStatus.completed &&
                      request.reviewEligible &&
                      isRequester) ...[
                    const SizedBox(height: 12),
                    _buildReviewCard(request),
                  ],
                  if (request.status == ServiceRequestStatus.cancelled ||
                      request.status == ServiceRequestStatus.rejected) ...[
                    const SizedBox(height: 12),
                    _buildClosedReason(request),
                  ],
                  if (!isProvider && !isRequester) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'You do not have permission to manage this request.',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomActions(
        request,
        isProvider: isProvider,
        isRequester: isRequester,
      ),
    );
  }

  Widget _buildHero(ServiceRequestRecord request) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: request.serviceImage == null
                    ? const Icon(
                        Icons.home_repair_service_outlined,
                        color: AppColors.primary,
                        size: 25,
                      )
                    : Image.network(
                        request.serviceImage!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(
                              Icons.home_repair_service_outlined,
                              color: AppColors.primary,
                              size: 25,
                            ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.serviceTitle,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (request.serviceCategory.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        request.serviceCategory,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _StatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 15,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Request #${request.id.substring(0, request.id.length >= 8 ? 8 : request.id.length).toUpperCase()}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _formatDateTime(request.createdAt),
                style: const TextStyle(color: AppColors.textLight, fontSize: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(
    ServiceRequestStatus status, {
    required bool isProvider,
  }) {
    const activeFlow = [
      ServiceRequestStatus.pending,
      ServiceRequestStatus.accepted,
      ServiceRequestStatus.scheduled,
      ServiceRequestStatus.inProgress,
      ServiceRequestStatus.completionPending,
      ServiceRequestStatus.completed,
    ];

    final closed =
        status == ServiceRequestStatus.cancelled ||
        status == ServiceRequestStatus.rejected;

    if (closed) {
      return _section(
        title: 'Request Status',
        icon: Icons.info_outline_rounded,
        child: Row(
          children: [
            Icon(
              status == ServiceRequestStatus.rejected
                  ? Icons.cancel_outlined
                  : Icons.block_outlined,
              color: const Color(0xFFB91C1C),
            ),
            const SizedBox(width: 8),
            Text(
              context.tr(status.label, status.labelBn),
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    final currentIndex = activeFlow.indexOf(status);

    return _section(
      title: context.tr('Booking progress', 'বুকিংয়ের অগ্রগতি'),
      icon: Icons.timeline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _nextStep(status, isProvider: isProvider),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 14),
          ...List.generate(activeFlow.length, (index) {
            final step = activeFlow[index];

            final complete = index < currentIndex;

            final current = index == currentIndex;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: complete || current
                            ? AppColors.primary
                            : AppColors.border,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        complete
                            ? Icons.check_rounded
                            : current
                            ? Icons.circle
                            : Icons.circle_outlined,
                        size: current ? 9 : 14,
                        color: complete || current
                            ? Colors.white
                            : AppColors.textLight,
                      ),
                    ),
                    if (index != activeFlow.length - 1)
                      Container(
                        width: 2,
                        height: 28,
                        color: complete ? AppColors.primary : AppColors.border,
                      ),
                  ],
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      context.tr(step.label, step.labelBn),
                      style: TextStyle(
                        color: current
                            ? AppColors.primary
                            : complete
                            ? AppColors.textDark
                            : AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  String _nextStep(ServiceRequestStatus status, {required bool isProvider}) {
    return switch (status) {
      ServiceRequestStatus.pending =>
        isProvider
            ? context.tr(
                'Accept to arrange a time with the customer.',
                'গ্রহণ করার পর গ্রাহকের সঙ্গে সময় ঠিক করুন।',
              )
            : context.tr(
                'Waiting for the provider to respond.',
                'প্রোভাইডারের উত্তরের অপেক্ষায়।',
              ),
      ServiceRequestStatus.accepted =>
        isProvider
            ? context.tr('Set a time for the work.', 'কাজের সময় ঠিক করুন।')
            : context.tr(
                'The provider will set the time.',
                'প্রোভাইডার কাজের সময় ঠিক করবেন।',
              ),
      ServiceRequestStatus.scheduled =>
        isProvider
            ? context.tr(
                'Tap Start Job when work begins.',
                'কাজ শুরু হলে কাজ শুরু করুন বোতামে চাপুন।',
              )
            : context.tr(
                'See the confirmed time below.',
                'নিশ্চিত সময় নিচে দেখুন।',
              ),
      ServiceRequestStatus.inProgress =>
        isProvider
            ? context.tr(
                'Mark the job finished once the work is done.',
                'কাজ শেষ হলে বোতামে জানিয়ে দিন।',
              )
            : context.tr(
                'The provider is working on your request.',
                'প্রোভাইডার কাজ করছেন।',
              ),
      ServiceRequestStatus.completionPending =>
        isProvider
            ? context.tr(
                'Waiting for the customer to confirm.',
                'গ্রাহকের নিশ্চিতকরণের অপেক্ষায়।',
              )
            : context.tr(
                'Confirm once you have received the completed work.',
                'কাজ বুঝে পেলে নিশ্চিত করুন।',
              ),
      _ => context.tr(status.label, status.labelBn),
    };
  }

  Widget _buildPeopleCard(
    ServiceRequestRecord request, {
    required String counterpart,
    required bool isProvider,
  }) {
    final photo = request.counterpartPhotoUrl(AuthService.uid);

    final phone = request.counterpartPhone(AuthService.uid);

    return _section(
      title: isProvider ? 'Customer' : 'Service Provider',
      icon: Icons.person_outline_rounded,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: photo == null
                ? const Icon(
                    Icons.person_rounded,
                    color: AppColors.primary,
                    size: 25,
                  )
                : Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.person_rounded,
                      color: AppColors.primary,
                      size: 25,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  counterpart,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (phone.isNotEmpty && request.bookingConfirmed) ...[
                  const SizedBox(height: 3),
                  Text(
                    phone,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (phone.isNotEmpty && request.bookingConfirmed)
            IconButton(
              onPressed: () => _call(phone),
              tooltip: context.tr('Call', 'ফোন করুন'),
              icon: const Icon(Icons.call_outlined),
              color: AppColors.primary,
            ),
          IconButton(
            onPressed: _busy ? null : () => _openChat(request),
            tooltip: context.tr('Griyo Chat', 'গ্রিয়ো চ্যাট'),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleCard(ServiceRequestRecord request) {
    return _section(
      title: context.tr('Schedule', 'কাজের সময়'),
      icon: Icons.event_available_outlined,
      child: request.scheduledAt == null
          ? _EmptyLine(
              icon: Icons.schedule_outlined,
              text: context.tr(
                'Time is yet to be confirmed.',
                'সময় এখনও নিশ্চিত হয়নি।',
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatDateTime(request.scheduledAt),
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (request.scheduleNote.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    request.scheduleNote,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildTimeline() {
    return _section(
      title: 'Activity Timeline',
      icon: Icons.history_rounded,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _timeline,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
            );
          }

          final docs = snapshot.data?.docs ?? const [];

          if (docs.isEmpty) {
            return const _EmptyLine(
              icon: Icons.history_rounded,
              text: 'No activity history yet.',
            );
          }

          return Column(
            children: List.generate(docs.length, (index) {
              final data = docs[index].data();

              final note = (data['note'] ?? data['eventType'] ?? 'Update')
                  .toString();

              final createdAt = data['createdAt'];

              final date = createdAt is Timestamp ? createdAt.toDate() : null;

              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == docs.length - 1 ? 0 : 11,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            note,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (date != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              _formatDateTime(date),
                              style: const TextStyle(
                                color: AppColors.textLight,
                                fontSize: 8.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildReviewCard(ServiceRequestRecord request) {
    return _section(
      title: 'Review',
      icon: Icons.star_outline_rounded,
      child: request.reviewSubmitted
          ? const Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 20,
                ),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'You reviewed this completed service.',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ],
            )
          : SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _showReviewDialog(request),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.star_rounded, size: 18),
                label: const Text(
                  'Write a Review',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
    );
  }

  Widget _buildClosedReason(ServiceRequestRecord request) {
    return _section(
      title: request.status == ServiceRequestStatus.rejected
          ? 'Rejection Details'
          : 'Cancellation Details',
      icon: Icons.info_outline_rounded,
      child: Text(
        request.cancellationReason.isEmpty
            ? 'No reason was provided.'
            : request.cancellationReason,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11,
          height: 1.45,
        ),
      ),
    );
  }

  Widget _buildBottomActions(
    ServiceRequestRecord request, {
    required bool isProvider,
    required bool isRequester,
  }) {
    if (!isProvider && !isRequester) {
      return const SizedBox.shrink();
    }

    final buttons = <Widget>[];

    if (isProvider) {
      switch (request.status) {
        case ServiceRequestStatus.pending:
          buttons.add(
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _rejectRequest(request),
                child: Text(context.tr('Reject', 'প্রত্যাখ্যান করুন')),
              ),
            ),
          );

          buttons.add(
            Expanded(
              child: FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => ServiceRequestService.acceptRequest(request.id),
                        success: 'Request accepted.',
                      ),
                child: Text(context.tr('Accept', 'গ্রহণ করুন')),
              ),
            ),
          );
          break;

        case ServiceRequestStatus.accepted:
          buttons.add(
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _scheduleRequest(request),
                icon: const Icon(Icons.event_available_outlined, size: 18),
                label: Text(context.tr('Schedule Job', 'সময় ঠিক করুন')),
              ),
            ),
          );
          break;

        case ServiceRequestStatus.scheduled:
          buttons.add(
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => ServiceRequestService.startJob(request.id),
                        success: 'Job started.',
                      ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(context.tr('Start Job', 'কাজ শুরু করুন')),
              ),
            ),
          );
          break;

        case ServiceRequestStatus.inProgress:
          buttons.add(
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _confirmFinishJob(request),
                icon: const Icon(Icons.task_alt_rounded),
                label: Text(context.tr('Finish Job', 'কাজ শেষ করুন')),
              ),
            ),
          );
          break;

        case ServiceRequestStatus.completionPending:
        case ServiceRequestStatus.completed:
        case ServiceRequestStatus.rejected:
        case ServiceRequestStatus.cancelled:
          break;
      }
    }

    if (isRequester &&
        request.status == ServiceRequestStatus.completionPending) {
      buttons.add(
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _confirmCustomerCompletion(request),
            icon: const Icon(Icons.verified_rounded, size: 18),
            label: Text(context.tr('Confirm Completion', 'কাজ বুঝে পেয়েছি')),
          ),
        ),
      );
    }

    if ((isRequester && request.status == ServiceRequestStatus.pending) ||
        request.status == ServiceRequestStatus.accepted ||
        request.status == ServiceRequestStatus.scheduled) {
      buttons.add(
        Expanded(
          child: OutlinedButton(
            onPressed: _busy ? null : () => _cancelRequest(request),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB91C1C),
              side: const BorderSide(color: Color(0xFFFECACA)),
            ),
            child: Text(context.tr('Cancel Request', 'বুকিং বাতিল করুন')),
          ),
        ),
      );
    }

    if (buttons.isEmpty) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < buttons.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              buttons[i],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.trim());

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('কল করা যাচ্ছে না।')));
  }

  Future<void> _openChat(ServiceRequestRecord request) async {
    await _run(() async {
      final conversationId = await ServiceRequestService.ensureConversation(
        request,
      );

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: request.counterpartName(AuthService.uid),
            otherUserId: request.counterpartId(AuthService.uid),
            otherUserName: request.counterpartName(AuthService.uid),
            serviceRequestId: request.id,
          ),
        ),
      );
    });
  }

  Future<void> _scheduleRequest(ServiceRequestRecord request) async {
    final now = DateTime.now();

    final lastDate = now.add(const Duration(days: 180));
    final preferred = request.preferredDate;
    final initialDate =
        preferred != null &&
            preferred.isAfter(now) &&
            preferred.isBefore(lastDate)
        ? preferred
        : now;
    final pickedDate = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: lastDate,
      initialDate: initialDate,
    );

    if (pickedDate == null || !mounted) {
      return;
    }

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: request.scheduledAt != null
          ? TimeOfDay.fromDateTime(request.scheduledAt!)
          : const TimeOfDay(hour: 10, minute: 0),
    );

    if (pickedTime == null || !mounted) {
      return;
    }

    final scheduledAt = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    final noteController = TextEditingController(text: request.scheduleNote);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Confirm Schedule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_formatDateTime(scheduledAt)),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Schedule note (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('Confirm', 'নিশ্চিত করুন')),
            ),
          ],
        );
      },
    );

    final note = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true) {
      return;
    }

    await _run(
      () => ServiceRequestService.scheduleRequest(
        requestId: request.id,
        scheduledAt: scheduledAt,
        note: note,
      ),
      success: 'Schedule confirmed.',
    );
  }

  Future<void> _rejectRequest(ServiceRequestRecord request) async {
    final reason = await _reasonDialog(
      title: 'Reject Request',
      hint: 'Why are you rejecting this request?',
      actionLabel: 'Reject',
    );

    if (reason == null) return;

    await _run(
      () => ServiceRequestService.rejectRequest(request.id, reason: reason),
      success: 'Request rejected.',
    );
  }

  Future<void> _cancelRequest(ServiceRequestRecord request) async {
    final reason = await _reasonDialog(
      title: 'Cancel Request',
      hint: 'Why do you want to cancel?',
      actionLabel: 'Cancel Request',
    );

    if (reason == null) return;

    await _run(
      () => ServiceRequestService.cancelRequest(
        requestId: request.id,
        reason: reason,
      ),
      success: 'Request cancelled.',
    );
  }

  Future<String?> _reasonDialog({
    required String title,
    required String hint,
    required String actionLabel,
  }) async {
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: 3,
            maxLines: 5,
            decoration: InputDecoration(hintText: hint),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();

                if (text.isEmpty) {
                  return;
                }

                Navigator.pop(dialogContext, text);
              },
              child: Text(actionLabel),
            ),
          ],
        );
      },
    );

    controller.dispose();

    return result;
  }

  Future<void> _confirmCustomerCompletion(ServiceRequestRecord request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            context.tr('Confirm service completion?', 'কাজ বুঝে পেয়েছেন?'),
          ),
          content: Text(
            context.tr(
              'After you confirm, you can leave a verified review.',
              'কাজ বুঝে পাওয়ার পর নিশ্চিত করুন। এরপর রিভিউ দিতে পারবেন।',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('Not Yet', 'এখন নয়')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('Confirm', 'নিশ্চিত করুন')),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    await _run(
      () => ServiceRequestService.confirmCompletion(request.id),
      success: 'Service completed. You can now leave a verified review.',
    );
  }

  Future<void> _confirmFinishJob(ServiceRequestRecord request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(context.tr('Finish this job?', 'কাজ শেষ হয়েছে?')),
          content: const Text(
            'This will tell the customer that the work is finished. The customer must confirm before the job becomes completed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('Not Yet', 'এখন নয়')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('Finish Job', 'কাজ শেষ করুন')),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    await _run(
      () => ServiceRequestService.finishJob(request.id),
      success: 'Customer confirmation requested.',
    );
  }

  Future<void> _showReviewDialog(ServiceRequestRecord request) async {
    double rating = 5;
    final controller = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Rate this service'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      5,
                      (index) => IconButton(
                        onPressed: () {
                          setDialogState(() {
                            rating = index + 1;
                          });
                        },
                        icon: Icon(
                          index < rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ),
                  TextField(
                    controller: controller,
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Write your review',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Later'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Submit Review'),
                ),
              ],
            );
          },
        );
      },
    );

    final comment = controller.text.trim();
    controller.dispose();

    if (submitted != true) {
      return;
    }

    await _run(() async {
      await ServiceRequestService.submitReview(
        request: request,
        rating: rating,
        comment: comment,
      );
    }, success: 'Review submitted.');
  }

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;

    setState(() {
      _busy = true;
    });

    try {
      await action();

      if (!mounted) return;

      if (success != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FirebaseFunctionsException
                ? error.message ??
                      context.tr('Please try again.', 'আবার চেষ্টা করুন।')
                : error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 31,
                height: 31,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.primary, size: 17),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: AppColors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 9.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
      child: Divider(height: 1, color: AppColors.border),
    );
  }

  static String _formatDateTime(DateTime? value, {bool dateOnly = false}) {
    if (value == null) {
      return 'Not specified';
    }

    final date = '${value.day}/${value.month}/${value.year}';

    if (dateOnly) {
      return date;
    }

    final hour = value.hour == 0
        ? 12
        : value.hour > 12
        ? value.hour - 12
        : value.hour;

    final minute = value.minute.toString().padLeft(2, '0');

    final period = value.hour >= 12 ? 'PM' : 'AM';

    return '$date • $hour:$minute $period';
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.textLight),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ServiceRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final visual = _statusVisual(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: visual.background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        context.tr(status.label, status.labelBn),
        style: TextStyle(
          color: visual.foreground,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _StatusVisual {
  const _StatusVisual({required this.foreground, required this.background});

  final Color foreground;
  final Color background;
}

_StatusVisual _statusVisual(ServiceRequestStatus status) {
  switch (status) {
    case ServiceRequestStatus.pending:
      return const _StatusVisual(
        foreground: Color(0xFFB45309),
        background: Color(0xFFFFF7ED),
      );
    case ServiceRequestStatus.accepted:
      return const _StatusVisual(
        foreground: AppColors.primary,
        background: AppColors.primaryLight,
      );
    case ServiceRequestStatus.scheduled:
      return const _StatusVisual(
        foreground: Color(0xFF2563EB),
        background: Color(0xFFEFF6FF),
      );
    case ServiceRequestStatus.inProgress:
      return const _StatusVisual(
        foreground: Color(0xFF7C3AED),
        background: Color(0xFFF5F3FF),
      );
    case ServiceRequestStatus.completionPending:
      return const _StatusVisual(
        foreground: Color(0xFF0F766E),
        background: Color(0xFFF0FDFA),
      );
    case ServiceRequestStatus.completed:
      return const _StatusVisual(
        foreground: AppColors.success,
        background: AppColors.successSoft,
      );
    case ServiceRequestStatus.rejected:
    case ServiceRequestStatus.cancelled:
      return const _StatusVisual(
        foreground: Color(0xFFB91C1C),
        background: Color(0xFFFEF2F2),
      );
  }
}
