import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/cloudinary_service.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/maps/listing_pins.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/rental_search.dart';
import '../models/tolet_post.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_map_layer.dart';
import '../widgets/rental_filter_sheet.dart';
import 'details_screen.dart';
import 'search_screen.dart';

class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({
    super.key,
    this.initialLocation,
    this.initialFilters = const RentalSearchFilters(),
    this.returnFiltersToSearch = false,
  });

  final LatLng? initialLocation;
  final RentalSearchFilters initialFilters;
  final bool returnFiltersToSearch;

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> {
  static const LatLng _defaultLocation = LatLng(23.8103, 90.4125);

  static const double _defaultZoom = 14.5;
  static const double _selectedZoom = 16.5;

  final _mapController = GriyoMapController();

  late RentalSearchFilters _filters = widget.initialFilters;
  StreamSubscription<List<PropertyRecord>>? _listingsSubscription;
  List<PropertyRecord> _records = const [];
  List<ToLetPost> _matches = const [];
  List<ToLetPost> _visiblePosts = const [];
  bool _focusMatches = false;

  ToLetPost? _selectedPost;

  LatLng? _userLocation;

  bool _isLoading = true;
  bool _isLocating = false;
  bool _mapReady = false;

  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _focusMatches = _searchIsFiltered;
    _loadListings();
    if (widget.initialLocation == null && !_searchIsFiltered) {
      unawaited(_loadCurrentLocation());
    }
  }

  @override
  void dispose() {
    unawaited(_listingsSubscription?.cancel());
    super.dispose();
  }

  Future<void> _loadCurrentLocation({bool recenter = false}) async {
    if (!mounted) return;

    setState(() {
      _isLocating = true;
    });

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();

      if (!enabled) {
        return;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      final location = LatLng(position.latitude, position.longitude);

      if (!mounted) return;

      setState(() {
        _userLocation = location;
      });

      if (_mapReady && (recenter || !_searchIsFiltered)) {
        _mapController.move(location, _defaultZoom);
      }
    } catch (_) {
      // Keep Dhaka/default location if GPS is unavailable.
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  void _loadListings() {
    unawaited(_listingsSubscription?.cancel());
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      _listingsSubscription = PropertyRepositories.current.watchAll().listen((
        records,
      ) {
        if (!mounted) return;
        setState(() {
          _records = records;
          _refreshMatches();
          _isLoading = false;
          _errorMessage = null;
        });
        _focusMatchingPins();
      }, onError: _showListingsError);
    } catch (error) {
      _showListingsError(error);
    }
  }

  void _showListingsError(Object _) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _errorMessage = context.tr(
        'Could not load rentals.',
        'ভাড়ার পোস্ট লোড করা যায়নি।',
      );
    });
  }

  bool get _searchIsFiltered =>
      _filters.query.isNotEmpty || _filters.filterCount > 0;

  void _refreshMatches() {
    _matches = _filters.matchingListings(_records);
    _visiblePosts = _matches.where((post) => post.hasLocation).toList();
    final selectedId = _selectedPost?.id;
    if (selectedId == null) return;
    _selectedPost = null;
    for (final post in _visiblePosts) {
      if (post.id == selectedId) {
        _selectedPost = post;
        break;
      }
    }
  }

  void _focusMatchingPins() {
    if (!_focusMatches || !_mapReady || _isLoading) return;
    _focusMatches = false;
    _mapController.fitListings(_visiblePosts.map(listingPoint));
  }

  void _applyFilters(RentalSearchFilters filters) {
    setState(() {
      _filters = filters;
      _selectedPost = null;
      _refreshMatches();
      _focusMatches = _searchIsFiltered;
    });
    _focusMatchingPins();
  }

  Future<void> _openList() async {
    if (widget.returnFiltersToSearch || NativeSupabaseAuth.enabled) {
      Navigator.pop(context, _filters);
      return;
    }
    final filters = await Navigator.push<RentalSearchFilters>(
      context,
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          initialType: SearchPostType.property,
          initialRentalFilters: _filters,
          returnFiltersToMap: true,
        ),
      ),
    );
    if (mounted && filters != null) _applyFilters(filters);
  }

  List<GriyoMapPin> _buildPins() {
    return [
      for (final group in groupListingsAtExactPoint(_visiblePosts))
        _listingPin(group),
      if (_userLocation != null)
        GriyoMapPin(
          kind: ListingPinKind.currentLocation,
          point: _userLocation!,
        ),
    ];
  }

  GriyoMapPin _listingPin(List<ToLetPost> group) {
    final first = group.first;
    final selected = _selectedPost;
    final focused =
        selected != null && group.any((post) => post.id == selected.id);
    final kind = focused
        ? listingPinKind(selected)
        : group.every((post) => listingPinKind(post) == listingPinKind(first))
        ? listingPinKind(first)
        : ListingPinKind.multiple;
    final ask = context.tr('Ask for rent', 'ভাড়া জানতে চান');
    final minimum = group.length > 1 && !focused ? groupRentLabel(group) : null;
    final label = focused || group.length == 1
        ? listingRentLabel((focused ? selected : first).price) ?? ask
        : minimum != null
        ? '$minimum+ · ${group.length}'
        : context.tr('${group.length} listings', '${group.length}টি পোস্ট');

    return GriyoMapPin(
      point: listingPoint(first),
      kind: kind,
      label: label,
      selected: focused,
      onTap: () => _handleMarkerTap(group),
    );
  }

  void _handleMarkerTap(List<ToLetPost> group) {
    if (group.length == 1) {
      _selectPost(group.first);
      return;
    }

    _showFlatSelection(group);
  }

  void _showFlatSelection(List<ToLetPost> posts) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return _FlatSelectionSheet(
          posts: posts,
          onSelected: (post) {
            Navigator.pop(context);
            _selectPost(post);
          },
        );
      },
    );
  }

  void _selectPost(ToLetPost post) {
    if (!post.hasLocation) return;

    setState(() {
      _selectedPost = post;
    });

    final target = LatLng(post.latitude!, post.longitude!);

    if (_mapReady) {
      _mapController.move(target, _selectedZoom);
    }
  }

  void _clearSelection() {
    setState(() {
      _selectedPost = null;
    });
  }

  Future<void> _goToCurrentLocation() async {
    if (_userLocation == null) {
      await _loadCurrentLocation(recenter: true);
      return;
    }

    if (_mapReady) {
      _mapController.move(_userLocation!, _defaultZoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Stack(
        children: [
          Positioned.fill(
            child: GriyoMapView(
              controller: _mapController,
              initialCenter:
                  _userLocation ?? widget.initialLocation ?? _defaultLocation,
              initialZoom: _defaultZoom,
              attributionBottom: _selectedPost != null ? 214 : 12,
              pins: _buildPins(),
              tappablePins: true,
              onReadinessChanged: (ready) {
                _mapReady = ready;
                if (ready && !_searchIsFiltered && _userLocation != null) {
                  _mapController.move(_userLocation!, _defaultZoom);
                }
                if (ready) _focusMatchingPins();
              },
              onTap: (_) {
                if (_selectedPost != null) _clearSelection();
              },
            ),
          ),

          _buildTopControls(),

          _buildCurrentLocationButton(),

          if (_isLoading) _buildLoadingOverlay(),

          if (_errorMessage != null) _buildErrorBanner(),

          if (!_isLoading &&
              _errorMessage == null &&
              _visiblePosts.isEmpty &&
              _selectedPost == null)
            _buildEmptyState(),

          if (_selectedPost != null) _buildPropertyPreviewCard(),
        ],
      ),
    );
  }

  Widget _buildTopControls() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                _roundButton(
                  icon: Icons.arrow_back_rounded,
                  label: context.tr('Back', 'ফিরে যান'),
                  onTap: () => Navigator.pop(
                    context,
                    widget.returnFiltersToSearch ? _filters : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: _openList,
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 22,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _filters.query.isNotEmpty
                                  ? _filters.query
                                  : _filters.area.isNotEmpty
                                  ? _filters.area
                                  : context.tr(
                                      'Find rentals',
                                      'ভাড়ার বাসা খুঁজুন',
                                    ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _roundButton(
                  icon: Icons.tune_rounded,
                  label: context.tr('Filter properties', 'বাসা ফিল্টার করুন'),
                  onTap: _showFilters,
                ),
                const SizedBox(width: 8),
                _roundButton(
                  icon: Icons.view_list_rounded,
                  label: context.tr('Rental list', 'ভাড়ার তালিকা'),
                  onTap: _openList,
                ),
              ],
            ),

            const SizedBox(height: 12),

            _buildPinFilters(),
            if (!_isLoading && _errorMessage == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      context.tr(
                        '${_visiblePosts.length} of ${_matches.length} rentals on map',
                        '${_matches.length}টির মধ্যে ${_visiblePosts.length}টি ম্যাপে',
                      ),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinFilters() {
    final quickFilters = [
      (ListingPinKind.family, _filters.tenants.contains(RentalTenant.family)),
      (
        ListingPinKind.bachelor,
        _filters.tenants.contains(RentalTenant.bachelor),
      ),
      (ListingPinKind.showroom, _filters.types.contains(RentalType.showroom)),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (kind, selected) in quickFilters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                showCheckmark: false,
                selected: selected,
                avatar: Icon(kind.icon, size: 16, color: kind.color),
                label: Text(kind.label(context)),
                backgroundColor: AppColors.surface,
                selectedColor: AppColors.primaryLight,
                onSelected: (value) => _toggleQuickFilter(kind, value),
              ),
            ),
          if (_filters.filterCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: const Icon(Icons.tune_rounded, size: 16),
                label: Text(
                  _filters.hasBudget
                      ? rentalBudgetLabel(context, _filters)
                      : context.tr(
                          'Filters (${_filters.filterCount})',
                          'ফিল্টার (${_filters.filterCount})',
                        ),
                ),
                onPressed: _showFilters,
              ),
            ),
        ],
      ),
    );
  }

  void _toggleQuickFilter(ListingPinKind kind, bool selected) {
    final types = {..._filters.types};
    final tenants = {..._filters.tenants};
    if (kind == ListingPinKind.showroom) {
      if (selected) {
        _applyFilters(
          _filters.withFacets(
            types: const {RentalType.showroom},
            tenants: const {},
          ),
        );
      } else {
        types.remove(RentalType.showroom);
        _applyFilters(_filters.withFacets(types: types));
      }
      return;
    }

    final tenant = kind == ListingPinKind.family
        ? RentalTenant.family
        : RentalTenant.bachelor;
    if (selected) {
      if (types.isNotEmpty && !types.any((type) => type.canHaveTenant)) {
        types.clear();
      }
      tenants.add(tenant);
    } else {
      tenants.remove(tenant);
    }
    _applyFilters(_filters.withFacets(types: types, tenants: tenants));
  }

  Widget _roundButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon, size: 21),
    style: IconButton.styleFrom(
      minimumSize: const Size(45, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textDark,
    ),
  );

  Widget _buildCurrentLocationButton() {
    return Positioned(
      right: 18,
      bottom: _selectedPost != null ? 220 : 32,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        elevation: 5,
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: _isLocating ? null : _goToCurrentLocation,
          child: SizedBox(
            width: 52,
            height: 52,
            child: _isLocating
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(
                    Icons.my_location_rounded,
                    color: AppColors.primary,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return Positioned(
      top: 225,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 12,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 9),
              Text(
                context.tr('Loading rentals…', 'ভাড়ার পোস্ট লোড হচ্ছে…'),
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Positioned(
      left: 16,
      right: 16,
      bottom: _selectedPost != null ? 220 : 32,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.redAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: _loadListings,
                child: Text(context.tr('Retry', 'আবার চেষ্টা করুন')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Positioned(
      left: 30,
      right: 30,
      bottom: 35,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            const Icon(
              Icons.home_work_outlined,
              size: 32,
              color: AppColors.primary,
            ),
            const SizedBox(height: 8),
            Text(
              _matches.isNotEmpty
                  ? context.tr(
                      'These rentals don’t have a saved pin. Open the list to see them.',
                      'এই পোস্টগুলোতে পিন সেভ করা নেই। দেখতে তালিকা খুলুন।',
                    )
                  : context.tr(
                      'No rentals match this search.',
                      'এই খোঁজে কোনো ভাড়ার পোস্ট পাওয়া যায়নি।',
                    ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (_matches.isNotEmpty)
              TextButton(
                onPressed: _openList,
                child: Text(context.tr('Open list', 'তালিকা খুলুন')),
              )
            else if (_searchIsFiltered)
              TextButton(
                onPressed: () => _applyFilters(const RentalSearchFilters()),
                child: Text(
                  context.tr(
                    'Clear search and filters',
                    'খোঁজ ও ফিল্টার মুছুন',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPropertyPreviewCard() {
    final post = _selectedPost!;

    return Positioned(
      left: 14,
      right: 14,
      bottom: 14,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPreviewImage(post),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          post.title.isEmpty ? 'বাসার পোস্ট' : post.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _clearSelection,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 3),

                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          post.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 7),

                  Text(
                    listingRentLabel(post.price) ?? post.price,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),

                  const SizedBox(height: 6),

                  _buildFeatureRow(post),

                  const SizedBox(height: 8),

                  SizedBox(
                    height: 36,
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DetailsScreen(post: post),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: Text(
                        context.tr('View details', 'বিস্তারিত দেখুন'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewImage(ToLetPost post) {
    final url = post.imageUrls.isNotEmpty ? post.imageUrls.first : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: SizedBox(
        width: 94,
        height: 126,
        child: url == null
            ? Container(
                color: AppColors.surfaceMuted,
                child: const Icon(
                  Icons.home_work_outlined,
                  size: 34,
                  color: AppColors.textLight,
                ),
              )
            : Image.network(
                CloudinaryService.optimizedUrl(url, width: 300),
                cacheWidth: 300,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) {
                  return Container(
                    color: AppColors.surfaceMuted,
                    child: const Icon(
                      Icons.image_not_supported_outlined,
                      color: AppColors.textLight,
                    ),
                  );
                },
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;

                  return Container(
                    color: AppColors.surfaceMuted,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildFeatureRow(ToLetPost post) {
    final items = <String>[];

    if (post.bedrooms != null) {
      items.add('🛏 ${post.bedrooms}');
    }

    if (post.bathrooms != null) {
      items.add('🛁 ${post.bathrooms}');
    }

    if (post.areaSqft != null) {
      items.add('${post.areaSqft!.round()} sqft');
    }

    if (items.isEmpty) {
      items.add(post.category);
    }

    return Text(
      items.join('  •  '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 10.5,
        color: AppColors.textMuted,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Future<void> _showFilters() async {
    final filters = await showRentalFilters(context, _filters);
    if (mounted && filters != null) _applyFilters(filters);
  }
}

class _FlatSelectionSheet extends StatelessWidget {
  final List<ToLetPost> posts;
  final ValueChanged<ToLetPost> onSelected;

  const _FlatSelectionSheet({required this.posts, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final first = posts.first;

    return Container(
      constraints: const BoxConstraints(maxHeight: 520),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),

            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.apartment_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          first.buildingName?.trim().isNotEmpty == true
                              ? first.buildingName!
                              : context.tr(
                                  'Rentals at this location',
                                  'এই জায়গার ভাড়ার পোস্ট',
                                ),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          context.tr(
                            '${posts.length} listings',
                            '${posts.length}টি পোস্ট',
                          ),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: posts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final post = posts[index];

                  return Material(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => onSelected(post),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            _smallImage(post),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    post.unitNumber?.isNotEmpty == true
                                        ? 'Flat ${post.unitNumber}'
                                        : post.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    post.floorNumber?.isNotEmpty == true
                                        ? 'Floor ${post.floorNumber}'
                                        : post.category,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    listingRentLabel(post.price) ?? post.price,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textLight,
                            ),
                          ],
                        ),
                      ),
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

  Widget _smallImage(ToLetPost post) {
    final url = post.imageUrls.isNotEmpty ? post.imageUrls.first : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        width: 64,
        height: 64,
        child: url == null
            ? Container(
                color: AppColors.border,
                child: const Icon(Icons.home_work_outlined),
              )
            : Image.network(
                CloudinaryService.optimizedUrl(url, width: 300),
                cacheWidth: 300,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) {
                  return Container(
                    color: AppColors.border,
                    child: const Icon(Icons.image_not_supported_outlined),
                  );
                },
              ),
      ),
    );
  }
}
