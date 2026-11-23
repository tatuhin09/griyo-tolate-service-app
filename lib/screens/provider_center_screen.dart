import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/service_request.dart';
import '../services/auth_service.dart';
import '../services/customer_navigation_controller.dart';
import '../services/provider_account_service.dart';
import '../theme/app_colors.dart';
import 'provider_jobs_near_you_screen.dart';
import 'provider_my_services_screen.dart';
import 'service_provider_profile_screen.dart';
import 'service_requests_screen.dart';

class ProviderCenterScreen extends StatelessWidget {
  const ProviderCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = AuthService.uid;

    if (uid == null || uid.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textDark,
          elevation: 0,
          title: const Text('Provider Center'),
        ),
        body: const Center(
          child: Text(
            'Please sign in to continue.',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProviderAccountService.providerProfileStream(),
      builder: (context, profileSnapshot) {
        if (profileSnapshot.hasError ||
            (profileSnapshot.hasData && !profileSnapshot.data!.exists)) {
          return Scaffold(
            appBar: AppBar(title: const Text('Provider Center')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your account could not be loaded. Check your connection and reopen Provider Center.',
                ),
              ),
            ),
          );
        }
        if (!profileSnapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Provider Center')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final profile =
            profileSnapshot.data?.data() ?? const <String, dynamic>{};

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: ProviderAccountService.incomingRequestsStream(),
          builder: (context, requestSnapshot) {
            final requests = (requestSnapshot.data?.docs ?? const [])
                .map(ServiceRequestRecord.fromDocument)
                .toList();

            final performance = ProviderAccountService.performanceFrom(
              requests: requests,
              profile: profile,
            );

            return _ProviderCenterBody(
              key: ValueKey(uid),
              uid: uid,
              profile: profile,
              performance: performance,
            );
          },
        );
      },
    );
  }
}

class _ProviderCenterBody extends StatefulWidget {
  const _ProviderCenterBody({
    super.key,
    required this.uid,
    required this.profile,
    required this.performance,
  });

  final String uid;
  final Map<String, dynamic> profile;
  final ProviderPerformanceSummary performance;

  @override
  State<_ProviderCenterBody> createState() => _ProviderCenterBodyState();
}

class _ProviderCenterBodyState extends State<_ProviderCenterBody> {
  bool _busy = false;

  String get uid => widget.uid;
  Map<String, dynamic> get profile => widget.profile;
  ProviderPerformanceSummary get performance => widget.performance;

  Future<void> _runModeAction({
    required Future<void> Function() action,
    required String successMessage,
    bool returnToCustomer = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      setState(() => _busy = false);
      if (returnToCustomer) {
        CustomerNavigationController.instance.returnToServices(context);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final message = error is FirebaseException
          ? error.code == 'permission-denied'
                ? 'Setting was not saved. Please sign in again or contact support.'
                : 'Setting was not saved. Check your connection and try again.'
          : error.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _returnToCustomer() => _runModeAction(
    action: ProviderAccountService.switchToCustomerMode,
    successMessage: 'You are back in customer Services.',
    returnToCustomer: true,
  );

  @override
  Widget build(BuildContext context) {
    final name =
        (profile['displayName'] ?? profile['providerName'] ?? 'Griyo Provider')
            .toString();

    final providerModeEnabled = ProviderAccountService.providerModeEnabledFrom(
      profile,
    );
    final hasProviderAccount = ProviderAccountService.hasProviderAccountFrom(
      profile,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        title: const Text(
          'Provider Center',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : _returnToCustomer,
            child: const Text(
              'Customer Mode',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          children: [
            if (_busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
            ],
            Text(
              'V4 • ${providerModeEnabled
                  ? 'Provider Mode ON'
                  : hasProviderAccount
                  ? 'Provider Mode PAUSED'
                  : 'Provider setup'}',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            _buildHero(
              context,
              name: name,
              providerModeEnabled: providerModeEnabled,
              hasProviderAccount: hasProviderAccount,
            ),
            if (providerModeEnabled) ...[
              const SizedBox(height: 12),
              _buildProviderControls(context),
              const SizedBox(height: 12),
              _buildPerformanceCard(),
              const SizedBox(height: 12),
              _buildActions(context),
              const SizedBox(height: 12),
              _buildRankCard(),
              const SizedBox(height: 12),
              _buildSafetyCard(),
            ] else ...[
              const SizedBox(height: 12),
              _buildProviderStartGuide(resuming: hasProviderAccount),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHero(
    BuildContext context, {
    required String name,
    required bool providerModeEnabled,
    required bool hasProviderAccount,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5B46E8), Color(0xFF7967FF)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.business_center_outlined,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      performance.tier,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (providerModeEnabled)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Provider Mode',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            providerModeEnabled
                ? 'Manage bookings, jobs and your public provider profile.'
                : hasProviderAccount
                ? 'Your previous provider data is saved. Resume Provider Mode to manage it again.'
                : 'Enable Provider Mode to start receiving and managing service requests.',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
          if (!providerModeEnabled) ...[
            const SizedBox(height: 13),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy
                    ? null
                    : () => _runModeAction(
                        action: ProviderAccountService.enableProviderMode,
                        successMessage: hasProviderAccount
                            ? 'Provider Mode resumed. Activate paused services from My Services when ready.'
                            : 'Provider Mode enabled. Set up your public provider profile to get started.',
                      ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  hasProviderAccount
                      ? 'Resume Provider Mode'
                      : 'Enable Provider Mode',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProviderStartGuide({required bool resuming}) {
    Widget step(IconData icon, String title, String subtitle) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return _section(
      title: 'How Provider Mode works',
      icon: Icons.route_outlined,
      child: Column(
        children: [
          step(
            Icons.toggle_on_outlined,
            resuming ? '1. Resume Provider Mode' : '1. Enable Provider Mode',
            resuming
                ? 'Your profile, service history and provider documents are still saved.'
                : 'Your normal Griyo profile stays unchanged.',
          ),
          step(
            Icons.account_box_outlined,
            '2. Set up your provider profile',
            'Add services, coverage area, portfolio and availability.',
          ),
          step(
            Icons.travel_explore_outlined,
            '3. Get discovered by customers',
            'Active services appear in matching category and nearby-area results.',
          ),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: AppColors.primary,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'One account can use Customer Mode and Provider Mode. Provider tools remain separate from the normal public profile.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPerformanceCard() {
    return _section(
      title: 'Performance',
      icon: Icons.insights_outlined,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Pending',
                  value: '${performance.pending}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Active',
                  value: '${performance.active}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Completed',
                  value: '${performance.completed}',
                  valueColor: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Rating',
                  value: performance.rating > 0
                      ? performance.rating.toStringAsFixed(1)
                      : '—',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Reviews',
                  value: '${performance.reviewCount}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Completion',
                  value:
                      performance.completed + performance.cancelledOrRejected ==
                          0
                      ? '—'
                      : '${(performance.completionRate * 100).round()}%',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    return _section(
      title: 'Provider Tools',
      icon: Icons.grid_view_rounded,
      child: Column(
        children: [
          SizedBox(
            height: 58,
            child: _ActionTile(
              icon: Icons.travel_explore_rounded,
              title: 'Jobs Near You',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProviderJobsNearYouScreen(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _ActionTile(
                icon: Icons.inbox_outlined,
                title: 'Incoming Requests',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ServiceRequestsScreen(
                        initialTab: 1,
                        initialFilter: 'Pending',
                      ),
                    ),
                  );
                },
              ),
              _ActionTile(
                icon: Icons.assignment_outlined,
                title: 'All Service Jobs',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ServiceRequestsScreen(
                        initialTab: 1,
                        initialFilter: 'All',
                      ),
                    ),
                  );
                },
              ),
              _ActionTile(
                icon: Icons.person_outline_rounded,
                title: 'Public Profile',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ServiceProviderProfileScreen(providerId: uid),
                    ),
                  );
                },
              ),
              _ActionTile(
                icon: Icons.home_repair_service_outlined,
                title: 'My Services',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ProviderMyServicesScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRankCard() {
    return _section(
      title: 'Provider Rank',
      icon: Icons.workspace_premium_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  performance.tier,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const Icon(Icons.verified_rounded, color: AppColors.primary),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _rankMessage(),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  String _rankMessage() {
    switch (performance.tier) {
      case 'Elite Pro':
        return 'Excellent platform history. Keep completion quality, rating and low cancellation strong.';
      case 'Top Pro':
        return 'You are building a strong Griyo reputation. More successful jobs can move you toward Elite Pro.';
      case 'Rising Pro':
        return 'Strong early performance. Keep completing verified Griyo jobs and maintaining customer ratings.';
      case 'Verified Provider':
        return 'Verification is complete. Build your Griyo job history to unlock higher provider ranks.';
      default:
        return 'Complete your profile, verification and first successful Griyo jobs to build your provider rank.';
    }
  }

  Widget _buildSafetyCard() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: AppColors.primary, size: 19),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Only jobs completed through the Griyo request/booking flow should increase verified job count, unlock verified reviews or improve provider rank.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pauseProviderMode(BuildContext context) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Pause Provider Mode?'),
          content: const Text(
            'Your provider profile and active services will be removed from discovery. Your documents, reviews and job history will stay saved. Finish or cancel open requests and withdraw active offers first. After resuming, you can reactivate services from My Services.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              child: const Text('Pause Provider'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    await _runModeAction(
      action: ProviderAccountService.pauseProviderMode,
      successMessage:
          'Provider Mode paused. Your data is saved. Use Resume Provider in Services to return.',
      returnToCustomer: true,
    );
  }

  Widget _buildProviderControls(BuildContext context) {
    return _section(
      title: 'Provider Settings',
      icon: Icons.manage_accounts_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Customer Mode takes you back to browsing and booking services. Your provider account stays on. To stop offering services, pause Provider Mode below.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _returnToCustomer,
              icon: const Icon(Icons.shopping_bag_outlined, size: 18),
              label: const Text('Back to Customer Mode'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pauseProviderMode(context),
              icon: const Icon(Icons.pause_circle_outline, size: 18),
              label: const Text('Pause Provider Mode'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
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
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor ?? AppColors.textDark,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 8.5),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 17, color: AppColors.primary),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
