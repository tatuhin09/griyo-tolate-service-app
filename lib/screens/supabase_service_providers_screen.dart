import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/griyo_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';

import '../core/localization/app_language.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../services/supabase_services.dart';
import 'supabase_service_bookings_screen.dart';
import 'supabase_service_ui.dart';

class SupabaseServiceProviderProfile extends StatefulWidget {
  const SupabaseServiceProviderProfile({
    super.key,
    required this.id,
    this.nearby,
  });

  final String id;
  final LatLng? nearby;

  @override
  State<SupabaseServiceProviderProfile> createState() =>
      _SupabaseServiceProviderProfileState();
}

class _SupabaseServiceProviderProfileState
    extends State<SupabaseServiceProviderProfile> {
  late var _profile = _load();

  Future<(ServiceRow?, List<ServiceRow>, List<ServiceRow>)> _load() async {
    final values = await Future.wait<Object?>([
      SupabaseServices.provider(widget.id, nearby: widget.nearby),
      SupabaseServices.listings(widget.id),
      SupabaseServices.reviews(widget.id),
    ]);
    return (
      values[0] as ServiceRow?,
      values[1] as List<ServiceRow>,
      values[2] as List<ServiceRow>,
    );
  }

  Future<void> _book(ServiceRow profile, ServiceRow listing) async {
    final draft = SupabaseServices.bookingDraftId();
    final success = await serviceForm(
      context,
      title: listing['title'] as String,
      action: context.tr('Request free booking', 'ফ্রি বুকিংয়ের অনুরোধ দিন'),
      fields: [
        ServiceField(
          'area',
          context.tr('Area where you need service', 'যে এলাকায় সেবা দরকার'),
          initial: profile['service_area'] as String,
          min: 2,
          max: 150,
        ),
        ServiceField(
          'details',
          context.tr('What do you need help with?', 'কী কাজ করতে হবে?'),
          min: 5,
          max: 1500,
          lines: 3,
        ),
      ],
      submit: (fields, _) => SupabaseServices.requestBooking(
        id: draft,
        listing: listing['id'] as String,
        area: fields['area']!,
        details: fields['details']!,
      ),
    );
    if (success && mounted) {
      await openServicePage(context, SupabaseServiceBookingDetails(id: draft));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Provider profile', 'সেবাদাতার প্রোফাইল')),
        actions: [
          if (widget.id != SupabaseServices.me)
            IconButton(
              tooltip: context.tr('Report provider', 'সেবাদাতাকে রিপোর্ট করুন'),
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showContentReport(
                context,
                target: ReportTarget.provider,
                targetId: widget.id,
              ),
            ),
        ],
      ),
      body: FutureBuilder(
        future: _profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: serviceMessage(
                context,
                'Could not open this profile.',
                'প্রোফাইল খোলা যায়নি।',
                retry: () => setState(() => _profile = _load()),
              ),
            );
          }
          final (profile, listings, reviews) = snapshot.data!;
          if (profile == null) {
            return Center(
              child: serviceMessage(
                context,
                'This provider is unavailable.',
                'এই সেবাদাতা এখন উপলভ্য নেই।',
              ),
            );
          }
          final ranks = (profile['ranks'] as ServiceRow?) ?? {};
          final name =
              profile['display_name'] as String? ??
              context.tr('Provider', 'সেবাদাতা');
          final photo = profile['photo_url'] as String?;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card.filled(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 25,
                            foregroundImage: photo != null && photo.isNotEmpty
                                ? NetworkImage(photo)
                                : null,
                            child: const Icon(Icons.handyman_outlined),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: theme.textTheme.titleLarge),
                                Text(profile['headline'] as String),
                                if (profile['document_verified'] == true)
                                  Chip(
                                    avatar: const Icon(
                                      Icons.verified_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      context.tr(
                                        'Verified provider',
                                        'যাচাইকৃত সেবাদাতা',
                                      ),
                                    ),
                                  ),
                                Text(
                                  [
                                    profile['service_area'],
                                    profile['city'],
                                  ].join(', '),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        serviceScore(context, profile),
                        style: theme.textTheme.titleSmall,
                      ),
                      if ((profile['bio'] as String).isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(profile['bio'] as String),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('Ranking', 'র‍্যাঙ্কিং'),
                style: theme.textTheme.titleMedium,
              ),
              if (ranks.isEmpty)
                Text(
                  context.tr(
                    'Ranking starts after the first confirmed job.',
                    'প্রথম কাজ গ্রাহক নিশ্চিত করলে র‍্যাঙ্কিং শুরু হবে।',
                  ),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final scope in ['nearby', 'area', 'city', 'country'])
                      if (ranks[scope] != null)
                        Chip(
                          label: Text(
                            [
                              serviceRankLabel(context, scope),
                              '#${ranks[scope]}',
                            ].join(' '),
                          ),
                        ),
                  ],
                ),
                if (ranks['nearby'] != null)
                  Text(
                    profile['nearby_from_viewer'] == true
                        ? context.tr(
                            'Nearby rank uses your search area.',
                            'কাছাকাছি র‍্যাঙ্ক আপনার বাছাই করা এলাকা ধরে দেখানো হয়েছে।',
                          )
                        : context.tr(
                            'Nearby rank uses the provider’s service area.',
                            'কাছাকাছি র‍্যাঙ্ক সেবাদাতার সেবার এলাকা ধরে দেখানো হয়েছে।',
                          ),
                  ),
              ],
              const SizedBox(height: 18),
              Text(
                context.tr('Available services', 'চালু সেবা'),
                style: theme.textTheme.titleMedium,
              ),
              if (listings.isEmpty)
                Text(
                  context.tr('No active services.', 'এখন কোনো সেবা চালু নেই।'),
                ),
              for (final listing in listings)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing['title'] as String,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          serviceCategoryLabel(
                            context,
                            listing['category'] as String,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(listing['description'] as String),
                        if (widget.id != SupabaseServices.me &&
                            profile['published'] == true) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FilledButton(
                                onPressed: () => _book(profile, listing),
                                child: Text(
                                  context.tr(
                                    'Request free booking',
                                    'ফ্রি বুকিংয়ের অনুরোধ দিন',
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                icon: const Icon(Icons.flag_outlined),
                                onPressed: () => showContentReport(
                                  context,
                                  target: ReportTarget.service,
                                  targetId: listing['id'] as String,
                                ),
                                label: Text(
                                  context.tr(
                                    'Report service',
                                    'সেবা রিপোর্ট করুন',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              Text(
                context.tr(
                  'Verified customer reviews',
                  'গ্রাহকের যাচাইকৃত রিভিউ',
                ),
                style: theme.textTheme.titleMedium,
              ),
              if (reviews.isEmpty)
                Text(context.tr('No reviews yet.', 'এখনো রিভিউ নেই।')),
              for (final review in reviews)
                ListTile(
                  leading: const Icon(Icons.star_outline),
                  contentPadding: EdgeInsets.zero,
                  title: Text('${review['rating']}/5'),
                  subtitle: switch (review['comment']) {
                    final String comment when comment.isNotEmpty => Text(
                      comment,
                    ),
                    _ => null,
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class SupabaseProviderCenter extends StatefulWidget {
  const SupabaseProviderCenter({super.key});

  @override
  State<SupabaseProviderCenter> createState() => _SupabaseProviderCenterState();
}

class _SupabaseProviderCenterState extends State<SupabaseProviderCenter>
    with WidgetsBindingObserver {
  late var _overview = _load();
  bool _busy = false;

  Future<(ServiceRow?, List<ServiceRow>)> _load() async {
    final provider = await SupabaseServices.ownProvider();
    final listings = provider == null
        ? <ServiceRow>[]
        : await SupabaseServices.listings(
            SupabaseServices.me,
            includePaused: true,
          );
    return (provider, listings);
  }

  StreamSubscription<(Object?, Object?, Object?)>? _providerUpdates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _providerUpdates = SupabaseServices.watchOwnProvider()
        .map((rows) {
          final row = rows.firstOrNull;
          return (
            row?['verification_status'],
            row?['document_verified'],
            row?['published'],
          );
        })
        .distinct()
        .listen(
          (_) {
            if (mounted && !_busy) _refresh();
          },
          onError: (Object _) {
            // The refresh action can recover if the realtime stream is unavailable.
          },
        );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_providerUpdates?.cancel());
    super.dispose();
  }

  void _refresh() => setState(() => _overview = _load());

  Future<void> _editProvider(ServiceRow? provider) async {
    final lat = provider?['lat_e2'];
    final lng = provider?['lng_e2'];
    final success = await serviceForm(
      context,
      title: context.tr('Service profile', 'সেবা প্রোফাইল'),
      action: context.tr('Save profile', 'প্রোফাইল সেভ করুন'),
      chooseCoverage: true,
      initialCoverage: lat is num && lng is num
          ? LatLng(lat / 100, lng / 100)
          : null,
      fields: [
        ServiceField(
          'headline',
          context.tr('What services do you offer?', 'কী ধরনের সেবা দেন?'),
          initial: provider?['headline'] as String? ?? '',
          min: 3,
          max: 100,
        ),
        ServiceField(
          'bio',
          context.tr('About your work', 'আপনার কাজ সম্পর্কে'),
          initial: provider?['bio'] as String? ?? '',
          max: 800,
          lines: 3,
        ),
        ServiceField(
          'area',
          context.tr('Service area', 'সেবার এলাকা'),
          initial: provider?['service_area'] as String? ?? '',
          min: 2,
          max: 100,
        ),
        ServiceField(
          'city',
          context.tr('City', 'শহর'),
          initial: provider?['city'] as String? ?? '',
          min: 2,
          max: 100,
        ),
      ],
      submit: (fields, point) => SupabaseServices.saveProvider(
        existing: provider != null,
        headline: fields['headline']!,
        bio: fields['bio']!,
        area: fields['area']!,
        city: fields['city']!,
        point: point,
      ),
    );
    if (success && mounted) _refresh();
  }

  Future<void> _verifyProvider() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Submit your NID', 'জাতীয় পরিচয়পত্র জমা দিন')),
        content: Text(
          context.tr(
            'Choose a clear photo of your NID. You and authorized reviewers can access it.',
            'জাতীয় পরিচয়পত্রের একটি স্পষ্ট ছবি বাছুন। আপনি ও অনুমোদিত যাচাইকারীরা ছবিটি দেখতে পারবেন।',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel', 'ফিরে যান')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Choose photo', 'ছবি বাছুন')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    await _change(() async {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
      );
      if (photo == null) return;
      final name = photo.name.toLowerCase();
      final mime =
          photo.mimeType ??
          (name.endsWith('.png')
              ? 'image/png'
              : name.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg');
      await SupabaseServices.submitProviderDocument(
        await photo.readAsBytes(),
        mime,
      );
    });
  }

  Future<void> _editListing([ServiceRow? listing]) async {
    if (listing == null && SupabaseServices.categories.isEmpty) {
      serviceToast(
        context,
        'No service categories are available.',
        'এখন কোনো সেবার বিভাগ চালু নেই।',
      );
      return;
    }
    final success = await serviceForm(
      context,
      title: context.tr('Service post', 'সেবার পোস্ট'),
      action: context.tr('Save service', 'সেবা সেভ করুন'),
      fields: [
        ServiceField(
          'title',
          context.tr('Service title', 'সেবার নাম'),
          initial: listing?['title'] as String? ?? '',
          min: 3,
        ),
        categoryField(context, listing?['category'] as String?),
        ServiceField(
          'description',
          context.tr('Describe the service', 'সেবার বিবরণ'),
          initial: listing?['description'] as String? ?? '',
          min: 10,
          max: 1500,
          lines: 3,
        ),
      ],
      submit: (fields, _) => SupabaseServices.saveListing(
        id: listing?['id'] as String?,
        title: fields['title']!,
        category: fields['category']!,
        description: fields['description']!,
      ),
    );
    if (success && mounted) _refresh();
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) {
        if (ReportService.isModerationHold(error)) {
          serviceToast(
            context,
            'Griyo hid this content during review.',
            'যাচাইয়ের পর Griyo এটি লুকিয়েছে।',
          );
        } else {
          serviceToast(
            context,
            'Could not update. Try again.',
            'আপডেট করা যায়নি। আবার চেষ্টা করুন।',
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Offer services', 'সেবা দিন')),
        actions: [
          IconButton(
            tooltip: context.tr(
              'Refresh provider status',
              'সেবাদাতার অবস্থা আবার দেখুন',
            ),
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _overview,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: serviceMessage(
                context,
                'Could not load your service profile.',
                'আপনার সেবা প্রোফাইল খোলা যায়নি।',
                retry: _refresh,
              ),
            );
          }
          final (provider, listings) = snapshot.data!;
          final published = provider?['published'] == true;
          final verification = provider?['verification_status'];
          final verified = provider?['document_verified'] == true;
          final approved = verification == 'approved' && verified;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (provider == null) ...[
                Text(
                  context.tr(
                    'Create a service profile and submit your NID for a one-time review.',
                    'সেবা প্রোফাইল তৈরি করে একবার যাচাইয়ের জন্য জাতীয় পরিচয়পত্র জমা দিন।',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _editProvider(null),
                  icon: const Icon(Icons.person_add_alt_outlined),
                  label: Text(
                    context.tr(
                      'Create service profile',
                      'সেবা প্রোফাইল তৈরি করুন',
                    ),
                  ),
                ),
              ] else ...[
                Card.filled(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(provider['headline'] as String),
                        subtitle: Text(
                          [
                            provider['service_area'],
                            provider['city'],
                          ].join(', '),
                        ),
                        trailing: IconButton(
                          tooltip: context.tr(
                            'Edit profile',
                            'প্রোফাইল সম্পাদনা',
                          ),
                          onPressed: _busy
                              ? null
                              : () => _editProvider(provider),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ),
                      if (approved)
                        SwitchListTile(
                          value: published,
                          onChanged: _busy || !approved
                              ? null
                              : (value) => _change(
                                  () => SupabaseServices.publishProvider(value),
                                ),
                          title: Text(
                            context.tr(
                              'Publish profile',
                              'প্রোফাইল প্রকাশ করুন',
                            ),
                          ),
                          subtitle: Text(
                            context.tr(
                              'A published profile and an active service let customers find you.',
                              'প্রকাশিত প্রোফাইল ও চালু সেবা থাকলে গ্রাহক আপনাকে খুঁজে পাবেন।',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ListTile(
                  leading: Icon(
                    verified ? Icons.verified_outlined : Icons.shield_outlined,
                  ),
                  title: Text(
                    verified
                        ? context.tr('Verified provider', 'যাচাইকৃত সেবাদাতা')
                        : verification == 'in_review'
                        ? context.tr(
                            'Verification in progress',
                            'পরিচয় যাচাই চলছে',
                          )
                        : verification == 'rejected'
                        ? context.tr(
                            'Verification needs another submission',
                            'আবার পরিচয়পত্র পাঠান',
                          )
                        : context.tr(
                            'Submit your NID to offer services',
                            'সেবা দিতে জাতীয় পরিচয়পত্র জমা দিন',
                          ),
                  ),
                  subtitle: provider['verification_note'] != null
                      ? Text(provider['verification_note'] as String)
                      : verification == 'in_review'
                      ? Text(
                          context.tr(
                            'Refresh after the review to see your provider status.',
                            'যাচাই শেষে এখানে রিফ্রেশ করে সেবাদাতা স্ট্যাটাস দেখুন।',
                          ),
                        )
                      : null,
                  trailing: verified || verification == 'in_review'
                      ? null
                      : TextButton(
                          onPressed: _busy ? null : _verifyProvider,
                          child: Text(context.tr('Upload', 'আপলোড')),
                        ),
                ),
                if (provider['lat_e2'] == null)
                  ListTile(
                    leading: const Icon(Icons.location_off_outlined),
                    title: Text(
                      context.tr(
                        'Add a map pin to appear in nearby searches.',
                        'কাছাকাছি খোঁজে আসতে ম্যাপে সেবার পিন দিন।',
                      ),
                    ),
                    onTap: _busy ? null : () => _editProvider(provider),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (approved)
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _editListing(),
                        icon: const Icon(Icons.add),
                        label: Text(context.tr('Add service', 'সেবা যোগ করুন')),
                      ),
                    OutlinedButton(
                      onPressed: () => openServicePage(
                        context,
                        SupabaseServiceProviderProfile(id: SupabaseServices.me),
                      ),
                      child: Text(
                        approved
                            ? context.tr('View profile', 'প্রোফাইল দেখুন')
                            : context.tr(
                                'Preview profile',
                                'প্রোফাইল প্রিভিউ দেখুন',
                              ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => openServicePage(
                        context,
                        const SupabaseServiceBookingsScreen(asProvider: true),
                      ),
                      child: Text(
                        context.tr('Provider bookings', 'সেবাদাতার বুকিং'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final listing in approved ? listings : <ServiceRow>[])
                  GriyoSurface(
                    padding: EdgeInsets.zero,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(listing['title'] as String),
                      subtitle: Text(
                        listing['active'] == true
                            ? context.tr('Active', 'চালু')
                            : context.tr('Paused', 'বিরতিতে'),
                      ),
                      onTap: _busy ? null : () => _editListing(listing),
                      trailing: IconButton(
                        tooltip: listing['active'] == true
                            ? context.tr('Pause service', 'সেবা বিরতিতে রাখুন')
                            : context.tr('Resume service', 'সেবা চালু করুন'),
                        onPressed: _busy
                            ? null
                            : () => _change(
                                () => SupabaseServices.setListingActive(
                                  listing['id'] as String,
                                  listing['active'] != true,
                                ),
                              ),
                        icon: Icon(
                          listing['active'] == true
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline,
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
