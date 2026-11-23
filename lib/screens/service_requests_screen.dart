import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../models/service_request.dart';
import '../services/auth_service.dart';
import '../services/provider_account_service.dart';
import '../services/service_request_service.dart';
import '../theme/app_colors.dart';
import 'service_request_details_screen.dart';

class ServiceRequestsScreen extends StatefulWidget {
  const ServiceRequestsScreen({
    super.key,
    this.initialTab = 0,
    this.initialFilter = 'Active',
  });

  final int initialTab;
  final String initialFilter;

  @override
  State<ServiceRequestsScreen> createState() => _ServiceRequestsScreenState();
}

class _ServiceRequestsScreenState extends State<ServiceRequestsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  String _customerFilter = 'Active';
  String _providerFilter = 'Active';

  @override
  void initState() {
    super.initState();
    if (widget.initialTab == 1) {
      _providerFilter = widget.initialFilter;
    } else {
      _customerFilter = widget.initialFilter;
    }

    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1).toInt(),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AuthService.uid == null) {
      return _buildRequests(context, providerEnabled: false);
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProviderAccountService.providerProfileStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Service Requests')),
            body: const Center(
              child: Text(
                'Account options could not be loaded. Please try again.',
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Service Requests')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        return _buildRequests(
          context,
          providerEnabled: ProviderAccountService.hasProviderAccountFrom(
            snapshot.data?.data() ?? const {},
          ),
        );
      },
    );
  }

  Widget _customerRequests() => _RequestList(
    stream: ServiceRequestService.customerRequestsStream(),
    role: _RequestListRole.customer,
    selectedFilter: _customerFilter,
    onFilterChanged: (value) => setState(() => _customerFilter = value),
  );

  Widget _buildRequests(BuildContext context, {required bool providerEnabled}) {
    final uid = AuthService.uid;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textDark,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: .5,
        title: Text(
          context.tr('Service bookings', 'সার্ভিস বুকিং'),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        bottom: !providerEnabled
            ? null
            : TabBar(
                controller: _tabController,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textMuted,
                indicatorColor: AppColors.primary,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
                tabs: [
                  Tab(text: context.tr('As customer', 'গ্রাহক হিসেবে')),
                  Tab(text: context.tr('As provider', 'প্রোভাইডার হিসেবে')),
                ],
              ),
      ),
      body: uid == null || uid.isEmpty
          ? const _SignedOutState()
          : !providerEnabled
          ? _customerRequests()
          : TabBarView(
              controller: _tabController,
              children: [
                _customerRequests(),
                _RequestList(
                  stream: ServiceRequestService.providerRequestsStream(),
                  role: _RequestListRole.provider,
                  selectedFilter: _providerFilter,
                  onFilterChanged: (value) {
                    setState(() {
                      _providerFilter = value;
                    });
                  },
                ),
              ],
            ),
    );
  }
}

enum _RequestListRole { customer, provider }

class _RequestList extends StatelessWidget {
  const _RequestList({
    required this.stream,
    required this.role,
    required this.selectedFilter,
    required this.onFilterChanged,
  });

  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;

  final _RequestListRole role;
  final String selectedFilter;
  final ValueChanged<String> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        if (snapshot.hasError) {
          return const _RequestLoadError();
        }

        final requests = (snapshot.data?.docs ?? const [])
            .map(ServiceRequestRecord.fromDocument)
            .toList();

        requests.sort((a, b) {
          final aDate =
              a.updatedAt ??
              a.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);

          final bDate =
              b.updatedAt ??
              b.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);

          return bDate.compareTo(aDate);
        });

        final filtered = requests
            .where((request) => _matchesFilter(request, selectedFilter))
            .toList();

        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            await Future<void>.delayed(const Duration(milliseconds: 400));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
            children: [
              _RoleIntro(role: role),
              const SizedBox(height: 12),
              _FilterRow(
                selected: selectedFilter,
                onChanged: onFilterChanged,
                requests: requests,
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                _EmptyRequests(role: role, filter: selectedFilter)
              else
                ...filtered.map(
                  (request) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RequestCard(request: request, role: role),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static bool _matchesFilter(ServiceRequestRecord request, String filter) {
    switch (filter) {
      case 'Pending':
        return request.status == ServiceRequestStatus.pending;

      case 'Completed':
        return request.status == ServiceRequestStatus.completed;

      case 'Closed':
        return request.status == ServiceRequestStatus.cancelled ||
            request.status == ServiceRequestStatus.rejected;

      case 'All':
        return true;

      default:
        return request.status.isActive;
    }
  }
}

class _RoleIntro extends StatelessWidget {
  const _RoleIntro({required this.role});

  final _RequestListRole role;

  @override
  Widget build(BuildContext context) {
    final provider = role == _RequestListRole.provider;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              provider
                  ? Icons.work_outline_rounded
                  : Icons.home_repair_service_outlined,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider
                      ? 'Manage customer jobs'
                      : 'Track your service requests',
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  provider
                      ? 'Accept, schedule and complete jobs from one place.'
                      : 'See the provider response, schedule and completion status.',
                  style: const TextStyle(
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

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.selected,
    required this.onChanged,
    required this.requests,
  });

  final String selected;
  final ValueChanged<String> onChanged;
  final List<ServiceRequestRecord> requests;

  static const filters = ['Active', 'Pending', 'Completed', 'Closed', 'All'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final filter = filters[index];

          final count = requests
              .where((request) => _RequestList._matchesFilter(request, filter))
              .length;

          final active = selected == filter;

          return InkWell(
            onTap: () => onChanged(filter),
            borderRadius: BorderRadius.circular(99),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: active ? AppColors.primaryLight : Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: active
                      ? AppColors.primary.withValues(alpha: .28)
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  Text(
                    filter,
                    style: TextStyle(
                      color: active ? AppColors.primary : AppColors.textDark,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.primary
                          : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        color: active ? Colors.white : AppColors.textMuted,
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.role});

  final ServiceRequestRecord request;
  final _RequestListRole role;

  @override
  Widget build(BuildContext context) {
    final uid = AuthService.uid;

    final counterpart = request.counterpartName(uid);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ServiceRequestDetailsScreen(requestId: request.id),
            ),
          );
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ServiceIcon(imageUrl: request.serviceImage),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.serviceTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          role == _RequestListRole.provider
                              ? 'Customer: $counterpart'
                              : 'Provider: $counterpart',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(status: request.status),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      request.location.isEmpty
                          ? 'Location not specified'
                          : request.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _MiniValue(
                      label: request.scheduledAt != null
                          ? 'Scheduled'
                          : 'Preferred',
                      value: _formatDate(
                        request.scheduledAt ?? request.preferredDate,
                      ),
                      icon: Icons.event_outlined,
                    ),
                  ),
                ],
              ),
              if (request.details.isNotEmpty) ...[
                const SizedBox(height: 9),
                Text(
                  request.details,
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
              Row(
                children: [
                  Text(
                    _updatedText(request.updatedAt ?? request.createdAt),
                    style: const TextStyle(
                      color: AppColors.textLight,
                      fontSize: 9,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'View Details',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime? value) {
    if (value == null) {
      return 'Flexible';
    }

    return '${value.day}/${value.month}/${value.year}';
  }

  static String _updatedText(DateTime? date) {
    if (date == null) {
      return 'Recently';
    }

    final difference = DateTime.now().difference(date);

    if (difference.inMinutes < 1) {
      return 'Updated now';
    }

    if (difference.inHours < 1) {
      return 'Updated ${difference.inMinutes}m ago';
    }

    if (difference.inDays < 1) {
      return 'Updated ${difference.inHours}h ago';
    }

    if (difference.inDays < 7) {
      return 'Updated ${difference.inDays}d ago';
    }

    return 'Updated ${date.day}/${date.month}/${date.year}';
  }
}

class _ServiceIcon extends StatelessWidget {
  const _ServiceIcon({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final image = imageUrl?.trim();

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: image == null || image.isEmpty
          ? const Icon(
              Icons.home_repair_service_outlined,
              color: AppColors.primary,
              size: 25,
            )
          : Image.network(
              image,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.home_repair_service_outlined,
                color: AppColors.primary,
                size: 25,
              ),
            ),
    );
  }
}

class _MiniValue extends StatelessWidget {
  const _MiniValue({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 8.5,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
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

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.role, required this.filter});

  final _RequestListRole role;
  final String filter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              role == _RequestListRole.provider
                  ? Icons.inbox_outlined
                  : Icons.home_repair_service_outlined,
              color: AppColors.primary,
              size: 29,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            role == _RequestListRole.provider
                ? 'No $filter requests'
                : 'No $filter service requests',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            role == _RequestListRole.provider
                ? 'Customer requests for your services will appear here.'
                : 'Requests you send to service providers will appear here.',
            textAlign: TextAlign.center,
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
}

class _RequestLoadError extends StatelessWidget {
  const _RequestLoadError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 42,
              color: AppColors.textLight,
            ),
            SizedBox(height: 10),
            Text(
              'Service requests could not be loaded.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedOutState extends StatelessWidget {
  const _SignedOutState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Please sign in to view service requests.',
        style: TextStyle(color: AppColors.textMuted),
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
