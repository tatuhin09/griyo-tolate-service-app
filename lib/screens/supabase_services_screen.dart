import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_rental_requests.dart';
import '../services/supabase_services.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_ui.dart';
import 'supabase_messages_screen.dart';
import 'supabase_rental_requests_screen.dart';
import 'supabase_service_bookings_screen.dart';
import 'supabase_service_marketplace_screen.dart';
import 'supabase_service_providers_screen.dart';
import 'supabase_service_ui.dart';

class SupabaseServicesScreen extends StatefulWidget {
  const SupabaseServicesScreen({super.key, required this.alerts});
  final Stream<GriyoInbox> alerts;

  @override
  State<SupabaseServicesScreen> createState() => _SupabaseServicesScreenState();
}

class _SupabaseServicesScreenState extends State<SupabaseServicesScreen> {
  LatLng? _nearby;
  String? _category;
  late Future<List<ServiceRow>> _providers = _load();

  Future<List<ServiceRow>> _load() =>
      SupabaseServices.providers(nearby: _nearby, category: _category);

  void _refresh() => setState(() => _providers = _load());

  Future<void> _open(Widget page) async {
    await openServicePage(context, page);
    if (mounted) _refresh();
  }

  Future<void> _pickArea() async {
    final point = await pickServicePoint(context, _nearby);
    if (!mounted || point == null) return;
    setState(() {
      _nearby = point;
      _providers = _load();
    });
  }

  void _clearArea() => setState(() {
    _nearby = null;
    _providers = _load();
  });

  void _selectCategory(String? id) => setState(() {
    _category = id;
    _providers = _load();
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            _refresh();
            try {
              await _providers;
            } catch (_) {
              // The list shows its own retry message.
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              _header(context),
              const SizedBox(height: 16),
              _areaCard(context),
              const SizedBox(height: 16),
              _quickActions(context),
              GriyoSectionHeader(
                title: context.tr('Browse by category', 'ধরন অনুযায়ী দেখুন'),
                padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
              ),
              _categories(context),
              GriyoSectionHeader(
                title: context.tr('Providers', 'সেবাদাতা'),
                subtitle: context.tr(
                  'Verified professionals, ranked by completed jobs',
                  'সম্পন্ন কাজ অনুযায়ী র‍্যাঙ্ক করা যাচাইকৃত সেবাদাতা',
                ),
                padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
              ),
              _providerList(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Home Services', 'ঘরের সেবা'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 2),
            Text(
              context.tr(
                'Trusted help for everyday home needs.',
                'ঘরের প্রতিদিনের কাজে ভরসার সেবা।',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      GriyoMessagesButton(inbox: widget.alerts),
      RentalMatchBell(alerts: widget.alerts),
    ],
  );

  Widget _areaCard(BuildContext context) => GriyoSurface(
    color: AppColors.surfaceLavender,
    borderColor: AppColors.primaryLight,
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.location_on_rounded,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _nearby == null
                    ? context.tr('All areas', 'সব এলাকা')
                    : context.tr('Within about 5 km', 'প্রায় ৫ কিমির মধ্যে'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                _nearby == null
                    ? context.tr(
                        'Choose an area to see nearby providers',
                        'কাছের সেবাদাতা দেখতে এলাকা বাছুন',
                      )
                    : context.tr(
                        'Showing providers near your chosen point',
                        'আপনার বাছাই করা জায়গার কাছের সেবাদাতা',
                      ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        if (_nearby != null)
          IconButton(
            tooltip: context.tr('Clear area', 'এলাকা সরান'),
            onPressed: _clearArea,
            icon: const Icon(Icons.close_rounded),
          ),
        TextButton(
          onPressed: _pickArea,
          child: Text(
            _nearby == null
                ? context.tr('Choose', 'বাছুন')
                : context.tr('Change', 'বদলান'),
          ),
        ),
      ],
    ),
  );

  Widget _quickActions(BuildContext context) => Row(
    children: [
      _QuickAction(
        icon: Icons.calendar_month_outlined,
        label: context.tr('Bookings', 'বুকিং'),
        color: AppColors.info,
        onTap: () => _open(const SupabaseServiceBookingsScreen()),
      ),
      const SizedBox(width: 10),
      _QuickAction(
        icon: Icons.assignment_outlined,
        label: context.tr('Requests', 'অনুরোধ'),
        color: AppColors.accent,
        onTap: () => _open(const SupabaseServiceMarketplaceScreen()),
      ),
      const SizedBox(width: 10),
      _QuickAction(
        icon: Icons.handyman_outlined,
        label: context.tr('Offer', 'সেবা দিন'),
        color: AppColors.primary,
        onTap: () => _open(const SupabaseProviderCenter()),
      ),
      const SizedBox(width: 10),
      _QuickAction(
        icon: Icons.emoji_events_outlined,
        label: context.tr('Ranking', 'র‍্যাঙ্ক'),
        color: AppColors.warning,
        onTap: () => _open(_ServiceLeaderboard(nearby: _nearby)),
      ),
    ],
  );

  Widget _categories(BuildContext context) {
    final ids = SupabaseServices.categories;
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _CategoryTile(
            icon: Icons.apps_rounded,
            label: context.tr('All', 'সব'),
            selected: _category == null,
            onTap: () => _selectCategory(null),
          ),
          for (final id in ids)
            _CategoryTile(
              icon: _categoryIcon(id),
              label: serviceCategoryLabel(context, id),
              selected: _category == id,
              onTap: () => _selectCategory(_category == id ? null : id),
            ),
        ],
      ),
    );
  }

  Widget _providerList(BuildContext context) => FutureBuilder<List<ServiceRow>>(
    future: _providers,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return serviceMessage(
          context,
          'Could not load providers.',
          'সেবাদাতাদের তালিকা খোলা যায়নি।',
          retry: _refresh,
        );
      }
      final rows = snapshot.data ?? const <ServiceRow>[];
      if (rows.isEmpty) {
        return GriyoEmptyState(
          icon: Icons.search_off_rounded,
          title: context.tr(
            'No providers found',
            'কোনো সেবাদাতা পাওয়া যায়নি',
          ),
          subtitle: context.tr(
            'Try another category or a wider area.',
            'অন্য ধরন বা বড় এলাকা বেছে দেখুন।',
          ),
        );
      }
      return Column(
        children: [
          for (final row in rows)
            _ProviderTile(
              row: row,
              onTap: () => _open(
                SupabaseServiceProviderProfile(
                  id: row['provider_id'] as String,
                  nearby: _nearby,
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Best-effort icon for a category id. Unknown ids fall back to a wrench.
IconData _categoryIcon(String id) {
  final key = id.toLowerCase();
  bool has(String part) => key.contains(part);
  if (key == 'ac' || key.startsWith('ac_') || has('air_condition')) {
    return Icons.ac_unit_rounded;
  }
  if (has('plumb')) return Icons.plumbing_rounded;
  if (has('electric')) return Icons.bolt_rounded;
  if (has('appliance')) return Icons.local_laundry_service_outlined;
  if (has('paint')) return Icons.format_paint_rounded;
  if (has('clean')) return Icons.cleaning_services_rounded;
  if (has('pest')) return Icons.pest_control_rounded;
  if (has('shift') || has('mov') || has('transport')) {
    return Icons.local_shipping_outlined;
  }
  if (has('salon') || has('beauty')) return Icons.content_cut_rounded;
  if (has('cook') || has('chef')) return Icons.soup_kitchen_outlined;
  if (has('repair')) return Icons.build_rounded;
  return Icons.handyman_outlined;
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: GriyoSurface(
      onTap: onTap,
      radius: 18,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.border,
                ),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.white : AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.15,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.primaryDark : AppColors.textBody,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.row, required this.onTap});

  final ServiceRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rank = row['rank_position'];
    final distance = row['distance_km'];
    // Old code joined a possibly-null headline and showed the text "null".
    final headline = (row['headline'] ?? '').toString().trim();
    final place = [
      row['service_area'],
      row['city'],
    ].map((v) => (v ?? '').toString().trim()).where((v) => v.isNotEmpty);
    final distanceText = distance is num
        ? context.tr(
            '${distance.toStringAsFixed(1)} km away',
            '${distance.toStringAsFixed(1)} কিমি দূরে',
          )
        : null;
    final location = [...place, ?distanceText].join(' · ');
    final score = serviceScore(context, row).toString().trim();
    final name = (row['display_name'] ?? '').toString().trim();

    return GriyoSurface(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: rank is num
                ? Text(
                    '#${rank.toInt()}',
                    style: const TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w900,
                    ),
                  )
                : const Icon(Icons.handyman_outlined, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name.isEmpty
                            ? context.tr('Provider', 'সেবাদাতা')
                            : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ],
                ),
                if (headline.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 14,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
                if (score.isNotEmpty && score != 'null') ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.successSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      score,
                      style: const TextStyle(
                        color: AppColors.accentDark,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.textLight),
        ],
      ),
    );
  }
}

class _ServiceLeaderboard extends StatefulWidget {
  const _ServiceLeaderboard({this.nearby});

  final LatLng? nearby;

  @override
  State<_ServiceLeaderboard> createState() => _ServiceLeaderboardState();
}

class _ServiceLeaderboardState extends State<_ServiceLeaderboard> {
  String _scope = 'country';
  late LatLng? _nearby = widget.nearby;
  final _city = TextEditingController();
  final _area = TextEditingController();
  Future<List<ServiceRow>>? _ranking = SupabaseServices.leaderboard(
    scope: 'country',
  );

  @override
  void dispose() {
    _city.dispose();
    _area.dispose();
    super.dispose();
  }

  void _load() => setState(
    () => _ranking = SupabaseServices.leaderboard(
      scope: _scope,
      city: _city.text.trim(),
      area: _area.text.trim(),
      nearby: _nearby,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final regional = _scope == 'city' || _scope == 'area';
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Service leaderboard', 'সেবাদাতা লিডারবোর্ড')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr(
              'Ranked by completed jobs, then average rating and review count.',
              'সম্পন্ন কাজের সংখ্যায় র‍্যাঙ্ক হয়। সমান হলে গড় রেটিং, এরপর রিভিউয়ের সংখ্যা ধরা হয়।',
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final scope in ['nearby', 'area', 'city', 'country'])
                ChoiceChip(
                  label: Text(serviceRankLabel(context, scope)),
                  selected: _scope == scope,
                  onSelected: (selected) {
                    if (!selected) return;
                    setState(() {
                      _scope = scope;
                      _ranking = null;
                    });
                    if (scope == 'country' ||
                        (scope == 'nearby' && _nearby != null)) {
                      _load();
                    }
                  },
                ),
            ],
          ),
          if (_scope == 'nearby')
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final point = await pickServicePoint(context, _nearby);
                  if (!mounted || point == null) return;
                  _nearby = point;
                  _load();
                },
                icon: const Icon(Icons.place_outlined),
                label: Text(
                  context.tr('Choose search area', 'খোঁজার এলাকা বাছুন'),
                ),
              ),
            ),
          if (regional) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _city,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: context.tr('City', 'শহর'),
                counterText: '',
              ),
            ),
            if (_scope == 'area') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _area,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: context.tr('Area', 'এলাকা'),
                  counterText: '',
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () {
                  if (_city.text.trim().length < 2 ||
                      (_scope == 'area' && _area.text.trim().length < 2)) {
                    serviceToast(
                      context,
                      'Enter the city and any required area.',
                      'শহর এবং প্রযোজ্য হলে এলাকার নাম লিখুন।',
                    );
                    return;
                  }
                  _load();
                },
                child: Text(context.tr('Show ranking', 'র‍্যাঙ্ক দেখুন')),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_ranking != null)
            FutureBuilder(
              future: _ranking,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return serviceMessage(
                    context,
                    'Could not load the ranking.',
                    'র‍্যাঙ্কিং খোলা যায়নি।',
                    retry: _load,
                  );
                }
                final rows = snapshot.data ?? [];
                if (rows.isEmpty) {
                  return serviceMessage(
                    context,
                    'No providers with confirmed jobs here yet.',
                    'এখানে এখনো নিশ্চিতভাবে কাজ সম্পন্ন করেছেন এমন সেবাদাতা নেই।',
                  );
                }
                return Column(
                  children: [
                    for (final row in rows)
                      _ProviderTile(
                        row: row,
                        onTap: () => openServicePage(
                          context,
                          SupabaseServiceProviderProfile(
                            id: row['provider_id'] as String,
                            nearby: _nearby,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
