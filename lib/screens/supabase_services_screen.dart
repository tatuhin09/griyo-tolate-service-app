import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/localization/app_language.dart';
import '../services/supabase_services.dart';
import '../services/supabase_rental_requests.dart';
import 'supabase_service_bookings_screen.dart';
import 'supabase_service_marketplace_screen.dart';
import 'supabase_service_providers_screen.dart';
import 'supabase_service_ui.dart';
import 'supabase_rental_requests_screen.dart';
import 'supabase_messages_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Home services', 'ঘরের সেবা')),
        actions: [
          GriyoMessagesButton(inbox: widget.alerts),
          RentalMatchBell(alerts: widget.alerts),
          IconButton(
            tooltip: context.tr('My bookings', 'আমার বুকিং'),
            onPressed: () => _open(const SupabaseServiceBookingsScreen()),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card.filled(
            color: colors.primaryContainer,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      'Find a provider near you',
                      'কাছের সেবাদাতা খুঁজুন',
                    ),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      'Choose an area to see providers within about 5 km.',
                      'এলাকা বেছে নিলে প্রায় ৫ কিমির মধ্যে সেবাদাতা দেখাবে।',
                    ),
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      final point = await pickServicePoint(context, _nearby);
                      if (!mounted || point == null) return;
                      setState(() {
                        _nearby = point;
                        _providers = _load();
                      });
                    },
                    icon: const Icon(Icons.location_on_outlined),
                    label: Text(
                      _nearby == null
                          ? context.tr('Choose on map', 'ম্যাপে এলাকা বাছুন')
                          : context.tr(
                              'Change search area',
                              'খোঁজার এলাকা বদলান',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => _open(_ServiceLeaderboard(nearby: _nearby)),
                icon: const Icon(Icons.leaderboard_outlined),
                label: Text(context.tr('Leaderboard', 'লিডারবোর্ড')),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    _open(const SupabaseServiceMarketplaceScreen()),
                icon: const Icon(Icons.assignment_outlined),
                label: Text(context.tr('Service requests', 'সেবার অনুরোধ')),
              ),
              OutlinedButton.icon(
                onPressed: () => _open(const SupabaseProviderCenter()),
                icon: const Icon(Icons.handyman_outlined),
                label: Text(context.tr('Offer services', 'সেবা দিন')),
              ),
            ],
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            key: ValueKey(SupabaseServices.categories.join(',')),
            initialValue: SupabaseServices.categories.contains(_category)
                ? _category!
                : '',
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('Service category', 'সেবার ধরন'),
            ),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(context.tr('All categories', 'সব ধরনের সেবা')),
              ),
              for (final id in SupabaseServices.categories)
                DropdownMenuItem(
                  value: id,
                  child: Text(serviceCategoryLabel(context, id)),
                ),
            ],
            onChanged: (value) => setState(() {
              _category = value == null || value.isEmpty ? null : value;
              _providers = _load();
            }),
          ),
          if (_nearby != null)
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                label: Text(
                  context.tr('Within about 5 km', 'প্রায় ৫ কিমির মধ্যে'),
                ),
                onDeleted: () => setState(() {
                  _nearby = null;
                  _providers = _load();
                }),
              ),
            ),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _providers,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return serviceMessage(
                  context,
                  'Could not load providers.',
                  'সেবাদাতাদের তালিকা খোলা যায়নি।',
                  retry: _refresh,
                );
              }
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) {
                return serviceMessage(
                  context,
                  'No providers match these filters.',
                  'এই এলাকা বা সেবার ধরনে কোনো সেবাদাতা পাওয়া যায়নি।',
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
          ),
        ],
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.row, required this.onTap});

  final ServiceRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rank = row['rank_position'];
    final distance = row['distance_km'];
    final description = [
      row['headline'],
      [
        row['service_area'],
        row['city'],
        if (distance != null)
          context.tr('about $distance km', 'প্রায় $distance কিমি'),
      ].join(' · '),
      serviceScore(context, row),
    ].join('\n');
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          child: rank is num
              ? Text('#$rank')
              : const Icon(Icons.handyman_outlined),
        ),
        title: Text(
          row['display_name']?.toString() ?? context.tr('Provider', 'সেবাদাতা'),
        ),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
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
