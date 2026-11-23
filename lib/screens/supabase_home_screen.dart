import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/supabase_rental_requests.dart';
import '../services/supabase_phone_push.dart';
import '../services/griyo_managed_content.dart';

import '../core/localization/app_language.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/rental_search.dart';
import '../widgets/rental_filter_sheet.dart';
import '../widgets/tolet_card.dart';
import 'add_post_screen.dart';
import 'details_screen.dart';
import 'home_map_screen.dart';
import 'griyo_managed_content_ui.dart';
import 'saved_screen.dart';
import '../widgets/griyo_ui.dart';
import '../widgets/griyo_bottom_nav.dart';
import 'supabase_profile_screen.dart';
import 'supabase_service_marketplace_screen.dart';
import 'supabase_service_providers_screen.dart';
import 'supabase_service_ui.dart';
import 'supabase_rental_requests_screen.dart';
import 'supabase_messages_screen.dart';
import 'supabase_services_screen.dart';

class SupabaseHomeScreen extends StatefulWidget {
  const SupabaseHomeScreen({
    super.key,
    required this.profile,
    this.onProfileReady,
  });

  final Map<String, dynamic> profile;
  final ValueChanged<String?>? onProfileReady;

  @override
  State<SupabaseHomeScreen> createState() => _SupabaseHomeScreenState();
}

class _SupabaseHomeScreenState extends State<SupabaseHomeScreen>
    with WidgetsBindingObserver {
  String? _language;
  String get _profileId => widget.profile['id'] as String;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onProfileReady?.call(_profileId);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_language != language) {
      _language = language;
      SupabasePhonePush.bind(_profileId, language);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(SupabasePhonePush.sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  late final _alerts = SupabaseRentalRequests.alerts(
    _profileId,
  ).asBroadcastStream();
  final _rentals = GlobalKey<_SupabaseRentalsState>();
  int _selected = 0;
  final _tabTaps = Stopwatch()..start();
  Duration? _lastHomeTap;

  void _selectTab(int index) {
    final previous = _selected;
    if (index != previous) setState(() => _selected = index);
    if (index != 0) {
      _lastHomeTap = null;
      return;
    }
    final now = _tabTaps.elapsed;
    final last = _lastHomeTap;
    final refresh =
        previous == 0 &&
        last != null &&
        now - last <= const Duration(milliseconds: 350);
    _lastHomeTap = refresh ? null : now;
    _rentals.currentState?._returnToTop(refresh: refresh);
  }

  void _openLookingFor() => openServicePage<void>(
    context,
    SupabaseRentalRequestsScreen(alerts: _alerts),
  );

  void _showPostActions() => showGriyoPostSheet(
    context,
    onRental: () => _rentals.currentState?._postRental(),
    onNeed: _openLookingFor,
    onServiceRequest: () => openServicePage<void>(
      context,
      const SupabaseServiceMarketplaceScreen(),
    ),
    onOfferService: () =>
        openServicePage<void>(context, const SupabaseProviderCenter()),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selected,
      children: [
        _SupabaseRentals(
          key: _rentals,
          alerts: _alerts,
          openLookingFor: _openLookingFor,
        ),
        SupabaseServicesScreen(alerts: _alerts),
        const SavedScreen(),
        SupabaseProfileScreen(initial: widget.profile),
      ],
    ),
    bottomNavigationBar: GriyoBottomNav(
      selectedIndex: _selected,
      onSelected: _selectTab,
      onPost: _showPostActions,
      items: [
        GriyoNavItem(
          icon: LucideIcons.house,
          activeIcon: Icons.home_rounded,
          label: context.tr('Home', 'হোম'),
        ),
        GriyoNavItem(
          icon: LucideIcons.wrench,
          activeIcon: Icons.handyman_rounded,
          label: context.tr('Services', 'সেবা'),
        ),
        GriyoNavItem(
          icon: LucideIcons.bookmark,
          activeIcon: Icons.bookmark_rounded,
          label: context.tr('Saved', 'সেভ করা'),
        ),
        GriyoNavItem(
          icon: LucideIcons.userRound,
          activeIcon: Icons.person_rounded,
          label: context.tr('Profile', 'প্রোফাইল'),
        ),
      ],
    ),
  );
}

class _SupabaseRentals extends StatefulWidget {
  const _SupabaseRentals({
    super.key,
    required this.alerts,
    required this.openLookingFor,
  });

  final VoidCallback openLookingFor;

  final Stream<GriyoInbox> alerts;

  @override
  State<_SupabaseRentals> createState() => _SupabaseRentalsState();
}

class _SupabaseRentalsState extends State<_SupabaseRentals> {
  Stream<List<PropertyRecord>> _listings = PropertyRepositories.current
      .watchAll(newestFirst: true);
  final _query = TextEditingController();
  late final _scroll = ScrollController()..addListener(_updateHeader);
  bool _compact = false;
  String? _selectedArea;

  void _updateHeader() {
    final compact = _scroll.offset > 16;
    if (_compact != compact) setState(() => _compact = compact);
  }

  void _returnToTop({required bool refresh}) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    if (refresh) _reloadListings();
  }

  String get _areaTitle => _filters.area.isNotEmpty
      ? _filters.area
      : _selectedArea ?? context.tr('All areas', 'সব এলাকা');
  var _filters = const RentalSearchFilters();

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  void _reloadListings() => setState(() {
    _listings = PropertyRepositories.current.watchAll(newestFirst: true);
  });

  Future<void> _showFilters() async {
    final filters = await showRentalFilters(context, _filters);
    if (mounted && filters != null) {
      setState(() => _filters = filters);
    }
  }

  Future<void> _postRental() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddPostScreen()),
    );
    if (mounted && posted == true) _reloadListings();
  }

  Future<void> _openMap() async {
    final filters = await Navigator.push<RentalSearchFilters>(
      context,
      MaterialPageRoute(
        builder: (_) => HomeMapScreen(
          initialFilters: _filters,
          returnFiltersToSearch: true,
        ),
      ),
    );
    if (!mounted || filters == null) return;
    setState(() {
      _filters = filters;
      _query.text = filters.query;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: _compact
          ? Text(_areaTitle, maxLines: 1, overflow: TextOverflow.ellipsis)
          : const GriyoBrandMark(size: 36),
      toolbarHeight: _compact ? 40 : kToolbarHeight,
      actions: [
        GriyoMessagesButton(inbox: widget.alerts),
        RentalMatchBell(alerts: widget.alerts),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _query,
                  onChanged: (value) => setState(() {
                    _selectedArea = null;
                    _filters = _filters.withQuery(value);
                  }),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: context.tr('Rental filters', 'ভাড়ার ফিল্টার'),
                      icon: Badge.count(
                        count: _filters.filterCount,
                        isLabelVisible: _filters.filterCount > 0,
                        child: const Icon(Icons.tune),
                      ),
                      onPressed: _showFilters,
                    ),
                    hintText: context.tr(
                      'Search rentals or areas',
                      'ভাড়ার পোস্ট বা এলাকা খুঁজুন',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: context.tr('Open map', 'ম্যাপ খুলুন'),
                icon: const Icon(LucideIcons.map),
                onPressed: _openMap,
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<PropertyRecord>>(
            stream: _listings,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: _reloadListings,
                    child: Text(
                      context.tr(
                        'Could not load rentals. Retry',
                        'পোস্ট লোড হয়নি। আবার চেষ্টা করুন',
                      ),
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final matches = _filters.matchingListings(snapshot.data!);
              final posts = [
                ...matches.where((post) => post.isFeatured),
                ...matches.where((post) => !post.isFeatured),
              ];
              return RefreshIndicator(
                onRefresh: () async => _reloadListings(),
                child: CustomScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                            child: Row(
                              children: [
                                const Icon(LucideIcons.mapPin, size: 17),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _areaTitle,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (GriyoManagedContent.areas.isNotEmpty)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                              child: Row(
                                children: [
                                  for (final area
                                      in GriyoManagedContent.areas.take(12))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ActionChip(
                                        label: Text(
                                          context.tr(
                                            area['area_en'] as String,
                                            area['area_bn'] as String,
                                          ),
                                        ),
                                        onPressed: () {
                                          final label = context.tr(
                                            area['area_en'] as String,
                                            area['area_bn'] as String,
                                          );
                                          setState(() {
                                            _query.text = label;
                                            _selectedArea = label;
                                            _filters = _filters.withQuery(
                                              label,
                                            );
                                          });
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                for (final type in [null, ...RentalType.values])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(
                                        type?.label(context) ??
                                            context.tr('All', 'সব'),
                                      ),
                                      selected: type == null
                                          ? _filters.types.isEmpty
                                          : _filters.types.contains(type),
                                      onSelected: (_) => setState(() {
                                        _filters = _filters.withFacets(
                                          types: type == null ? {} : {type},
                                        );
                                      }),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const GriyoBanners(),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: OutlinedButton.icon(
                              onPressed: widget.openLookingFor,
                              icon: const Icon(LucideIcons.search),
                              label: Text(
                                context.tr(
                                  'Looking for a home? Post a request',
                                  'বাসা খুঁজছেন? অনুরোধ দিন',
                                ),
                              ),
                            ),
                          ),
                          GriyoSectionHeader(
                            title: context.tr('For you', 'আপনার জন্য'),
                          ),
                        ],
                      ),
                    ),
                    if (posts.isEmpty)
                      SliverToBoxAdapter(
                        child: GriyoEmptyState(
                          icon: LucideIcons.house,
                          title: context.tr(
                            'No rentals found',
                            'কোনো ভাড়ার পোস্ট পাওয়া যায়নি',
                          ),
                          subtitle: context.tr(
                            'Try a different area or change your filters.',
                            'অন্য এলাকা খুঁজুন বা ফিল্টার বদলান।',
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        sliver: SliverList.builder(
                          itemCount: posts.length,
                          itemBuilder: (context, index) => ToLetCard(
                            post: posts[index],
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    DetailsScreen(post: posts[index]),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
