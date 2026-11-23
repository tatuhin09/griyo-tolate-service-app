import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';

import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/rental_search.dart';
import '../models/tolet_post.dart';
import '../widgets/tolet_card.dart';
import '../widgets/griyo_ui.dart';
import '../theme/app_colors.dart';

import 'search_screen.dart';
import 'home_map_screen.dart';
import 'details_screen.dart';
import 'message_screen.dart';
import 'notifications_screen.dart';
import 'post_type_screen.dart';
import '../services/auth_service.dart';
import '../services/message_service.dart';
import '../services/rental_alerts_service.dart';
import '../services/user_activity_service.dart';
import 'looking_for_details_screen.dart';
import 'service_details_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<String> _bannerImages = [
    'assets/images/photo_6093612390713856452_w.jpg',
    'assets/images/photo_6093612390713856451_w.jpg',
    'assets/images/photo_6093612390713856450_y.jpg',
  ];

  final PageController _bannerController = PageController();
  Timer? _bannerTimer;
  final ValueNotifier<int> _currentBanner = ValueNotifier<int>(0);

  late final _rentalAlertCounts = AuthService.uid == null
      ? null
      : RentalAlertsService.unreadCount(AuthService.uid!);

  late final _unreadChats = MessageService.unreadConversations();

  Widget _buildLookingForStream() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('looking_for_posts')
          .orderBy('createdAt', descending: true)
          .limit(5)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                context.tr(
                  'Could not load home requests.',
                  'Looking For posts load করতে সমস্যা হয়েছে.',
                ),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                context.tr(
                  'No home requests yet.',
                  'এখনো কেউ home request পোস্ট করেনি।',
                ),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data();

              return _lookingForCard(data: data, postId: docs[index].id);
            },
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();

    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!_bannerController.hasClients) return;

      int nextPage = _currentBanner.value + 1;

      if (nextPage >= _bannerImages.length) {
        nextPage = 0;
      }

      _bannerController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    _currentBanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context)),

            SliverToBoxAdapter(child: _buildSearchAndMap(context)),

            SliverToBoxAdapter(child: _buildBannerSection()),

            SliverToBoxAdapter(child: _buildCategories()),

            SliverToBoxAdapter(child: _buildRequestBox()),

            SliverToBoxAdapter(
              child: _buildSectionHeader(
                context.tr('For You', 'আপনার জন্য'),
                onSeeAll: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
              ),
            ),

            _buildUnifiedFeed(limit: 8),

            SliverToBoxAdapter(
              child: _buildSectionHeader(
                context.tr('Properties for Rent', 'ভাড়ার বাসা'),
                onSeeAll: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SearchScreen(
                        initialType: SearchPostType.property,
                      ),
                    ),
                  );
                },
              ),
            ),

            _buildPostsStream(),

            SliverToBoxAdapter(
              child: _buildSectionHeader(
                context.tr('People Looking for a Home', 'যাঁরা বাসা খুঁজছেন'),
                onSeeAll: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SearchScreen(
                        initialType: SearchPostType.lookingFor,
                      ),
                    ),
                  );
                },
              ),
            ),

            _buildLookingForStream(),

            SliverToBoxAdapter(
              child: _buildSectionHeader(
                context.tr('Home Services', 'বাসার সেবা'),
                onSeeAll: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SearchScreen(
                        initialType: SearchPostType.service,
                      ),
                    ),
                  );
                },
              ),
            ),

            _buildServiceStream(),

            SliverToBoxAdapter(
              child: _buildSectionHeader(
                context.tr('Recommended for You', 'আপনার জন্য সুপারিশ'),
                onSeeAll: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
              ),
            ),

            _buildRecommendedFeed(limit: 6),

            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          const GriyoBrandMark(size: 44),
          const Spacer(),
          StreamBuilder<int>(
            stream: _rentalAlertCounts,
            builder: (context, snapshot) {
              final unread = snapshot.data ?? 0;
              return GriyoIconButton(
                icon: Icons.notifications_none_rounded,
                badge: unread == 0
                    ? null
                    : unread >= 100
                    ? '99+'
                    : '$unread',
                tooltip: context.tr('Notifications', 'নোটিফিকেশন'),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          StreamBuilder<int>(
            stream: _unreadChats,
            builder: (context, snapshot) {
              final unread = snapshot.data ?? 0;
              return GriyoIconButton(
                icon: Icons.chat_bubble_outline_rounded,
                badge: unread == 0
                    ? null
                    : unread > 99
                    ? '99+'
                    : '$unread',
                tooltip: context.tr('Messages', 'মেসেজ'),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const MessageScreen()),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndMap(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(17),
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(color: AppColors.border),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.shadow.withValues(alpha: 0.035),
                        blurRadius: 18,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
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
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          context.tr(
                            'Search area, property or service',
                            'এলাকা, বাসা বা সেবা খুঁজুন',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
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
          const SizedBox(width: 9),
          Tooltip(
            message: context.tr('Open map', 'ম্যাপ খুলুন'),
            child: Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(17),
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HomeMapScreen()),
                  );
                },
                child: Container(
                  height: 56,
                  width: 56,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.map_outlined,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBannerSection() {
    return Column(
      children: [
        SizedBox(
          height: 188,
          child: PageView.builder(
            controller: _bannerController,
            itemCount: _bannerImages.length,
            onPageChanged: (index) => _currentBanner.value = index,
            itemBuilder: (context, index) {
              return Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.shadow.withValues(alpha: 0.10),
                      blurRadius: 22,
                      offset: const Offset(0, 9),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      _bannerImages[index],
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) {
                        return Container(
                          color: AppColors.primaryLight,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.home_work_outlined,
                            size: 46,
                            color: AppColors.primary,
                          ),
                        );
                      },
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xB8000000)],
                          stops: [0.35, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 17,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(
                              'Find a place that feels right',
                              'পছন্দের এলাকায় বাসা খুঁজুন',
                            ),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.25,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            context.tr(
                              'Explore rentals in your preferred area.',
                              'পছন্দের এলাকার ভাড়ার পোস্ট দেখুন।',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFECEAF3),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 11),
        ValueListenableBuilder<int>(
          valueListenable: _currentBanner,
          builder: (context, currentBanner, child) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_bannerImages.length, (index) {
                final isActive = currentBanner == index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 5,
                  width: isActive ? 22 : 6,
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.primary
                        : AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(10),
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCategories() {
    final categories = [
      (Icons.grid_view_rounded, null, context.tr('All', 'সব')),
      (Icons.home_outlined, RentalType.house, context.tr('House', 'বাড়ি')),
      (Icons.apartment_rounded, RentalType.flat, context.tr('Flat', 'ফ্ল্যাট')),
      (Icons.bed_outlined, RentalType.room, context.tr('Room', 'রুম')),
      (
        Icons.business_outlined,
        RentalType.office,
        context.tr('Office', 'অফিস'),
      ),
    ];

    return SizedBox(
      height: 96,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 9),
        itemBuilder: (context, index) {
          final (icon, type, label) = categories[index];
          final primary = type == null;
          return Material(
            color: primary ? AppColors.primaryLight : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SearchScreen(
                    initialRentalFilters: RentalSearchFilters(types: {?type}),
                    initialType: SearchPostType.property,
                  ),
                ),
              ),
              child: SizedBox(
                width: 72,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: AppColors.primaryDark, size: 22),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestBox() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primarySoft, AppColors.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primaryLight),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.travel_explore_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Looking for a home?', 'বাসা খুঁজছেন?'),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    color: AppColors.textDark,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  context.tr(
                    'Post what you need and let owners reach you.',
                    'আপনার চাহিদা পোস্ট করুন। মালিকেরা যোগাযোগ করতে পারবেন।',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.35,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LookingForPostScreen()),
              );
            },
            style: FilledButton.styleFrom(
              minimumSize: const Size(70, 40),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              context.tr('Post need', 'পোস্ট দিন'),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, {VoidCallback? onSeeAll}) {
    return GriyoSectionHeader(
      title: title,
      onAction: onSeeAll,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
    );
  }

  Widget _buildPostsStream() {
    return StreamBuilder<List<PropertyRecord>>(
      stream: PropertyRepositories.current.watchAll(newestFirst: true),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                context.tr(
                  'Could not load rental listings.',
                  'Properties load করতে সমস্যা হয়েছে.',
                ),
                style: TextStyle(color: Colors.red.shade600, fontSize: 12),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }

        final docs = (snapshot.data ?? const <PropertyRecord>[])
            .where((record) => _isActive(record.data))
            .toList();

        if (docs.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: Center(
                child: Text(
                  context.tr('No listings yet.', 'এখনো কোনো পোস্ট নেই'),
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            ),
          );
        }

        final posts = docs.map((doc) => doc.toPost()).toList();

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: posts.length,
            itemBuilder: (context, index) {
              final post = posts[index];
              final record = docs[index];
              final data = record.data;

              return ToLetCard(
                post: post,
                onTap: () {
                  UserActivityService.recordPostView(
                    postId: record.id,
                    postType: 'property',
                    title: data['title']?.toString(),
                    category:
                        (data['propertyType'] ??
                                (data['propertyDetails'] is Map
                                    ? (data['propertyDetails']
                                          as Map)['propertyType']
                                    : null))
                            ?.toString(),
                    location: post.location,
                  );

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DetailsScreen(post: post),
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

  bool _isActive(Map<String, dynamic> data) {
    final status = (data['status'] ?? 'active').toString().toLowerCase();
    return status == 'active' || status.isEmpty;
  }

  DateTime _dateFrom(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Widget _buildUnifiedFeed({required int limit}) {
    return StreamBuilder<List<PropertyRecord>>(
      stream: PropertyRepositories.current.watchAll(
        limit: 20,
        newestFirst: true,
      ),
      builder: (context, propertySnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('looking_for_posts')
              .orderBy('createdAt', descending: true)
              .limit(20)
              .snapshots(),
          builder: (context, lookingSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('service_posts')
                  .orderBy('createdAt', descending: true)
                  .limit(20)
                  .snapshots(),
              builder: (context, serviceSnapshot) {
                final waiting =
                    propertySnapshot.connectionState ==
                        ConnectionState.waiting ||
                    lookingSnapshot.connectionState ==
                        ConnectionState.waiting ||
                    serviceSnapshot.connectionState == ConnectionState.waiting;

                if (waiting &&
                    !propertySnapshot.hasData &&
                    !lookingSnapshot.hasData &&
                    !serviceSnapshot.hasData) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }

                final items = <_HomeFeedItem>[];

                for (final doc
                    in propertySnapshot.data ?? const <PropertyRecord>[]) {
                  final data = doc.data;
                  if (!_isActive(data)) continue;
                  items.add(
                    _HomeFeedItem(
                      type: _HomeFeedType.property,
                      id: doc.id,
                      data: data,
                      createdAt: _dateFrom(data['createdAt']),
                    ),
                  );
                }

                for (final doc in lookingSnapshot.data?.docs ?? const []) {
                  final data = doc.data();
                  if (!_isActive(data)) continue;
                  items.add(
                    _HomeFeedItem(
                      type: _HomeFeedType.lookingFor,
                      id: doc.id,
                      data: data,
                      createdAt: _dateFrom(data['createdAt']),
                    ),
                  );
                }

                for (final doc in serviceSnapshot.data?.docs ?? const []) {
                  final data = doc.data();
                  if (!_isActive(data)) continue;
                  items.add(
                    _HomeFeedItem(
                      type: _HomeFeedType.service,
                      id: doc.id,
                      data: data,
                      createdAt: _dateFrom(data['createdAt']),
                    ),
                  );
                }

                items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                final visible = items.take(limit).toList();

                if (visible.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Text(
                        context.tr(
                          'No active posts yet.',
                          'এখনো কোনো active post নেই।',
                        ),
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final item = visible[index];

                      if (item.type == _HomeFeedType.property) {
                        try {
                          final post = ToLetPost.fromMap(item.id, item.data);
                          return ToLetCard(
                            post: post,
                            onTap: () {
                              UserActivityService.recordPostView(
                                postId: item.id,
                                postType: 'property',
                                title: item.data['title']?.toString(),
                                category: item.data['propertyType']?.toString(),
                                location: _extractFeedLocation(item),
                              );

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DetailsScreen(post: post),
                                ),
                              );
                            },
                          );
                        } catch (_) {
                          return const SizedBox.shrink();
                        }
                      }

                      if (item.type == _HomeFeedType.lookingFor) {
                        return _lookingForCard(
                          data: item.data,
                          postId: item.id,
                        );
                      }

                      return _serviceCard(data: item.data, postId: item.id);
                    },
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildRecommendedFeed({required int limit}) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: UserActivityService.recentActivityStream(limit: 50),
      builder: (context, activitySnapshot) {
        final activities =
            activitySnapshot.data?.docs.map((doc) => doc.data()).toList() ?? [];

        return StreamBuilder<List<PropertyRecord>>(
          stream: PropertyRepositories.current.watchAll(
            limit: 30,
            newestFirst: true,
          ),
          builder: (context, propertySnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('looking_for_posts')
                  .orderBy('createdAt', descending: true)
                  .limit(30)
                  .snapshots(),
              builder: (context, lookingSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('service_posts')
                      .orderBy('createdAt', descending: true)
                      .limit(30)
                      .snapshots(),
                  builder: (context, serviceSnapshot) {
                    final waiting =
                        propertySnapshot.connectionState ==
                            ConnectionState.waiting ||
                        lookingSnapshot.connectionState ==
                            ConnectionState.waiting ||
                        serviceSnapshot.connectionState ==
                            ConnectionState.waiting;

                    if (waiting &&
                        !propertySnapshot.hasData &&
                        !lookingSnapshot.hasData &&
                        !serviceSnapshot.hasData) {
                      return const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }

                    final items = <_HomeFeedItem>[];

                    for (final doc
                        in propertySnapshot.data ?? const <PropertyRecord>[]) {
                      final data = doc.data;

                      if (!_isActive(data)) continue;

                      items.add(
                        _HomeFeedItem(
                          type: _HomeFeedType.property,
                          id: doc.id,
                          data: data,
                          createdAt: _dateFrom(data['createdAt']),
                        ),
                      );
                    }

                    for (final doc in lookingSnapshot.data?.docs ?? const []) {
                      final data = doc.data();

                      if (!_isActive(data)) continue;

                      items.add(
                        _HomeFeedItem(
                          type: _HomeFeedType.lookingFor,
                          id: doc.id,
                          data: data,
                          createdAt: _dateFrom(data['createdAt']),
                        ),
                      );
                    }

                    for (final doc in serviceSnapshot.data?.docs ?? const []) {
                      final data = doc.data();

                      if (!_isActive(data)) continue;

                      items.add(
                        _HomeFeedItem(
                          type: _HomeFeedType.service,
                          id: doc.id,
                          data: data,
                          createdAt: _dateFrom(data['createdAt']),
                        ),
                      );
                    }

                    if (items.isEmpty) {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: Text(
                            context.tr(
                              'No recommendations yet.',
                              'এখনো recommendation দেখানোর মতো post নেই।',
                            ),
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      );
                    }

                    if (activities.isEmpty) {
                      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                      return _buildHomeFeedItems(items.take(limit).toList());
                    }

                    final categoryWeights = <String, int>{};
                    final locationWeights = <String, int>{};
                    final typeWeights = <String, int>{};
                    final searchWords = <String, int>{};

                    for (final activity in activities) {
                      final activityType = (activity['type'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase();

                      final postType = (activity['postType'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase();

                      final category = (activity['category'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase();

                      final location = (activity['location'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase();

                      final query = (activity['query'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase();

                      final weight = activityType == 'view'
                          ? 3
                          : activityType == 'category'
                          ? 2
                          : 1;

                      if (postType.isNotEmpty && postType != 'all') {
                        typeWeights[postType] =
                            (typeWeights[postType] ?? 0) + weight;
                      }

                      if (category.isNotEmpty) {
                        categoryWeights[category] =
                            (categoryWeights[category] ?? 0) + weight;
                      }

                      if (location.isNotEmpty) {
                        locationWeights[location] =
                            (locationWeights[location] ?? 0) + weight;
                      }

                      if (query.isNotEmpty) {
                        for (final word in query.split(RegExp(r'\s+'))) {
                          if (word.length < 2) continue;

                          searchWords[word] = (searchWords[word] ?? 0) + 1;
                        }
                      }
                    }

                    final scored = items.map((item) {
                      return (
                        item: item,
                        score: _recommendationScore(
                          item: item,
                          typeWeights: typeWeights,
                          categoryWeights: categoryWeights,
                          locationWeights: locationWeights,
                          searchWords: searchWords,
                        ),
                      );
                    }).toList();

                    scored.sort((a, b) {
                      final scoreCompare = b.score.compareTo(a.score);

                      if (scoreCompare != 0) {
                        return scoreCompare;
                      }

                      return b.item.createdAt.compareTo(a.item.createdAt);
                    });

                    final visible = scored
                        .take(limit)
                        .map((result) => result.item)
                        .toList();

                    return _buildHomeFeedItems(visible);
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  double _recommendationScore({
    required _HomeFeedItem item,
    required Map<String, int> typeWeights,
    required Map<String, int> categoryWeights,
    required Map<String, int> locationWeights,
    required Map<String, int> searchWords,
  }) {
    double score = 0;

    final data = item.data;

    final postType = switch (item.type) {
      _HomeFeedType.property => 'property',
      _HomeFeedType.lookingFor => 'looking_for',
      _HomeFeedType.service => 'service',
    };

    score += (typeWeights[postType] ?? 0) * 8;

    String category = '';

    if (item.type == _HomeFeedType.property) {
      category = (data['propertyType'] ?? '').toString();
    } else if (item.type == _HomeFeedType.lookingFor) {
      category = (data['propertyType'] ?? data['lookingFor'] ?? '').toString();
    } else {
      category = (data['category'] ?? '').toString();
    }

    final normalizedCategory = category.trim().toLowerCase();

    if (normalizedCategory.isNotEmpty) {
      for (final entry in categoryWeights.entries) {
        if (normalizedCategory.contains(entry.key) ||
            entry.key.contains(normalizedCategory)) {
          score += entry.value * 12;
        }
      }
    }

    final location = _extractFeedLocation(item).trim().toLowerCase();

    if (location.isNotEmpty) {
      for (final entry in locationWeights.entries) {
        if (location.contains(entry.key) || entry.key.contains(location)) {
          score += entry.value * 15;
        }
      }
    }

    final searchable = _feedSearchText(item);

    for (final entry in searchWords.entries) {
      if (searchable.contains(entry.key)) {
        score += entry.value * 6;
      }
    }

    final age = DateTime.now().difference(item.createdAt).inDays;

    if (age <= 1) {
      score += 12;
    } else if (age <= 3) {
      score += 9;
    } else if (age <= 7) {
      score += 6;
    } else if (age <= 14) {
      score += 3;
    }

    return score;
  }

  String _extractFeedLocation(_HomeFeedItem item) {
    final data = item.data;

    if (item.type == _HomeFeedType.service) {
      return (data['serviceArea'] ?? '').toString();
    }

    final location = data['location'];

    if (location is String) {
      return location;
    }

    if (location is Map) {
      final area = location['area']?.toString() ?? '';
      final district = location['district']?.toString() ?? '';
      final address = location['address']?.toString() ?? '';

      return '$area $district $address'.trim();
    }

    return '';
  }

  String _feedSearchText(_HomeFeedItem item) {
    final data = item.data;

    final values = <dynamic>[
      data['title'],
      data['description'],
      data['propertyType'],
      data['lookingFor'],
      data['category'],
      data['serviceArea'],
      _extractFeedLocation(item),
    ];

    final features = data['features'];

    if (features is Iterable) {
      values.add(features.join(' '));
    }

    return values
        .where((value) => value != null)
        .map((value) => value.toString().toLowerCase())
        .join(' ');
  }

  Widget _buildHomeFeedItems(List<_HomeFeedItem> items) {
    if (items.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];

          if (item.type == _HomeFeedType.property) {
            try {
              final post = ToLetPost.fromMap(item.id, item.data);

              return ToLetCard(
                post: post,
                onTap: () {
                  UserActivityService.recordPostView(
                    postId: item.id,
                    postType: 'property',
                    title: item.data['title']?.toString(),
                    category: item.data['propertyType']?.toString(),
                    location: _extractFeedLocation(item),
                  );

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DetailsScreen(post: post),
                    ),
                  );
                },
              );
            } catch (_) {
              return const SizedBox.shrink();
            }
          }

          if (item.type == _HomeFeedType.lookingFor) {
            return _lookingForCard(data: item.data, postId: item.id);
          }

          return _serviceCard(data: item.data, postId: item.id);
        },
      ),
    );
  }

  Widget _buildServiceStream() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('service_posts')
          .orderBy('createdAt', descending: true)
          .limit(5)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                context.tr(
                  'Could not load service posts.',
                  'Service posts load করতে সমস্যা হয়েছে।',
                ),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }

        final docs = (snapshot.data?.docs ?? [])
            .where((doc) => _isActive(doc.data()))
            .toList();

        if (docs.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                context.tr(
                  'No active service posts yet.',
                  'এখনো কোনো active service post নেই।',
                ),
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              return _serviceCard(data: doc.data(), postId: doc.id);
            },
          ),
        );
      },
    );
  }

  Widget _lookingForCard({
    required Map<String, dynamic> data,
    required String postId,
  }) {
    final title =
        (data['title'] ?? context.tr('Looking for a home', 'বাসা খুঁজছি'))
            .toString();
    final location =
        (data['location'] ??
                context.tr('Location not specified', 'এলাকা দেওয়া হয়নি'))
            .toString();
    final propertyType = (data['lookingFor'] ?? data['propertyType'] ?? 'Home')
        .toString();
    final minBudget = (data['minBudget'] ?? '').toString();
    final maxBudget = (data['maxBudget'] ?? '').toString();
    final description = (data['description'] ?? '').toString();

    String budget = context.tr('Budget not specified', 'বাজেট দেওয়া হয়নি');
    if (minBudget.isNotEmpty && maxBudget.isNotEmpty) {
      budget = '৳$minBudget - ৳$maxBudget';
    } else if (minBudget.isNotEmpty) {
      budget = context.tr('From ৳$minBudget', '৳$minBudget থেকে');
    } else if (maxBudget.isNotEmpty) {
      budget = context.tr('Up to ৳$maxBudget', '৳$maxBudget পর্যন্ত');
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  LookingForDetailsScreen(postId: postId, data: data),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F7F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.manage_search_rounded,
                      color: AppColors.success,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('LOOKING FOR', 'বাসা খুঁজছি'),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.success,
                            letterSpacing: .5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        propertyType,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      budget,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ],
              ),
              if (description.trim().isNotEmpty) ...[
                const SizedBox(height: 9),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _serviceCard({
    required Map<String, dynamic> data,
    required String postId,
  }) {
    final title = (data['title'] ?? context.tr('Home Service', 'বাসার সেবা'))
        .toString();
    final category = (data['category'] ?? 'Service').toString();
    final area =
        (data['serviceArea'] ??
                context.tr(
                  'Service area not specified',
                  'সেবার এলাকা দেওয়া হয়নি',
                ))
            .toString();
    final description = (data['description'] ?? '').toString();
    final bookingLabel = context.tr('Free booking', 'ফ্রি বুকিং');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceDetailsScreen(postId: postId, data: data),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('HOME SERVICE', 'বাসার সেবা'),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                            letterSpacing: .5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      area,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      bookingLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ],
              ),
              if (description.trim().isNotEmpty) ...[
                const SizedBox(height: 9),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _HomeFeedType { property, lookingFor, service }

class _HomeFeedItem {
  final _HomeFeedType type;
  final String id;
  final Map<String, dynamic> data;
  final DateTime createdAt;

  const _HomeFeedItem({
    required this.type,
    required this.id,
    required this.data,
    required this.createdAt,
  });
}
