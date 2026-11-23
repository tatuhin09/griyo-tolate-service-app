import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/service_models.dart';
import '../services/auth_service.dart';
import '../services/message_service.dart';
import '../theme/app_colors.dart';
import 'message_screen.dart';
import 'service_provider_profile_screen.dart';

class ServiceProvidersScreen extends StatefulWidget {
  const ServiceProvidersScreen({
    super.key,
    required this.service,
    required this.location,
  });

  final ServiceDefinition service;
  final String location;

  @override
  State<ServiceProvidersScreen> createState() => _ServiceProvidersScreenState();
}

class _ServiceProvidersScreenState extends State<ServiceProvidersScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String _sort = 'Recommended';

  bool _showSearch = false;
  bool _availableNow = false;
  bool _verifiedOnly = false;
  bool _emergencyOnly = false;
  bool _atHomeOnly = false;

  double _minRating = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> get _servicePostsStream {
    return FirebaseFirestore.instance
        .collection('service_posts')
        .orderBy('createdAt', descending: true)
        .limit(150)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            if (_showSearch) _buildSearchField(),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _servicePostsStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return _buildLoadError(snapshot.error);
                  }

                  final matchingDocs = (snapshot.data?.docs ?? const [])
                      .where(
                        (doc) =>
                            _isActivePost(doc.data()) &&
                            _matchesSelectedService(doc.data()),
                      )
                      .toList();

                  final allProviders = _buildProviders(matchingDocs);

                  final visible = _sortProviders(
                    _filterProviders(allProviders),
                  );

                  final availableCount = allProviders
                      .where((provider) => provider.availableNow)
                      .length;

                  final topRatedCount = allProviders
                      .where((provider) => provider.topRated)
                      .length;

                  return RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () async {
                      await Future<void>.delayed(
                        const Duration(milliseconds: 450),
                      );
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      children: [
                        _buildSummaryCard(total: allProviders.length),
                        const SizedBox(height: 12),
                        _buildFilterChips(),
                        const SizedBox(height: 12),
                        _buildCategoryTabs(
                          allCount: allProviders.length,
                          availableCount: availableCount,
                          topRatedCount: topRatedCount,
                        ),
                        const SizedBox(height: 12),
                        _buildFilterPanel(),
                        const SizedBox(height: 14),
                        _buildResultsHeader(count: visible.length),
                        const SizedBox(height: 10),
                        if (visible.isEmpty)
                          _buildEmptyState()
                        else
                          ...visible.map(
                            (provider) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _ProviderResultCard(
                                provider: provider,
                                isOwnProvider: AuthService.uid == provider.id,
                                onOpenProfile: () => _openProfile(provider),
                                onChat: () => _chatProvider(provider),
                                onCall: () => _callProvider(provider),
                                onRequest: () => _requestProvider(provider),
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        _buildSafetyBanner(),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          _SquareIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(width: 10),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: widget.service.color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              widget.service.icon,
              color: widget.service.color,
              size: 23,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.service.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 13,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        widget.location,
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          _SquareIconButton(
            icon: _showSearch ? Icons.close_rounded : Icons.search_rounded,
            onTap: () {
              setState(() {
                _showSearch = !_showSearch;

                if (!_showSearch) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onChanged: (value) {
          setState(() {
            _searchQuery = value.trim().toLowerCase();
          });
        },
        decoration: InputDecoration(
          hintText: 'Search provider, area or service...',
          hintStyle: const TextStyle(
            color: AppColors.textLight,
            fontSize: 12.5,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _searchController.clear();

                    setState(() {
                      _searchQuery = '';
                    });
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.3),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard({required int total}) {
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
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              color: AppColors.primary,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  total == 1
                      ? '1 provider available'
                      : '$total providers available',
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Compare verified signals, ratings and availability before hiring.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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

  Widget _buildFilterChips() {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          _FilterChip(
            label: 'Sort: $_sort',
            icon: Icons.swap_vert_rounded,
            onTap: _showSortSheet,
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Available Now',
            icon: Icons.schedule_rounded,
            selected: _availableNow,
            onTap: () {
              setState(() {
                _availableNow = !_availableNow;
              });
            },
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Verified',
            icon: Icons.verified_outlined,
            selected: _verifiedOnly,
            onTap: () {
              setState(() {
                _verifiedOnly = !_verifiedOnly;
              });
            },
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Emergency',
            icon: Icons.bolt_rounded,
            selected: _emergencyOnly,
            onTap: () {
              setState(() {
                _emergencyOnly = !_emergencyOnly;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTabs({
    required int allCount,
    required int availableCount,
    required int topRatedCount,
  }) {
    final topRatedSelected = _sort == 'Top Rated';

    return SizedBox(
      height: 43,
      child: Row(
        children: [
          Expanded(
            child: _SegmentTab(
              title: 'All',
              count: allCount,
              selected: !_availableNow && !topRatedSelected,
              onTap: () {
                setState(() {
                  _availableNow = false;

                  if (_sort == 'Top Rated') {
                    _sort = 'Recommended';
                  }
                });
              },
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: _SegmentTab(
              title: 'Available',
              count: availableCount,
              selected: _availableNow,
              onTap: () {
                setState(() {
                  _availableNow = true;
                });
              },
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: _SegmentTab(
              title: 'Top Rated',
              count: topRatedCount,
              selected: topRatedSelected,
              onTap: () {
                setState(() {
                  _sort = 'Top Rated';
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPanel() {
    final activeCount = _activeFilterCount();

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 18,
                color: AppColors.textDark,
              ),
              const SizedBox(width: 7),
              const Text(
                'Filters',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (activeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$activeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              TextButton(
                onPressed: activeCount == 0 ? _showFilterSheet : _clearFilters,
                child: Text(
                  activeCount == 0 ? 'More Filters' : 'Clear All',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FilterTile(
                icon: Icons.star_outline_rounded,
                title: 'Rating',
                subtitle: _minRating <= 0
                    ? 'Any rating'
                    : '${_minRating.toStringAsFixed(1)}+ stars',
                color: AppColors.warning,
                onTap: _showFilterSheet,
              ),
              _ToggleFilter(
                title: 'At Home',
                subtitle: 'Home visit',
                icon: Icons.home_outlined,
                selected: _atHomeOnly,
                color: AppColors.primary,
                onTap: () {
                  setState(() {
                    _atHomeOnly = !_atHomeOnly;
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultsHeader({required int count}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            count == 1 ? '1 provider found' : '$count providers found',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
        ),
        const Icon(
          Icons.location_on_outlined,
          size: 14,
          color: AppColors.textMuted,
        ),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            widget.location,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_search_outlined,
              color: AppColors.primary,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No providers found',
            style: TextStyle(
              color: AppColors.textDark,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Try removing some filters or search with a different provider name or area.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.45,
            ),
          ),
          if (_activeFilterCount() > 0 || _searchQuery.isNotEmpty) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _searchController.clear();

                setState(() {
                  _searchQuery = '';
                  _clearFiltersState();
                });
              },
              child: const Text('Reset Search & Filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLoadError(Object? error) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 80),
        const Icon(
          Icons.cloud_off_outlined,
          size: 46,
          color: AppColors.textLight,
        ),
        const SizedBox(height: 12),
        const Text(
          'Providers could not be loaded',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textDark,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Check your connection and try again.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildSafetyBanner() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 19, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Compare reviews, provider details, service scope and availability before confirming a job. Verification badges appear only when that check is actually recorded.',
              style: TextStyle(
                fontSize: 9.5,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _isActivePost(Map<String, dynamic> data) {
    final status = (data['status'] ?? 'active').toString().trim().toLowerCase();

    return status == 'active' || status == 'published' || status == 'available';
  }

  String _normalize(Object? value) {
    return value
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  String _serviceFamily(String value) {
    final text = _normalize(value);

    if (text.contains('ac ') ||
        text == 'ac' ||
        text.contains('air condition')) {
      return 'ac';
    }

    if (text.contains('plumb')) {
      return 'plumbing';
    }

    if (text.contains('electric')) {
      return 'electrical';
    }

    if (text.contains('clean')) {
      return 'cleaning';
    }

    if (text.contains('pest')) {
      return 'pest';
    }

    if (text.contains('paint')) {
      return 'painting';
    }

    if (text.contains('mov') || text.contains('shift')) {
      return 'moving';
    }

    if (text.contains('appliance')) {
      return 'appliance';
    }

    if (text.contains('carpent')) {
      return 'carpentry';
    }

    if (text.contains('geyser')) {
      return 'geyser';
    }

    return text;
  }

  bool _matchesSelectedService(Map<String, dynamic> data) {
    final targetFamily = _serviceFamily(
      '${widget.service.id} ${widget.service.title}',
    );

    final values = [
      data['category'],
      data['categoryId'],
      data['serviceId'],
      data['serviceType'],
      data['title'],
    ];

    for (final value in values) {
      if (value == null) continue;

      final family = _serviceFamily(value.toString());

      if (family.isEmpty) {
        continue;
      }

      if (family == targetFamily ||
          family.contains(targetFamily) ||
          targetFamily.contains(family)) {
        return true;
      }
    }

    return false;
  }

  List<_ProviderListing> _buildProviders(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final grouped =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};

    for (final doc in docs) {
      final data = doc.data();

      final providerId = (data['providerId'] ?? data['userId'] ?? '')
          .toString()
          .trim();

      if (providerId.isEmpty) {
        continue;
      }

      grouped.putIfAbsent(providerId, () => []).add(doc);
    }

    final result = <_ProviderListing>[];

    for (final entry in grouped.entries) {
      final provider = _ProviderListing.fromDocs(
        providerId: entry.key,
        docs: entry.value,
        targetLocation: widget.location,
      );

      result.add(provider);
    }

    return result;
  }

  List<_ProviderListing> _filterProviders(List<_ProviderListing> providers) {
    final query = _searchQuery;

    return providers.where((provider) {
      if (query.isNotEmpty && !provider.searchText.contains(query)) {
        return false;
      }

      if (_availableNow && !provider.availableNow) {
        return false;
      }

      if (_verifiedOnly && !provider.verified) {
        return false;
      }

      if (_emergencyOnly && !provider.emergencyService) {
        return false;
      }

      if (_atHomeOnly && !provider.atHomeService) {
        return false;
      }

      if (_minRating > 0 && provider.rating < _minRating) {
        return false;
      }

      return true;
    }).toList();
  }

  List<_ProviderListing> _sortProviders(List<_ProviderListing> providers) {
    final result = providers.toList();

    switch (_sort) {
      case 'Top Rated':
        result.sort((a, b) {
          final rating = b.rating.compareTo(a.rating);

          if (rating != 0) {
            return rating;
          }

          return b.reviewCount.compareTo(a.reviewCount);
        });
        break;

      case 'Most Experienced':
        result.sort((a, b) => b.experienceYears.compareTo(a.experienceYears));
        break;

      case 'Nearest':
        result.sort((a, b) {
          if (a.distanceKm != null && b.distanceKm != null) {
            return a.distanceKm!.compareTo(b.distanceKm!);
          }

          return b.locationMatchScore.compareTo(a.locationMatchScore);
        });
        break;

      default:
        result.sort(
          (a, b) => b.recommendationScore.compareTo(a.recommendationScore),
        );
    }

    return result;
  }

  int _activeFilterCount() {
    var count = 0;

    if (_availableNow) count++;
    if (_verifiedOnly) count++;
    if (_emergencyOnly) count++;
    if (_atHomeOnly) count++;
    if (_minRating > 0) count++;

    return count;
  }

  void _clearFiltersState() {
    _sort = 'Recommended';
    _availableNow = false;
    _verifiedOnly = false;
    _emergencyOnly = false;
    _atHomeOnly = false;
    _minRating = 0;
  }

  void _clearFilters() {
    setState(_clearFiltersState);
  }

  void _showSortSheet() {
    const options = ['Recommended', 'Top Rated', 'Most Experienced', 'Nearest'];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD9DDE5),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sort Providers',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ...options.map(
                  (option) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () {
                      setState(() {
                        _sort = option;
                      });

                      Navigator.pop(sheetContext);
                    },
                    title: Text(
                      option,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: _sort == option
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.primary,
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showFilterSheet() {
    var tempRating = _minRating;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Container(
                height: MediaQuery.sizeOf(context).height * .66,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD9DDE5),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 17),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'More Filters',
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              tempRating = 0;
                            });
                          },
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      tempRating <= 0
                          ? 'Minimum Rating — Any'
                          : 'Minimum Rating — ${tempRating.toStringAsFixed(1)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Slider(
                      value: tempRating,
                      min: 0,
                      max: 5,
                      divisions: 10,
                      label: tempRating.toStringAsFixed(1),
                      onChanged: (value) {
                        setSheetState(() {
                          tempRating = value;
                        });
                      },
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        onPressed: () {
                          setState(() {
                            _minRating = tempRating;
                          });

                          Navigator.pop(sheetContext);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Apply Filters',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _callProvider(_ProviderListing provider) async {
    if (AuthService.uid == provider.id || provider.phone.isEmpty) {
      return;
    }

    final uri = Uri(scheme: 'tel', path: provider.phone);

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

  Future<void> _chatProvider(_ProviderListing provider) async {
    if (AuthService.uid == provider.id || provider.id.isEmpty) {
      return;
    }

    try {
      final conversationId = await MessageService.createConversation(
        otherUserId: provider.id,
        postId: provider.primaryServiceId,
        postTitle: provider.primaryServiceTitle,
        postImage: provider.primaryImage,
        postLocation: provider.area,
        postPrice: '',
        type: 'service',
      );

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: provider.name,
            otherUserId: provider.id,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Griyo Chat শুরু করা যায়নি।')),
      );
    }
  }

  void _openProfile(_ProviderListing provider, {bool openRequest = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceProviderProfileScreen(
          providerId: provider.id,
          seedData: provider.profileSeed,
          openRequestOnStart: openRequest,
        ),
      ),
    );
  }

  void _requestProvider(_ProviderListing provider) {
    if (AuthService.uid == provider.id) {
      return;
    }

    _openProfile(provider, openRequest: true);
  }
}

class _ProviderResultCard extends StatelessWidget {
  const _ProviderResultCard({
    required this.provider,
    required this.isOwnProvider,
    required this.onOpenProfile,
    required this.onChat,
    required this.onCall,
    required this.onRequest,
  });

  final _ProviderListing provider;
  final bool isOwnProvider;

  final VoidCallback onOpenProfile;
  final VoidCallback onChat;
  final VoidCallback onCall;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onOpenProfile,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProviderAvatar(provider: provider),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                provider.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textDark,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (provider.verified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                color: AppColors.primary,
                                size: 17,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          provider.primaryServiceTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (provider.rating > 0)
                              _SmallInfo(
                                icon: Icons.star_rounded,
                                text:
                                    '${provider.rating.toStringAsFixed(1)}'
                                    '${provider.reviewCount > 0 ? ' (${provider.reviewCount})' : ''}',
                                iconColor: AppColors.warning,
                              ),
                            _SmallInfo(
                              icon: Icons.location_on_outlined,
                              text: provider.area,
                            ),
                          ],
                        ),
                        if (provider.experienceLabel.isNotEmpty ||
                            provider.distanceKm != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            [
                              if (provider.experienceLabel.isNotEmpty)
                                provider.experienceLabel,
                              if (provider.distanceKm != null)
                                '${provider.distanceKm!.toStringAsFixed(1)} km away',
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 9.8,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _AvailabilityBadge(
                        availableNow: provider.availableNow,
                        label: provider.availabilityLabel,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (provider.verified)
                    const _StatusBadge(
                      label: 'Verified',
                      icon: Icons.verified_user_outlined,
                      color: AppColors.primary,
                    ),
                  if (provider.topRated)
                    const _StatusBadge(
                      label: 'Top Rated',
                      icon: Icons.workspace_premium_outlined,
                      color: AppColors.success,
                    ),
                  if (provider.emergencyService)
                    const _StatusBadge(
                      label: 'Emergency',
                      icon: Icons.bolt_rounded,
                      color: Color(0xFFF97316),
                    ),
                  if (provider.completedJobs > 0)
                    _StatusBadge(
                      label: '${provider.completedJobs} Jobs',
                      icon: Icons.task_alt_rounded,
                      color: const Color(0xFF2563EB),
                    ),
                ],
              ),
              const SizedBox(height: 11),
              if (isOwnProvider)
                Container(
                  width: double.infinity,
                  height: 43,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'View Your Public Profile',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    SizedBox(
                      width: 43,
                      height: 43,
                      child: OutlinedButton(
                        onPressed: provider.phone.isEmpty ? null : onCall,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: EdgeInsets.zero,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Icon(Icons.call_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(width: 7),
                    SizedBox(
                      width: 82,
                      height: 43,
                      child: OutlinedButton.icon(
                        onPressed: onChat,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Chat',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: SizedBox(
                        height: 43,
                        child: FilledButton.icon(
                          onPressed: onRequest,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Request Service',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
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

class _ProviderAvatar extends StatelessWidget {
  const _ProviderAvatar({required this.provider});

  final _ProviderListing provider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
          clipBehavior: Clip.antiAlias,
          child: provider.photoUrl == null
              ? const Icon(
                  Icons.person_rounded,
                  color: AppColors.primary,
                  size: 31,
                )
              : Image.network(
                  provider.photoUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.person_rounded,
                    color: AppColors.primary,
                    size: 31,
                  ),
                ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: provider.availableNow
                    ? AppColors.success
                    : AppColors.textLight,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              provider.availableNow ? 'Online' : 'Offline',
              style: TextStyle(
                color: provider.availableNow
                    ? AppColors.success
                    : AppColors.textMuted,
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AvailabilityBadge extends StatelessWidget {
  const _AvailabilityBadge({required this.availableNow, required this.label});

  final bool availableNow;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 105),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: availableNow ? AppColors.successSoft : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: availableNow ? AppColors.success : AppColors.primary,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(icon, color: AppColors.textDark, size: 21),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLight : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected
                ? AppColors.primary.withValues(alpha: .30)
                : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.primary : AppColors.textDark,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.title,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLight : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppColors.primary.withValues(alpha: .28)
                : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.primary : AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.textMuted,
                  fontSize: 8.3,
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

class _FilterTile extends StatelessWidget {
  const _FilterTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 104,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 5),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 8.8),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleFilter extends StatelessWidget {
  const _ToggleFilter({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 104,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: .07)
              : const Color(0xFFF9FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color.withValues(alpha: .25) : AppColors.border,
          ),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 8.8,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 0,
              top: 1,
              child: Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: selected ? color : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? color : AppColors.border,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: Colors.white,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallInfo extends StatelessWidget {
  const _SmallInfo({
    required this.icon,
    required this.text,
    this.iconColor = AppColors.textMuted,
  });

  final IconData icon;
  final String text;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: iconColor),
        const SizedBox(width: 3),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 145),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProviderListing {
  const _ProviderListing({
    required this.id,
    required this.name,
    required this.photoUrl,
    required this.phone,
    required this.area,
    required this.rating,
    required this.reviewCount,
    required this.verified,
    required this.topRated,
    required this.availableNow,
    required this.availabilityLabel,
    required this.emergencyService,
    required this.atHomeService,
    required this.experienceYears,
    required this.completedJobs,
    required this.distanceKm,
    required this.locationMatchScore,
    required this.primaryServiceId,
    required this.primaryServiceTitle,
    required this.primaryImage,
    required this.profileSeed,
    required this.searchText,
    required this.recommendationScore,
  });

  final String id;
  final String name;
  final String? photoUrl;
  final String phone;
  final String area;

  final double rating;
  final int reviewCount;

  final bool verified;
  final bool topRated;
  final bool availableNow;
  final String availabilityLabel;
  final bool emergencyService;
  final bool atHomeService;

  final int experienceYears;
  final int completedJobs;
  final double? distanceKm;

  final int locationMatchScore;

  final String primaryServiceId;
  final String primaryServiceTitle;
  final String? primaryImage;

  final Map<String, dynamic> profileSeed;

  final String searchText;
  final double recommendationScore;

  String get experienceLabel {
    if (experienceYears <= 0) {
      final raw = profileSeed['experience']?.toString().trim();

      return raw ?? '';
    }

    return '$experienceYears+ Years Experience';
  }

  static _ProviderListing fromDocs({
    required String providerId,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    required String targetLocation,
  }) {
    final first = docs.first.data();

    String textValue(
      Map<String, dynamic> data,
      List<String> keys, {
      String fallback = '',
    }) {
      for (final key in keys) {
        final value = data[key];

        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      }

      return fallback;
    }

    bool boolValue(Map<String, dynamic> data, List<String> keys) {
      for (final key in keys) {
        final value = data[key];

        if (value is bool) {
          return value;
        }
      }

      return false;
    }

    double? numberValue(dynamic value) {
      if (value is num) {
        return value.toDouble();
      }

      final text = value?.toString().trim() ?? '';

      if (text.isEmpty) return null;

      final cleaned = text
          .replaceAll(',', '')
          .replaceAll(RegExp(r'[^0-9.]'), '');

      return double.tryParse(cleaned);
    }

    Map<String, dynamic> mapValue(dynamic value) {
      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }

      return const {};
    }

    String? imageFrom(Map<String, dynamic> data) {
      for (final key in ['providerPhotoUrl', 'userPhotoUrl', 'photoUrl']) {
        final value = data[key]?.toString().trim();

        if (value?.isNotEmpty == true) {
          return value;
        }
      }

      for (final key in ['imageUrls', 'images', 'photos']) {
        final value = data[key];

        if (value is Iterable) {
          for (final item in value) {
            final text = item.toString().trim();

            if (text.isNotEmpty) {
              return text;
            }
          }
        }
      }

      final single = (data['imageUrl'] ?? '').toString().trim();

      return single.isEmpty ? null : single;
    }

    double maxRating = 0;
    int maxReviews = 0;
    int maxExperience = 0;
    int maxJobs = 0;

    bool verified = false;
    bool availableNow = false;
    bool emergency = false;
    bool atHome = false;
    bool topRatedFlag = false;

    double? distanceKm;

    final areas = <String>[];

    for (final doc in docs) {
      final data = doc.data();

      final rating = numberValue(data['rating'] ?? data['averageRating']) ?? 0;

      if (rating > maxRating) {
        maxRating = rating;
      }

      final reviews =
          numberValue(data['reviewCount'] ?? data['reviewsCount'])?.toInt() ??
          0;

      if (reviews > maxReviews) {
        maxReviews = reviews;
      }

      final experience =
          numberValue(
            data['experienceYears'] ?? data['yearsExperience'],
          )?.toInt() ??
          _yearsFromText(data['experience']?.toString());

      if (experience > maxExperience) {
        maxExperience = experience;
      }

      final jobs =
          numberValue(
            data['completedJobs'] ?? data['jobsCompleted'],
          )?.toInt() ??
          0;

      if (jobs > maxJobs) {
        maxJobs = jobs;
      }

      verified =
          verified ||
          boolValue(data, [
            'verified',
            'providerVerified',
            'identityVerified',
            'phoneVerified',
          ]);

      topRatedFlag = topRatedFlag || boolValue(data, ['topRated']);

      final availability = mapValue(data['availability']);

      final availabilityText =
          (availability['time'] ??
                  data['availabilityText'] ??
                  data['availabilityStatus'] ??
                  '')
              .toString()
              .toLowerCase();

      availableNow =
          availableNow ||
          boolValue(data, ['availableNow', 'isAvailable']) ||
          availabilityText.contains('available now') ||
          availabilityText == 'now';

      emergency =
          emergency ||
          availability['emergencyService'] == true ||
          data['emergencyService'] == true;

      final serviceMode = (data['serviceMode'] ?? '').toString().toLowerCase();

      if (data['atHomeService'] == true) {
        atHome = true;
      } else if (data['atHomeService'] != false) {
        atHome = atHome || serviceMode.contains('home') || serviceMode.isEmpty;
      }

      final distance = numberValue(data['distanceKm']);

      if (distance != null && (distanceKm == null || distance < distanceKm)) {
        distanceKm = distance;
      }

      final area = textValue(data, ['serviceArea', 'location', 'area']);

      if (area.isNotEmpty && !areas.contains(area)) {
        areas.add(area);
      }
    }

    final name = textValue(first, [
      'providerName',
      'userName',
      'displayName',
    ], fallback: 'Griyo Service Provider');

    final phone = textValue(first, ['providerPhone', 'contactNumber', 'phone']);

    final contact = first['contact'];

    final finalPhone = phone.isNotEmpty
        ? phone
        : contact is Map && contact['phone'] != null
        ? contact['phone'].toString().trim()
        : '';

    final area = areas.isEmpty ? 'Service area not specified' : areas.first;

    final availability = mapValue(first['availability']);

    final availabilityRaw =
        (availability['time'] ??
                first['availabilityText'] ??
                first['availabilityStatus'] ??
                '')
            .toString()
            .trim();

    final availabilityLabel = availableNow
        ? 'Available Now'
        : availabilityRaw.isEmpty
        ? 'Contact Provider'
        : availabilityRaw;

    final primaryTitle = textValue(first, [
      'title',
      'category',
    ], fallback: 'Home Service');

    final primaryImage = imageFrom(first);

    final photo = textValue(first, [
      'providerPhotoUrl',
      'userPhotoUrl',
      'photoUrl',
    ]);

    final profileSeed = <String, dynamic>{
      ...first,
      'providerId': providerId,
      'displayName': name,
      'providerName': name,
      'phone': finalPhone,
      'serviceArea': area,
      'rating': maxRating,
      'reviewCount': maxReviews,
      'verified': verified,
      'topRated': topRatedFlag || (maxRating >= 4.8 && maxReviews >= 10),
      'availableNow': availableNow,
      'emergencyService': emergency,
      'experienceYears': maxExperience,
      'completedJobs': maxJobs,
      if (photo.isNotEmpty) 'photoUrl': photo,
    };

    final locationScore = _locationScore(targetLocation, areas.join(' '));

    double recommendationScore = 0;

    recommendationScore += maxRating * 12;

    recommendationScore += maxReviews > 0 ? (maxReviews.clamp(0, 500) / 25) : 0;

    if (verified) {
      recommendationScore += 22;
    }

    if (availableNow) {
      recommendationScore += 18;
    }

    if (emergency) {
      recommendationScore += 4;
    }

    recommendationScore += locationScore * 10;

    recommendationScore += maxExperience.clamp(0, 20).toDouble() * 1.5;

    recommendationScore += maxJobs.clamp(0, 300).toDouble() / 30;

    final topRated = topRatedFlag || (maxRating >= 4.8 && maxReviews >= 10);

    final searchText =
        [
              name,
              area,
              primaryTitle,
              first['category'],
              ...areas,
              first['description'],
            ]
            .whereType<Object>()
            .map((value) => value.toString().toLowerCase())
            .join(' ');

    return _ProviderListing(
      id: providerId,
      name: name,
      photoUrl: photo.isEmpty ? null : photo,
      phone: finalPhone,
      area: area,
      rating: maxRating,
      reviewCount: maxReviews,
      verified: verified,
      topRated: topRated,
      availableNow: availableNow,
      availabilityLabel: availabilityLabel,
      emergencyService: emergency,
      atHomeService: atHome,
      experienceYears: maxExperience,
      completedJobs: maxJobs,
      distanceKm: distanceKm,
      locationMatchScore: locationScore,
      primaryServiceId: docs.first.id,
      primaryServiceTitle: primaryTitle,
      primaryImage: primaryImage,
      profileSeed: profileSeed,
      searchText: searchText,
      recommendationScore: recommendationScore,
    );
  }

  static int _yearsFromText(String? value) {
    final text = value?.trim() ?? '';

    final match = RegExp(r'(\d+)').firstMatch(text);

    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static int _locationScore(String target, String candidate) {
    final targetWords = target
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.length >= 3)
        .toSet();

    final candidateWords = candidate
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.length >= 3)
        .toSet();

    return targetWords.intersection(candidateWords).length;
  }
}
