import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../data/service_data.dart';
import '../services/auth_service.dart';
import '../models/service_models.dart';
import '../models/provider_mode_state.dart';
import '../models/service_request.dart';
import '../services/provider_account_service.dart';
import '../services/service_request_service.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_ui.dart';
import 'login_screen.dart';
import 'service_needs_screen.dart';
import 'service_category_screen.dart';
import 'service_details_screen.dart';
import 'provider_center_screen.dart';
import 'service_request_details_screen.dart';
import 'service_requests_screen.dart';
import 'notifications_screen.dart';

class ServiceScreen extends StatelessWidget {
  const ServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userContext = ServiceData.demoUserContext;

    final recommendedServices = ServiceData.recommendedServices(userContext);

    final popularServices = _buildPopularServices(
      recommendedServices,
      ServiceData.popularServices,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 108),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _HomeServicesHeader(),

              const SizedBox(height: 20),

              _SectionTitle(
                title: 'Browse by Category',
                action: 'View All',
                onTapAction: () => _showAllServices(context),
              ),

              const SizedBox(height: 10),

              SizedBox(
                height: 146,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ServiceData.categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final category = ServiceData.categories[index];

                    return _CategoryCard(
                      category: category,
                      onTap: () => _openService(context, category),
                    );
                  },
                ),
              ),

              const SizedBox(height: 22),

              _SectionTitle(
                title: 'Popular Services',
                action: 'View All',
                onTapAction: () => _showAllServices(context),
              ),

              const SizedBox(height: 12),

              LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = constraints.maxWidth < 340 ? 3 : 4;

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: popularServices.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.9,
                    ),
                    itemBuilder: (context, index) {
                      final service = popularServices[index];

                      return _PopularServiceCard(
                        service: service,
                        onTap: () {
                          if (service.id == 'more') {
                            _showAllServices(context);
                            return;
                          }

                          _openService(context, service);
                        },
                      );
                    },
                  );
                },
              ),

              const SizedBox(height: 22),

              _SectionTitle(
                title: 'Latest Service Posts',
                action: 'View All',
                onTapAction: () {
                  _showAllLiveServicePosts(context);
                },
              ),

              const SizedBox(height: 12),

              _buildLiveServicePosts(context),

              const SizedBox(height: 20),

              const _QuickActionSection(),

              const SizedBox(height: 20),

              const _TrustBanner(),

              const SizedBox(height: 22),

              _SectionTitle(
                title: 'Active Requests',
                action: 'View All',
                onTapAction: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ServiceRequestsScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 12),

              _buildLiveActiveRequests(context),

              if (recommendedServices.isNotEmpty) ...[
                const SizedBox(height: 22),

                _SectionTitle(
                  title: 'Recommended for You',
                  action: 'See All',
                  onTapAction: () {
                    _showAllRecommendedServices(context);
                  },
                ),

                const SizedBox(height: 12),

                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recommendedServices.take(6).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final service = recommendedServices[index];

                      return _RecommendedServiceCard(
                        service: service,
                        onTap: () => _openService(context, service),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildLiveActiveRequests(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ServiceRequestService.customerRequestsStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 132,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return _ServiceRequestEmptyCard(
            icon: Icons.cloud_off_outlined,
            title: 'Requests load করা যাচ্ছে না',
            subtitle: 'Connection ঠিক হলে আবার চেষ্টা করুন।',
          );
        }

        final requests = (snapshot.data?.docs ?? const [])
            .map(ServiceRequestRecord.fromDocument)
            .where((request) => request.status.isActive)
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

        if (requests.isEmpty) {
          return _ServiceRequestEmptyCard(
            icon: Icons.assignment_outlined,
            title: 'No active service requests',
            subtitle: 'কোনো provider-কে request পাঠালে এখানে status দেখা যাবে।',
            actionLabel: 'My Requests',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ServiceRequestsScreen(),
                ),
              );
            },
          );
        }

        final visible = requests.take(6).toList();

        return SizedBox(
          height: 166,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final request = visible[index];

              return _LiveServiceRequestCard(
                request: request,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ServiceRequestDetailsScreen(requestId: request.id),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  static Widget _buildLiveServicePosts(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('service_posts')
          .orderBy('createdAt', descending: true)
          .limit(8)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 150,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              'Service posts load করা যাচ্ছে না।',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          );
        }

        final docs = (snapshot.data?.docs ?? [])
            .where((doc) => _isActiveServicePost(doc.data()))
            .toList();

        if (docs.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.home_repair_service_outlined,
                  color: AppColors.primary,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'এখনো কোনো active service post নেই।',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          );
        }

        return SizedBox(
          height: 184,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final doc = docs[index];

              return _LiveServicePostCard(
                data: doc.data(),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ServiceDetailsScreen(
                        postId: doc.id,
                        data: doc.data(),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  static bool _isActiveServicePost(Map<String, dynamic> data) {
    final status = (data['status'] ?? 'active').toString().trim().toLowerCase();

    return status == 'active' || status == 'published' || status == 'available';
  }

  static void _showAllLiveServicePosts(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: .82,
          minChildSize: .55,
          maxChildSize: .95,
          expand: false,
          builder: (context, controller) {
            return Container(
              decoration: const BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9DDE5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 18, 20, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Service Posts',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.home_repair_service_outlined,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('service_posts')
                          .orderBy('createdAt', descending: true)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                                ConnectionState.waiting &&
                            !snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return const Center(
                            child: Text(
                              'Service posts load করা যাচ্ছে না।',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          );
                        }

                        final docs = (snapshot.data?.docs ?? [])
                            .where((doc) => _isActiveServicePost(doc.data()))
                            .toList();

                        if (docs.isEmpty) {
                          return const Center(
                            child: Text(
                              'No active service posts yet.',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          );
                        }

                        return ListView.separated(
                          controller: controller,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                          itemCount: docs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final doc = docs[index];

                            return _LiveServicePostListTile(
                              data: doc.data(),
                              onTap: () {
                                Navigator.pop(sheetContext);

                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ServiceDetailsScreen(
                                      postId: doc.id,
                                      data: doc.data(),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static List<ServiceDefinition> _buildPopularServices(
    List<ServiceDefinition> recommended,
    List<ServiceDefinition> all,
  ) {
    final result = <ServiceDefinition>[];

    // User-relevant services come first.
    for (final service in recommended) {
      if (service.id == 'more') continue;

      if (!result.any((item) => item.id == service.id)) {
        result.add(service);
      }

      if (result.length == 11) {
        break;
      }
    }

    // Fill remaining slots from normal popularity list.
    for (final service in all) {
      if (service.id == 'more') continue;

      if (!result.any((item) => item.id == service.id)) {
        result.add(service);
      }

      if (result.length == 11) {
        break;
      }
    }

    // "More" always stays last.
    final more = all.firstWhere((service) => service.id == 'more');

    result.add(more);

    return result;
  }

  static void _openService(BuildContext context, ServiceDefinition service) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServiceCategoryScreen(service: service, location: ''),
      ),
    );
  }

  static void _showAllServices(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.48,
          maxChildSize: 0.92,
          expand: false,
          builder: (context, scrollController) {
            final services = ServiceData.allServices;

            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'All Home Services',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.home_repair_service_outlined,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Choose a service to find trusted providers near you.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: GridView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      itemCount: services.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.9,
                          ),
                      itemBuilder: (context, index) {
                        final service = services[index];

                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            Navigator.of(context).pop();

                            _openService(context, service);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: service.color.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    service.icon,
                                    color: service.color,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  service.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static void _showAllRecommendedServices(BuildContext context) {
    final services = ServiceData.recommendedServices(
      ServiceData.demoUserContext,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.sizeOf(context).height * 0.62,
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
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Recommended for You',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    itemCount: services.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final service = services[index];

                      return ListTile(
                        onTap: () {
                          Navigator.of(context).pop();

                          _openService(context, service);
                        },
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: service.color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(service.icon, color: service.color),
                        ),
                        title: Text(
                          service.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          service.serviceCount,
                          style: const TextStyle(color: AppColors.textMuted),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HomeServicesHeader extends StatelessWidget {
  const _HomeServicesHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Home Services',
                    style: TextStyle(
                      color: AppColors.textDark,
                      fontWeight: FontWeight.w900,
                      fontSize: 25,
                      height: 1.1,
                      letterSpacing: -0.4,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Trusted help for everyday home needs.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            GriyoIconButton(
              icon: Icons.notifications_none_rounded,
              badge: '3',
              tooltip: 'Notifications',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _LocationPill(),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => ServiceScreen._showAllServices(context),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.shadow.withValues(alpha: 0.03),
                          blurRadius: 15,
                          offset: const Offset(0, 6),
                        ),
                      ],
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
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.search_rounded,
                            color: AppColors.primary,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Search AC repair, cleaning, plumbing…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GriyoIconButton(
              icon: Icons.tune_rounded,
              tooltip: 'Service filters',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Advanced service filters are coming next.'),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _LocationPill extends StatelessWidget {
  const _LocationPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.primaryLight),
      ),
      child: const Row(
        children: [
          Icon(Icons.location_on_rounded, size: 17, color: AppColors.primary),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Dhanmondi, Dhaka',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                color: AppColors.textDark,
              ),
            ),
          ),
          Text(
            'Change',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.action,
    required this.onTapAction,
  });

  final String title;
  final String action;
  final VoidCallback onTapAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.textDark,
              fontWeight: FontWeight.w900,
              fontSize: 18,
              letterSpacing: -0.2,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onTapAction,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.arrow_forward_rounded, size: 15),
          label: Text(
            action,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.onTap});

  final ServiceDefinition category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 126,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: category.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(category.icon, color: category.color, size: 28),
            ),
            const Spacer(),
            Text(
              category.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              category.serviceCount,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w500,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PopularServiceCard extends StatelessWidget {
  const _PopularServiceCard({required this.service, required this.onTap});

  final ServiceDefinition service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(service.icon, color: service.color, size: 29),
          ),
          const SizedBox(height: 7),
          Flexible(
            child: Text(
              service.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendedServiceCard extends StatelessWidget {
  const _RecommendedServiceCard({required this.service, required this.onTap});

  final ServiceDefinition service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: service.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(service.icon, color: service.color, size: 21),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                service.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionSection extends StatelessWidget {
  const _QuickActionSection();

  @override
  Widget build(BuildContext context) {
    Future<void> open(_QuickActionType action) async {
      if (!AuthService.isSignedIn) {
        await Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
        if (!context.mounted || !AuthService.isSignedIn) return;
      }

      switch (action) {
        case _QuickActionType.myRequests:
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ServiceNeedsScreen()),
          );
          break;

        case _QuickActionType.incoming:
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ServiceRequestsScreen(
                initialTab: 1,
                initialFilter: 'Pending',
              ),
            ),
          );
          break;

        case _QuickActionType.bookings:
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ServiceRequestsScreen(initialTab: 0),
            ),
          );
          break;

        case _QuickActionType.providerCenter:
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProviderCenterScreen()),
          );
          break;
      }
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProviderAccountService.providerProfileStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Account options could not be loaded. Check your connection and reopen Services.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: LinearProgressIndicator(),
          );
        }
        final account = snapshot.data?.data() ?? const <String, dynamic>{};
        final mode = ProviderModeState.fromMap(account);
        final providerEnabled = mode.enabled;

        final actions = <_QuickActionData>[
          _QuickActionData(
            title: context.tr('My service needs', 'আমার সার্ভিস চাহিদা'),
            icon: Icons.assignment_outlined,
            color: const Color(0xFF18A957),
            action: _QuickActionType.myRequests,
          ),
          if (providerEnabled)
            _QuickActionData(
              title: context.tr('Incoming', 'নতুন অনুরোধ'),
              icon: Icons.inbox_outlined,
              color: const Color(0xFF6A5CFF),
              action: _QuickActionType.incoming,
            ),
          _QuickActionData(
            title: context.tr('Bookings', 'বুকিং'),
            icon: Icons.calendar_month_outlined,
            color: const Color(0xFF2F6FED),
            action: _QuickActionType.bookings,
          ),
          _QuickActionData(
            title: mode.entryLabel,
            icon: providerEnabled
                ? Icons.business_center_outlined
                : Icons.add_business_outlined,
            color: const Color(0xFFFF7A00),
            action: _QuickActionType.providerCenter,
          ),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 290 ? 2 : 3;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: actions.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 82,
              ),
              itemBuilder: (context, index) {
                final action = actions[index];

                return _QuickActionTile(
                  action: action,
                  onTap: () => open(action.action),
                );
              },
            );
          },
        );
      },
    );
  }
}

enum _QuickActionType { myRequests, incoming, bookings, providerCenter }

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({required this.action, required this.onTap});

  final _QuickActionData action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 82,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, color: action.color, size: 23),
            const SizedBox(height: 6),
            Flexible(
              child: Text(
                action.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionData {
  const _QuickActionData({
    required this.title,
    required this.icon,
    required this.color,
    required this.action,
  });

  final String title;
  final IconData icon;
  final Color color;
  final _QuickActionType action;
}

class _LiveServiceRequestCard extends StatelessWidget {
  const _LiveServiceRequestCard({required this.request, required this.onTap});

  final ServiceRequestRecord request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheduled = request.scheduledAt ?? request.preferredDate;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 238,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.home_repair_service_outlined,
                    color: AppColors.primary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 8),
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
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        request.providerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _LiveRequestStatus(status: request.status),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 14,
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
                      fontSize: 9.5,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Free booking', 'ফ্রি বুকিং'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (scheduled != null)
                  Text(
                    '${scheduled.day}/${scheduled.month}',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                const SizedBox(width: 3),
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
    );
  }
}

class _LiveRequestStatus extends StatelessWidget {
  const _LiveRequestStatus({required this.status});

  final ServiceRequestStatus status;

  @override
  Widget build(BuildContext context) {
    Color foreground;
    Color background;

    switch (status) {
      case ServiceRequestStatus.pending:
        foreground = const Color(0xFFB45309);
        background = const Color(0xFFFFF7ED);
        break;
      case ServiceRequestStatus.accepted:
        foreground = AppColors.primary;
        background = AppColors.primaryLight;
        break;
      case ServiceRequestStatus.scheduled:
        foreground = const Color(0xFF2563EB);
        background = const Color(0xFFEFF6FF);
        break;
      case ServiceRequestStatus.inProgress:
        foreground = const Color(0xFF7C3AED);
        background = const Color(0xFFF5F3FF);
        break;
      case ServiceRequestStatus.completionPending:
        foreground = const Color(0xFF0F766E);
        background = const Color(0xFFF0FDFA);
        break;
      case ServiceRequestStatus.completed:
        foreground = AppColors.success;
        background = AppColors.successSoft;
        break;
      case ServiceRequestStatus.rejected:
      case ServiceRequestStatus.cancelled:
        foreground = const Color(0xFFB91C1C);
        background = const Color(0xFFFEF2F2);
        break;
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          context.tr(status.label, status.labelBn),
          style: TextStyle(
            color: foreground,
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _ServiceRequestEmptyCard extends StatelessWidget {
  const _ServiceRequestEmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onTap != null)
            TextButton(
              onPressed: onTap,
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TrustBanner extends StatelessWidget {
  const _TrustBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF2ECFF), Color(0xFFE9F5FF)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_user, color: const Color(0xFF6A5CFF), size: 28),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              context.tr(
                'Check provider profiles and reviews before booking.',
                'বুকিংয়ের আগে প্রোভাইডার প্রোফাইল ও রিভিউ দেখুন।',
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ),
          SizedBox(width: 6),
          Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.textDark),
        ],
      ),
    );
  }
}

class _LiveServicePostCard extends StatelessWidget {
  const _LiveServicePostCard({required this.data, required this.onTap});

  final Map<String, dynamic> data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = (data['title'] ?? 'Home Service').toString();
    final category = (data['category'] ?? 'Service').toString();
    final area = (data['serviceArea'] ?? 'Area not specified').toString();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 248,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.home_repair_service_outlined,
                    color: AppColors.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 13.5,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Spacer(),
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
                    area,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('Free booking', 'ফ্রি বুকিং'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveServicePostListTile extends StatelessWidget {
  const _LiveServicePostListTile({required this.data, required this.onTap});

  final Map<String, dynamic> data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = (data['title'] ?? 'Home Service').toString();
    final category = (data['category'] ?? 'Service').toString();
    final area = (data['serviceArea'] ?? 'Area not specified').toString();
    final provider = (data['providerName'] ?? 'Griyo Provider').toString();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.home_repair_service_rounded,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$provider • $area',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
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
