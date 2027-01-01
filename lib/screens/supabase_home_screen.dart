import 'dart:async';

import 'package:flutter/material.dart';

import '../services/supabase_rental_requests.dart';
import '../services/supabase_phone_push.dart';
import '../services/report_service.dart';
import '../services/griyo_managed_content.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/rental_search.dart';
import '../widgets/language_picker.dart';
import '../widgets/rental_filter_sheet.dart';
import '../widgets/tolet_card.dart';
import 'add_post_screen.dart';
import 'details_screen.dart';
import 'home_map_screen.dart';
import 'griyo_managed_content_ui.dart';
import 'saved_screen.dart';
import 'supabase_rental_requests_screen.dart';
import 'supabase_messages_screen.dart';
import 'supabase_services_screen.dart';
import 'supabase_reports_screen.dart';
import 'supabase_blocked_contacts_screen.dart';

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
    widget.profile['id'] as String,
  );
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final destinations = [
      (Icons.home_outlined, Icons.home_rounded,
          context.tr('Rentals', 'ভাড়ার বাসা')),
      (Icons.person_search_outlined, Icons.person_search_rounded,
          context.tr('Looking For', 'বাসা খুঁজছি')),
      (Icons.handyman_outlined, Icons.handyman_rounded,
          context.tr('Services', 'সেবা')),
      (Icons.bookmark_outline, Icons.bookmark_rounded,
          context.tr('Saved', 'সেভ করা')),
      (Icons.person_outline, Icons.person_rounded,
          context.tr('Profile', 'প্রোফাইল')),
    ];

    final pages = [
      _SupabaseRentals(alerts: _alerts),
      SupabaseRentalRequestsScreen(alerts: _alerts),
      SupabaseServicesScreen(alerts: _alerts),
      const SavedScreen(),
      _SupabaseProfile(initial: widget.profile),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Scaffold(
          body: wide
              ? Row(
                  children: [
                    Container(
                      width: 248,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        border: Border(
                          right: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                      child: SafeArea(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 26, 18, 30),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primaryContainer,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      Icons.home_work_rounded,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Griyo',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                              child: Text(
                                context.tr('WORKSPACE', 'ওয়ার্কস্পেস'),
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      letterSpacing: 1.2,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                            for (var index = 0;
                                index < destinations.length;
                                index++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 3,
                                ),
                                child: ListTile(
                                  selected: _selected == index,
                                  selectedTileColor: Theme.of(context)
                                      .colorScheme
                                      .primaryContainer,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  leading: Icon(
                                    _selected == index
                                        ? destinations[index].$2
                                        : destinations[index].$1,
                                  ),
                                  title: Text(
                                    destinations[index].$3,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onTap: () =>
                                      setState(() => _selected = index),
                                ),
                              ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.all(18),
                              child: Text(
                                context.tr(
                                  'Find your place with confidence.',
                                  'বিশ্বাসের সঙ্গে খুঁজুন আপনার ঠিকানা।',
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: _selected,
                        children: pages,
                      ),
                    ),
                  ],
                )
              : IndexedStack(index: _selected, children: pages),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _selected,
                  onDestinationSelected: (index) =>
                      setState(() => _selected = index),
                  destinations: [
                    for (final destination in destinations)
                      NavigationDestination(
                        icon: Icon(destination.$1),
                        selectedIcon: Icon(destination.$2),
                        label: destination.$3,
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _SupabaseRentals extends StatefulWidget {
  const _SupabaseRentals({required this.alerts});

  final Stream<GriyoInbox> alerts;

  @override
  State<_SupabaseRentals> createState() => _SupabaseRentalsState();
}

class _SupabaseRentalsState extends State<_SupabaseRentals> {
  Stream<List<PropertyRecord>> _listings = PropertyRepositories.current
      .watchAll(newestFirst: true);
  final _query = TextEditingController();
  var _filters = const RentalSearchFilters();

  @override
  void dispose() {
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
      title: Text(context.tr('Griyo rentals', 'Griyo ভাড়ার পোস্ট')),
      actions: [
        GriyoMessagesButton(inbox: widget.alerts),
        RentalMatchBell(alerts: widget.alerts),
        IconButton(
          tooltip: context.tr('Open map', 'ম্যাপ খুলুন'),
          icon: const Icon(Icons.map_outlined),
          onPressed: _openMap,
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton(
      tooltip: context.tr('Post a rental', 'ভাড়ার পোস্ট দিন'),
      onPressed: _postRental,
      child: const Icon(Icons.add),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: TextField(
            controller: _query,
            onChanged: (value) =>
                setState(() => _filters = _filters.withQuery(value)),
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
        if (GriyoManagedContent.areas.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                for (final area in GriyoManagedContent.areas.take(12))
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
                          _filters = _filters.withQuery(label);
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
        const GriyoBanners(),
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
                child: posts.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(24),
                        children: [
                          Center(
                            child: Text(
                              context.tr(
                                'No rentals found.',
                                'কোনো ভাড়ার পোস্ট পাওয়া যায়নি।',
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 84),
                        itemCount: posts.length,
                        itemBuilder: (context, index) => ToLetCard(
                          post: posts[index],
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DetailsScreen(post: posts[index]),
                            ),
                          ),
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _SupabaseProfile extends StatefulWidget {
  const _SupabaseProfile({required this.initial});

  final Map<String, dynamic> initial;

  @override
  State<_SupabaseProfile> createState() => _SupabaseProfileState();
}

class _SupabaseProfileState extends State<_SupabaseProfile> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.initial['display_name']?.toString(),
  );
  late final _bio = TextEditingController(
    text: widget.initial['bio']?.toString(),
  );
  late final _city = TextEditingController(
    text: widget.initial['city']?.toString(),
  );
  late final _mine = PropertyRepositories.current.watchByOwner(
    widget.initial['id'] as String,
  );
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await NativeSupabaseAuth.updateProfile(
        name: _name.text,
        bio: _bio.text,
        city: _city.text,
      );
      if (mounted) _feedback('Profile saved.', 'প্রোফাইল সেভ হয়েছে।');
    } catch (_) {
      if (mounted) {
        _feedback('Could not save your profile.', 'প্রোফাইল সেভ করা যায়নি।');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _feedback(String english, String bangla) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(english, bangla))));
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await SupabasePhonePush.unbind();
      await NativeSupabaseAuth.signOut();
    } catch (_) {
      if (mounted) _feedback('Could not sign out.', 'লগআউট করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _managePost(PropertyRecord record, String action) async {
    if (_busy) return;
    if (action == 'edit') {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => AddPostScreen(existing: record)),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final repository = PropertyRepositories.current;
      if (action == 'relist') {
        await repository.relist(record.id);
      } else {
        await repository.updateStatus(documentId: record.id, status: action);
      }
      if (mounted) _feedback('Post updated.', 'পোস্ট আপডেট হয়েছে।');
    } catch (error) {
      if (mounted) {
        if (ReportService.isModerationHold(error)) {
          _feedback(
            'Griyo hid this post during review.',
            'যাচাইয়ের পর Griyo এই পোস্টটি লুকিয়েছে।',
          );
        } else {
          _feedback('Could not update this post.', 'পোস্ট আপডেট করা যায়নি।');
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _ownerPost(PropertyRecord record) {
    final post = record.toPost();
    final status = post.status;
    final moderation = record.data['moderationStatus'];
    final moderationNote = record.data['moderationNote'] as String?;
    return ListTile(
      title: Text(post.title),
      subtitle: Text(
        moderation == 'rejected'
            ? moderationNote ??
                  context.tr(
                    'Hidden by moderation',
                    'মডারেশন থেকে লুকানো হয়েছে',
                  )
            : switch (status) {
                'paused' => context.tr('Paused', 'সাময়িক বন্ধ'),
                'rented' => context.tr('Rented', 'ভাড়া হয়েছে'),
                'archived' => context.tr('Archived', 'আর্কাইভ করা'),
                _ => context.tr('Active', 'চালু'),
              },
      ),
      trailing: PopupMenuButton<String>(
        enabled: !_busy,
        tooltip: context.tr('Manage post', 'পোস্ট পরিচালনা'),
        onSelected: (action) => _managePost(record, action),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'edit',
            child: Text(context.tr('Edit', 'সম্পাদনা')),
          ),
          if (status == 'active')
            PopupMenuItem(
              value: 'paused',
              child: Text(context.tr('Pause', 'সাময়িক বন্ধ করুন')),
            ),
          if (status == 'paused' &&
              (moderation == null || moderation == 'approved'))
            PopupMenuItem(
              value: 'active',
              child: Text(context.tr('Make active', 'চালু করুন')),
            ),
          if (status == 'active' || status == 'paused') ...[
            PopupMenuItem(
              value: 'rented',
              child: Text(context.tr('Mark as rented', 'ভাড়া হয়েছে জানাও')),
            ),
            PopupMenuItem(
              value: 'archived',
              child: Text(context.tr('Archive', 'আর্কাইভ করুন')),
            ),
          ],
          if ((status == 'rented' || status == 'archived') &&
              moderation != 'rejected')
            PopupMenuItem(
              value: 'relist',
              child: Text(context.tr('Relist', 'আবার প্রকাশ করুন')),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Your profile', 'আপনার প্রোফাইল'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(NativeSupabaseAuth.user?.email ?? ''),
        const SizedBox(height: 12),
        const LanguagePicker(),
        if (SupabasePhonePush.available) const _PhonePushSetting(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.flag_outlined),
          title: Text(context.tr('My reports', 'আমার রিপোর্ট')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const SupabaseReportsScreen()),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.block_outlined),
          title: Text(context.tr('Blocked accounts', 'ব্লক করা অ্যাকাউন্ট')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => const SupabaseBlockedContactsScreen(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_busy,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: context.tr('Name', 'নাম'),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? context.tr('Enter your name.', 'নাম লিখুন।')
                    : null,
              ),
              TextFormField(
                controller: _city,
                enabled: !_busy,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: context.tr('City', 'শহর'),
                ),
              ),
              TextFormField(
                controller: _bio,
                enabled: !_busy,
                maxLength: 1000,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.tr('About you', 'আপনার সম্পর্কে'),
                ),
              ),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(context.tr('Save profile', 'প্রোফাইল সেভ করুন')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          context.tr('Your rental posts', 'আপনার ভাড়ার পোস্ট'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        StreamBuilder<List<PropertyRecord>>(
          stream: _mine,
          builder: (context, snapshot) => Column(
            children: [
              if (snapshot.hasError)
                Text(
                  context.tr(
                    'Could not load your posts.',
                    'আপনার পোস্ট লোড হয়নি।',
                  ),
                ),
              for (final record in snapshot.data ?? const <PropertyRecord>[])
                _ownerPost(record),
            ],
          ),
        ),
        const GriyoSupportLinks(),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _busy ? null : _signOut,
          child: Text(context.tr('Sign out', 'লগআউট')),
        ),
      ],
    ),
  );
}

class _PhonePushSetting extends StatefulWidget {
  const _PhonePushSetting();

  @override
  State<_PhonePushSetting> createState() => _PhonePushSettingState();
}

class _PhonePushSettingState extends State<_PhonePushSetting> {
  late var _preference = SupabasePhonePush.preference();
  bool _saving = false;

  Future<void> _change(bool value) async {
    setState(() => _saving = true);
    var saved = false;
    try {
      saved = await SupabasePhonePush.setEnabled(value);
    } catch (_) {
      // Keep the setting usable on a later attempt.
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _preference = SupabasePhonePush.preference();
    });
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Could not update phone alerts. Check Android notification permissions and try again.',
              'ফোনের নোটিফিকেশন সেটিং বদলানো যায়নি। Android-এ অনুমতি দেখে আবার চেষ্টা করুন।',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _preference,
    builder: (context, snapshot) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(context.tr('Phone notifications', 'ফোনের নোটিফিকেশন')),
      subtitle: Text(
        context.tr(
          'Messages, booking updates and rental matches',
          'মেসেজ, বুকিংয়ের খবর ও ভাড়ার মিল',
        ),
      ),
      value: snapshot.data ?? false,
      onChanged: _saving || snapshot.connectionState != ConnectionState.done
          ? null
          : _change,
    ),
  );
}
