import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/service_need_post.dart';
import '../services/auth_service.dart';
import '../services/service_need_service.dart';
import '../theme/app_colors.dart';
import 'service_need_offer_actions.dart';

class ProviderJobsNearYouScreen extends StatelessWidget {
  const ProviderJobsNearYouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        title: const Text(
          'Jobs Near You',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: ServiceNeedService.matchedNeedsForProviderStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            );
          }

          if (snapshot.hasError) {
            return const _JobsMessageState(
              icon: Icons.cloud_off_outlined,
              title: 'Jobs load করা যাচ্ছে না',
              subtitle:
                  'Connection অথবা access rules ঠিক হলে jobs এখানে দেখা যাবে।',
            );
          }

          final uid = AuthService.uid?.trim() ?? '';

          final jobs =
              (snapshot.data?.docs ?? const [])
                  .map(ServiceNeedPost.fromDocument)
                  .where(
                    (job) =>
                        job.raw['requestMode'] == 'marketplace' &&
                        job.visibility == 'matched_providers' &&
                        job.isOpen &&
                        job.customerId != uid,
                  )
                  .toList()
                ..sort(_compareJobs);

          if (jobs.isEmpty) {
            return const _JobsMessageState(
              icon: Icons.travel_explore_rounded,
              title: 'No matched jobs right now',
              subtitle:
                  'নতুন কোনো কাজ আপনার service ও area-এর সঙ্গে match হলে এখানে দেখা যাবে।',
            );
          }

          return ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            itemCount: jobs.length + 1,
            separatorBuilder: (context, index) => const SizedBox(height: 11),
            itemBuilder: (context, index) {
              if (index == 0) {
                return _JobsHeader(count: jobs.length);
              }

              final job = jobs[index - 1];

              return _JobCard(
                job: job,
                onView: () => _openJobDetails(context, job),
              );
            },
          );
        },
      ),
    );
  }

  static int _compareJobs(ServiceNeedPost first, ServiceNeedPost second) {
    if (first.urgent != second.urgent) {
      return first.urgent ? -1 : 1;
    }

    final firstDate = first.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final secondDate =
        second.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

    return secondDate.compareTo(firstDate);
  }

  static void _openJobDetails(BuildContext context, ServiceNeedPost job) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _JobDetailsSheet(job: job),
    );
  }
}

class _JobsHeader extends StatelessWidget {
  const _JobsHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF0ECFF), Color(0xFFFBFAFF)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: .12)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.work_outline_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == 1 ? '1 matched job' : '$count matched jobs',
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Only jobs matched to your provider account are shown.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, required this.onView});

  final ServiceNeedPost job;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final remainingOffers = job.maxOffers - job.offerCount;
    final availableOfferSlots = remainingOffers < 0 ? 0 : remainingOffers;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onView,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      job.categoryTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (job.urgent) const _UrgentBadge(),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                job.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 15,
                  height: 1.25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (job.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  job.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _DetailLine(
                icon: Icons.location_on_outlined,
                text: job.area.isEmpty ? 'Area not provided' : job.area,
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _InfoChip(
                    icon: Icons.event_available_outlined,
                    text: 'Free booking',
                  ),
                  _InfoChip(
                    icon: Icons.schedule_outlined,
                    text: _scheduleLabel(job),
                  ),
                  if (job.atHomeService)
                    const _InfoChip(icon: Icons.home_outlined, text: 'At home'),
                ],
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$availableOfferSlots of ${job.maxOffers} offer slots available',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: onView,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: const Text('View Job'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      textStyle: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobDetailsSheet extends StatelessWidget {
  const _JobDetailsSheet({required this.job});

  final ServiceNeedPost job;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    return Container(
      height: mediaQuery.size.height * .88,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Job Details',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          job.categoryTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (job.urgent) const _UrgentBadge(),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    job.title,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 20,
                      height: 1.25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (job.imageUrls.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Image.network(
                          job.imageUrls.first,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: AppColors.surfaceMuted,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: AppColors.textLight,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _DetailsPanel(
                    children: [
                      _DetailLine(
                        icon: Icons.location_on_outlined,
                        text: job.area.isEmpty ? 'Area not provided' : job.area,
                      ),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.event_available_outlined,
                        text: 'Free booking',
                      ),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.event_outlined,
                        text: _scheduleLabel(job),
                      ),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.forum_outlined,
                        text:
                            '${job.offerCount} of ${job.maxOffers} offers received',
                      ),
                    ],
                  ),
                  if (job.description.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'What the customer needs',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      job.description,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        height: 1.55,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.privacy_tip_outlined,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Use Griyo Chat to arrange the visit after booking.',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 9.5,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ServiceNeedOfferActions(needId: job.id),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailsPanel extends StatelessWidget {
  const _DetailsPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: children),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: AppColors.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 10.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _UrgentBadge extends StatelessWidget {
  const _UrgentBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(99),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 13, color: Color(0xFFE11D48)),
          SizedBox(width: 3),
          Text(
            'Urgent',
            style: TextStyle(
              color: Color(0xFFE11D48),
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _JobsMessageState extends StatelessWidget {
  const _JobsMessageState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: AppColors.primary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _scheduleLabel(ServiceNeedPost job) {
  final parts = <String>[];
  final date = job.preferredDate;

  if (date != null) {
    parts.add('${date.day}/${date.month}/${date.year}');
  }

  final time = job.preferredTime.trim();

  if (time.isNotEmpty) {
    parts.add(time);
  }

  return parts.isEmpty ? 'Flexible schedule' : parts.join(' • ');
}
