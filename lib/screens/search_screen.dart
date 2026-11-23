import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';

import '../core/property/property_record.dart';
import '../core/property/rental_search.dart';
import '../core/property/property_repositories.dart';
import '../models/tolet_post.dart';
import '../theme/app_colors.dart';
import '../widgets/rental_filter_sheet.dart';
import '../widgets/tolet_card.dart';
import 'details_screen.dart';
import 'home_map_screen.dart';
import '../services/user_activity_service.dart';
import 'looking_for_details_screen.dart';
import 'service_details_screen.dart';

enum SearchPostType { all, property, lookingFor, service }

class SearchScreen extends StatefulWidget {
  final String initialQuery;
  final SearchPostType initialType;
  final RentalSearchFilters initialRentalFilters;
  final bool returnFiltersToMap;

  const SearchScreen({
    super.key,
    this.initialQuery = '',
    this.initialType = SearchPostType.all,
    this.initialRentalFilters = const RentalSearchFilters(),
    this.returnFiltersToMap = false,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  late RentalSearchFilters _rentalFilters;
  late SearchPostType _selectedType;
  late final _properties = PropertyRepositories.current.watchAll();
  late final _homeRequests = FirebaseFirestore.instance
      .collection('looking_for_posts')
      .snapshots();
  late final _services = FirebaseFirestore.instance
      .collection('service_posts')
      .snapshots();

  String get _searchQuery => _rentalFilters.query;
  bool get _showsRentals =>
      _selectedType == SearchPostType.all ||
      _selectedType == SearchPostType.property;
  bool get _showsHomeRequests =>
      _selectedType == SearchPostType.all ||
      _selectedType == SearchPostType.lookingFor;
  bool get _showsServices =>
      _selectedType == SearchPostType.all ||
      _selectedType == SearchPostType.service;

  @override
  void initState() {
    super.initState();
    _rentalFilters = widget.initialQuery.isEmpty
        ? widget.initialRentalFilters
        : widget.initialRentalFilters.withQuery(widget.initialQuery);
    _searchController.text = _searchQuery;
    _selectedType = widget.initialType;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildTypeTabs(),
          if (_showsRentals) _buildRentalActions(),
          Expanded(child: _buildUnifiedResults()),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      toolbarHeight: 72,
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leadingWidth: 50,
      leading: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: IconButton.filledTonal(
          tooltip: context.tr('Back', 'ফিরে যান'),
          onPressed: () => Navigator.pop(context),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textDark,
            side: const BorderSide(color: AppColors.border),
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
        ),
      ),
      titleSpacing: 8,
      title: Container(
        height: 50,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow.withValues(alpha: 0.035),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          autofocus: false,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: context.tr(
              'Search homes, needs or services',
              'বাসা, চাহিদা বা সেবা খুঁজুন',
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 21,
              color: AppColors.primary,
            ),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: context.tr('Clear', 'মুছুন'),
                    onPressed: () {
                      _searchController.clear();
                      setState(
                        () => _rentalFilters = _rentalFilters.withQuery(''),
                      );
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
          ),
          onChanged: (value) {
            setState(() => _rentalFilters = _rentalFilters.withQuery(value));
          },
          onSubmitted: (value) {
            final query = value.trim();
            if (query.isEmpty) return;
            UserActivityService.recordSearch(
              query,
              postType: _selectedType.name,
            );
          },
        ),
      ),
    );
  }

  Widget _buildRentalActions() {
    final count = _rentalFilters.filterCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showFilters,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    count > 0
                        ? context.tr('Filters ($count)', 'ফিল্টার ($count)')
                        : context.tr('Rental filters', 'ভাড়ার ফিল্টার'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _openMap,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(context.tr('Map', 'ম্যাপ')),
              ),
            ],
          ),
          if (count > 0)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final label in [
                    if (_rentalFilters.area.isNotEmpty) _rentalFilters.area,
                    if (_rentalFilters.hasBudget)
                      rentalBudgetLabel(context, _rentalFilters),
                    for (final type in _rentalFilters.types)
                      type.label(context),
                    for (final tenant in _rentalFilters.tenants)
                      tenant.label(context),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Chip(
                        label: Text(label),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AppColors.primarySoft,
                      ),
                    ),
                  TextButton(
                    onPressed: _resetRentalFilters,
                    child: Text(context.tr('Clear filters', 'ফিল্টার মুছুন')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _resetRentalFilters() => setState(() {
    _rentalFilters = RentalSearchFilters(query: _searchQuery);
  });

  Future<void> _openMap() async {
    FocusScope.of(context).unfocus();
    if (widget.returnFiltersToMap) {
      Navigator.pop(context, _rentalFilters);
      return;
    }
    final filters = await Navigator.push<RentalSearchFilters>(
      context,
      MaterialPageRoute(
        builder: (_) => HomeMapScreen(
          initialFilters: _rentalFilters,
          returnFiltersToSearch: true,
        ),
      ),
    );
    if (mounted && filters != null) {
      setState(() {
        _rentalFilters = filters;
        _searchController.text = filters.query;
        _selectedType = SearchPostType.property;
      });
    }
  }

  Widget _buildTypeTabs() {
    final items = <(SearchPostType, String, IconData)>[
      (SearchPostType.all, context.tr('All', 'সব'), Icons.grid_view_rounded),
      (
        SearchPostType.property,
        context.tr('Rentals', 'ভাড়া'),
        Icons.home_outlined,
      ),
      (
        SearchPostType.lookingFor,
        context.tr('Looking For', 'বাসা খুঁজছি'),
        Icons.travel_explore_rounded,
      ),
      (
        SearchPostType.service,
        context.tr('Services', 'সেবা'),
        Icons.home_repair_service_outlined,
      ),
    ];

    return Container(
      height: 58,
      color: AppColors.background,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 7, 16, 9),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = items[index];
          final selected = _selectedType == item.$1;

          return ChoiceChip(
            selected: selected,
            onSelected: (_) => setState(() => _selectedType = item.$1),
            avatar: Icon(
              item.$3,
              size: 16,
              color: selected ? Colors.white : AppColors.textMuted,
            ),
            label: Text(item.$2),
            labelStyle: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : AppColors.textBody,
            ),
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.surface,
            side: BorderSide(
              color: selected ? AppColors.primary : AppColors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          );
        },
      ),
    );
  }

  Widget _buildUnifiedResults() {
    return StreamBuilder<List<PropertyRecord>>(
      stream: _showsRentals ? _properties : null,
      builder: (context, propertySnapshot) {
        if (_showsRentals && propertySnapshot.hasError) {
          return _errorState(
            context.tr('Could not load rentals.', 'ভাড়ার পোস্ট লোড করা যায়নি।'),
          );
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _showsHomeRequests ? _homeRequests : null,
          builder: (context, lookingSnapshot) {
            if (_showsHomeRequests && lookingSnapshot.hasError) {
              return _errorState(
                context.tr(
                  'Could not load home requests.',
                  'বাসা খোঁজার পোস্ট লোড করা যায়নি।',
                ),
              );
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _showsServices ? _services : null,
              builder: (context, serviceSnapshot) {
                if (_showsServices && serviceSnapshot.hasError) {
                  return _errorState(
                    context.tr(
                      'Could not load services.',
                      'সেবার পোস্ট লোড করা যায়নি।',
                    ),
                  );
                }

                final loading =
                    propertySnapshot.connectionState ==
                        ConnectionState.waiting ||
                    lookingSnapshot.connectionState ==
                        ConnectionState.waiting ||
                    serviceSnapshot.connectionState == ConnectionState.waiting;

                if (loading) {
                  return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  );
                }

                final results = <_SearchResult>[];

                if (_showsRentals) {
                  for (final post in _rentalFilters.matchingListings(
                    propertySnapshot.data ?? const <PropertyRecord>[],
                  )) {
                    results.add(
                      _SearchResult(
                        id: post.id,
                        type: SearchPostType.property,
                        data: const {},
                        createdAt: _timestamp(post.createdAt),
                        listing: post,
                      ),
                    );
                  }
                }

                if (_showsHomeRequests) {
                  for (final doc in lookingSnapshot.data?.docs ?? []) {
                    final data = doc.data();

                    if (!_isActive(data)) continue;
                    if (!_matchesLookingFor(data)) continue;

                    results.add(
                      _SearchResult(
                        id: doc.id,
                        type: SearchPostType.lookingFor,
                        data: data,
                        createdAt: _timestamp(data['createdAt']),
                      ),
                    );
                  }
                }

                if (_showsServices) {
                  for (final doc in serviceSnapshot.data?.docs ?? []) {
                    final data = doc.data();

                    if (!_isActive(data)) continue;
                    if (!_matchesService(data)) continue;

                    results.add(
                      _SearchResult(
                        id: doc.id,
                        type: SearchPostType.service,
                        data: data,
                        createdAt: _timestamp(data['createdAt']),
                      ),
                    );
                  }
                }

                results.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                if (results.isEmpty) {
                  return _emptyState();
                }

                return ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                  itemCount: results.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _resultsHeader(results.length);
                    }

                    final result = results[index - 1];

                    switch (result.type) {
                      case SearchPostType.property:
                        return _buildPropertyResult(result);

                      case SearchPostType.lookingFor:
                        return _buildLookingForResult(result);

                      case SearchPostType.service:
                        return _buildServiceResult(result);

                      case SearchPostType.all:
                        return const SizedBox.shrink();
                    }
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  bool _isActive(Map<String, dynamic> data) {
    final status = (data['status'] ?? 'active').toString().trim().toLowerCase();

    return status == 'active' || status == 'published' || status == 'available';
  }

  bool _matchesLookingFor(Map<String, dynamic> data) {
    if (_searchQuery.isEmpty) return true;

    final features = data['features'];
    final featureText = features is Iterable
        ? features.join(' ')
        : features?.toString() ?? '';

    final searchText = [
      data['title'],
      data['description'],
      data['location'],
      data['propertyType'],
      data['lookingFor'],
      data['furnishing'],
      data['preferredTenant'],
      featureText,
    ].whereType<Object>().map((e) => e.toString().toLowerCase()).join(' ');

    return _matchesWords(searchText);
  }

  bool _matchesService(Map<String, dynamic> data) {
    if (_searchQuery.isEmpty) return true;

    final searchText = [
      data['title'],
      data['description'],
      data['category'],
      data['serviceArea'],
      data['providerName'],
      _nestedValue(data['pricing'], 'type'),
      _nestedValue(data['pricing'], 'price'),
    ].whereType<Object>().map((e) => e.toString().toLowerCase()).join(' ');

    return _matchesWords(searchText);
  }

  bool _matchesWords(String searchText) {
    final words = _searchQuery
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);

    return words.every(searchText.contains);
  }

  Object? _nestedValue(dynamic value, String key) {
    if (value is Map<String, dynamic>) {
      return value[key];
    }

    if (value is Map) {
      return value[key];
    }

    return null;
  }

  DateTime _timestamp(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Widget _resultsHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.tr('$count results', '$count টি ফলাফল'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.tr('Newest first', 'নতুন আগে'),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertyResult(_SearchResult result) {
    final post = result.listing!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ToLetCard(
        post: post,
        onTap: () {
          UserActivityService.recordPostView(
            postId: post.id,
            postType: 'property',
            title: post.title,
            category: post.category,
            location: post.location,
          );
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => DetailsScreen(post: post)),
          );
        },
      ),
    );
  }

  Widget _buildLookingForResult(_SearchResult result) {
    final data = result.data;

    final title = (data['title'] ?? 'Looking for a home').toString();

    final location = (data['location'] ?? 'Location not specified').toString();

    final type = (data['propertyType'] ?? data['lookingFor'] ?? 'Home')
        .toString();

    final minBudget = (data['minBudget'] ?? '').toString();
    final maxBudget = (data['maxBudget'] ?? '').toString();

    String budget = 'Budget not specified';

    if (minBudget.isNotEmpty && maxBudget.isNotEmpty) {
      budget = '৳$minBudget – ৳$maxBudget';
    } else if (maxBudget.isNotEmpty) {
      budget = 'Up to ৳$maxBudget';
    } else if (minBudget.isNotEmpty) {
      budget = 'From ৳$minBudget';
    }

    return _searchCard(
      icon: Icons.manage_search_rounded,
      iconBackground: const Color(0xFFEAF8F0),
      iconColor: AppColors.success,
      badge: 'LOOKING FOR',
      badgeBackground: AppColors.successSoft,
      badgeColor: AppColors.success,
      title: title,
      subtitle: location,
      meta1: type,
      meta2: budget,
      onTap: () => _showLookingForDetails(result),
    );
  }

  Widget _buildServiceResult(_SearchResult result) {
    final data = result.data;

    final title = (data['title'] ?? 'Home Service').toString();

    final area = (data['serviceArea'] ?? 'Service area not specified')
        .toString();

    final category = (data['category'] ?? 'Service').toString();

    return _searchCard(
      icon: Icons.home_repair_service_rounded,
      iconBackground: AppColors.primaryLight,
      iconColor: AppColors.primary,
      badge: 'SERVICE',
      badgeBackground: AppColors.primaryLight,
      badgeColor: AppColors.primary,
      title: title,
      subtitle: area,
      meta1: category,
      meta2: context.tr('Free booking', 'ফ্রি বুকিং'),
      onTap: () => _showServiceDetails(result),
    );
  }

  Widget _searchCard({
    required IconData icon,
    required Color iconBackground,
    required Color iconColor,
    required String badge,
    required Color badgeBackground,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required String meta1,
    required String meta2,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 23, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBackground,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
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
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              meta1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              meta2,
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
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                size: 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('No results found', 'কোনো ফল পাওয়া যায়নি'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Try another location, property type, service or keyword.',
                'অন্য এলাকা, পোস্টের ধরন বা শব্দ দিয়ে খুঁজুন।',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
            if (_searchQuery.isNotEmpty) ...[
              const SizedBox(height: 14),
              TextButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _rentalFilters = _rentalFilters.withQuery('');
                  });
                },
                child: Text(context.tr('Clear search', 'খোঁজ মুছুন')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _errorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: AppColors.danger,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFilters() async {
    FocusScope.of(context).unfocus();
    final filters = await showRentalFilters(context, _rentalFilters);
    if (filters == null || !mounted) return;
    setState(() {
      _rentalFilters = filters;
      _selectedType = SearchPostType.property;
    });
  }

  void _showLookingForDetails(_SearchResult result) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LookingForDetailsScreen(postId: result.id, data: result.data),
      ),
    );
  }

  void _showServiceDetails(_SearchResult result) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ServiceDetailsScreen(postId: result.id, data: result.data),
      ),
    );
  }
}

class _SearchResult {
  final String id;
  final SearchPostType type;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final ToLetPost? listing;

  const _SearchResult({
    required this.id,
    required this.type,
    required this.data,
    required this.createdAt,
    this.listing,
  });
}
