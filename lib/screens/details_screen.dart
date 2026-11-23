import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/maps/listing_pins.dart';
import '../models/listing_cover_frame.dart';
import '../models/tolet_post.dart';
import '../services/auth_service.dart';
import '../services/message_service.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../theme/app_colors.dart';
import '../widgets/listing_images.dart';
import 'listing_video_screen.dart';
import 'message_screen.dart';
import 'supabase_chat_screen.dart';
import 'post_map_screen.dart';
import 'profile_screen.dart';

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({
    super.key,
    required this.post,
    this.isPreview = false,
    this.editingPreview = false,
  });

  final ToLetPost post;
  final bool isPreview;
  final bool editingPreview;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  int _imageIndex = 0;
  bool _openingChat = false;

  ToLetPost get _post => widget.post;
  bool get _canContact =>
      !widget.isPreview &&
      _post.isAvailable &&
      ToLetPost.isSearchableStatus(_post.status) &&
      (AuthService.uid == null || AuthService.uid != _post.ownerId);

  @override
  void didUpdateWidget(covariant DetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != _post.id) _imageIndex = 0;
  }

  void _showError(String en, String bn) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(en, bn))));
  }

  Future<void> _callOwner() async {
    if (!_canContact || !_post.acceptsCalls) return;
    try {
      if (await launchUrl(
        Uri(scheme: 'tel', path: _post.contactNumber!.trim()),
      )) {
        return;
      }
    } catch (_) {
      // Fall through when the device has no dialer.
    }
    _showError('Could not open the dialer.', 'ফোনের ডায়ালার খোলা যায়নি।');
  }

  Future<void> _messageOwner() async {
    if (_openingChat || !_canContact || !_post.acceptsChat) return;
    setState(() => _openingChat = true);
    try {
      final post = _post;
      if (NativeSupabaseAuth.enabled) {
        await openGriyoChat(context, 'property', post.id);
        return;
      }
      final conversationId = await MessageService.createConversation(
        otherUserId: post.ownerId!,
        postId: post.id,
        postTitle: post.title,
        postImage: post.imageUrls.firstOrNull,
        postLocation: post.location,
        postPrice: post.price,
        type: 'property',
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ChatScreen(conversationId: conversationId, title: post.title),
        ),
      );
    } catch (_) {
      _showError('Could not start a chat.', 'চ্যাট শুরু করা যায়নি।');
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  void _openMap() {
    final post = _post;
    if (!post.hasLocation) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PostMapScreen(
          latitude: post.latitude!,
          longitude: post.longitude!,
          title: post.title,
          rentLabel: listingRentLabel(post.price) ?? post.price,
          pinKind: listingPinKind(post),
          location: post.location,
          imageUrl: post.imageUrls.firstOrNull,
        ),
      ),
    );
  }

  String _rentPeriod(BuildContext context) =>
      switch (_post.rentPeriod.trim().toLowerCase()) {
        'monthly' ||
        'month' ||
        'per month' ||
        'মাসিক' ||
        'মাস' => context.tr('per month', 'প্রতি মাসে'),
        'weekly' ||
        'week' ||
        'per week' ||
        'সাপ্তাহিক' ||
        'সপ্তাহ' => context.tr('per week', 'প্রতি সপ্তাহে'),
        'daily' ||
        'day' ||
        'per day' ||
        'দৈনিক' ||
        'দিন' => context.tr('per day', 'প্রতি দিনে'),
        _ => _post.rentPeriod,
      };

  String _availability(BuildContext context) {
    final post = _post;
    if (!post.isAvailable || !ToLetPost.isSearchableStatus(post.status)) {
      return context.tr('Currently unavailable', 'এখন ভাড়ার জন্য খালি নেই');
    }
    if (post.availableNow == true) {
      return context.tr('Available now', 'এখন খালি');
    }
    final from = post.availableFrom;
    if (from != null) {
      final date =
          DateTime.tryParse(from) ??
          DateFormat('dd/MM/yyyy').tryParseStrict(from);
      final label = date == null
          ? from
          : MaterialLocalizations.of(context).formatMediumDate(date);
      return context.tr('Available from $label', '$label থেকে খালি');
    }
    return context.tr('Ask about availability', 'কবে খালি হবে, জেনে নিন');
  }

  String _tenantLabel(BuildContext context, String value) =>
      switch (value.trim().toLowerCase()) {
        'family' => context.tr('Family', 'ফ্যামিলি'),
        'bachelor' => context.tr('Bachelor', 'ব্যাচেলর'),
        'students' || 'student' => context.tr('Students', 'শিক্ষার্থী'),
        'couple' => context.tr('Couple', 'দম্পতি'),
        'any' => context.tr('Any tenant', 'সবার জন্য'),
        _ => value,
      };

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final theme = Theme.of(context);
    final call = _canContact && post.acceptsCalls;
    final chat = _canContact && post.acceptsChat;
    final numericRent = listingRentLabel(post.price);
    final chargeFormat = NumberFormat.decimalPattern('en');

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight:
                MediaQuery.sizeOf(context).width.clamp(0, 510) /
                ListingCoverFrame.aspectRatio,
            backgroundColor: AppColors.textDark,
            foregroundColor: Colors.white,
            title: widget.isPreview
                ? Text(context.tr('Preview', 'প্রিভিউ'))
                : null,
            actions: [
              if (!widget.isPreview &&
                  (!NativeSupabaseAuth.enabled || post.isAvailable) &&
                  (post.ownerId?.isNotEmpty ?? false) &&
                  AuthService.uid != post.ownerId)
                IconButton(
                  tooltip: context.tr('Report post', 'পোস্ট রিপোর্ট করুন'),
                  icon: const Icon(Icons.flag_outlined),
                  onPressed: () => showContentReport(
                    context,
                    target: ReportTarget.property,
                    targetId: post.id,
                  ),
                ),
            ],
            flexibleSpace: FlexibleSpaceBar(background: _gallery(context)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            sliver: SliverList.list(
              children: [
                Text(
                  post.category,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(post.title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: AppColors.primary,
                      size: 19,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        post.location,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _DetailsPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Rent', 'ভাড়া'),
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 7,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            numericRent ??
                                (post.price == 'Ask for price'
                                    ? context.tr(
                                        'Ask for rent',
                                        'ভাড়া জানতে চান',
                                      )
                                    : post.price),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: AppColors.primaryDark,
                            ),
                          ),
                          if (numericRent != null)
                            Text(
                              _rentPeriod(context),
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                      if (post.advance != null ||
                          post.serviceCharge != null) ...[
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 18,
                          runSpacing: 8,
                          children: [
                            if (post.advance != null)
                              Text(
                                context.tr(
                                  'Advance: ৳${chargeFormat.format(post.advance)}',
                                  'অগ্রিম ৳${chargeFormat.format(post.advance)}',
                                ),
                              ),
                            if (post.serviceCharge != null)
                              Text(
                                context.tr(
                                  'Service charge: ৳${chargeFormat.format(post.serviceCharge)}',
                                  'সার্ভিস চার্জ ৳${chargeFormat.format(post.serviceCharge)}',
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        _availability(context),
                        style: theme.textTheme.labelLarge,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _DetailsPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('At a glance', 'এক নজরে'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (post.bedrooms != null && post.bedrooms! > 0)
                            _fact(
                              Icons.bed_outlined,
                              context.tr(
                                '${post.bedrooms} bedrooms',
                                '${post.bedrooms} বেডরুম',
                              ),
                            ),
                          if (post.bathrooms != null && post.bathrooms! > 0)
                            _fact(
                              Icons.bathtub_outlined,
                              context.tr(
                                '${post.bathrooms} bathrooms',
                                '${post.bathrooms} বাথরুম',
                              ),
                            ),
                          if (post.areaSqft != null &&
                              post.areaSqft!.isFinite &&
                              post.areaSqft! > 0)
                            _fact(
                              Icons.square_foot_rounded,
                              '${chargeFormat.format(post.areaSqft)} ${post.areaUnit ?? context.tr('sq ft', 'বর্গফুট')}',
                            ),
                          if (post.floorNumber != null)
                            _fact(
                              Icons.stairs_outlined,
                              context.tr(
                                'Floor ${post.floorNumber}',
                                'তলা ${post.floorNumber}',
                              ),
                            ),
                          if (post.unitNumber != null)
                            _fact(
                              Icons.door_front_door_outlined,
                              context.tr(
                                'Unit ${post.unitNumber}',
                                'ইউনিট ${post.unitNumber}',
                              ),
                            ),
                          if (post.parkingSpaces != null &&
                              post.parkingSpaces! > 0)
                            _fact(
                              Icons.local_parking_outlined,
                              context.tr(
                                '${post.parkingSpaces} parking spaces',
                                '${post.parkingSpaces}টি পার্কিং',
                              ),
                            ),
                          if (post.balconies != null && post.balconies! > 0)
                            _fact(
                              Icons.balcony_outlined,
                              context.tr(
                                '${post.balconies} balconies',
                                '${post.balconies}টি বারান্দা',
                              ),
                            ),
                          if (post.furnishing != null)
                            _fact(Icons.chair_outlined, post.furnishing!),
                          if (post.audience != null)
                            _fact(
                              Icons.groups_outlined,
                              _tenantLabel(context, post.audience!),
                            ),
                          if (post.bedrooms == null &&
                              post.bathrooms == null &&
                              post.areaSqft == null &&
                              post.audience == null)
                            Text(post.category),
                        ],
                      ),
                    ],
                  ),
                ),
                if (post.videoUrl case final video?) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ListingVideoScreen(
                          source: video,
                          allowLocal: widget.isPreview,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: Text(
                      context.tr('Watch video tour', 'বাসার ভিডিও দেখুন'),
                    ),
                  ),
                ],
                if (post.amenities.isNotEmpty || post.features.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    context.tr('Features and amenities', 'বৈশিষ্ট্য ও সুবিধা'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final item in {...post.amenities, ...post.features})
                        Chip(label: Text(item)),
                    ],
                  ),
                ],
                if (post.propertyRules.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    context.tr('Property rules', 'বাসার নিয়ম'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final rule in post.propertyRules)
                        Chip(label: Text(rule)),
                    ],
                  ),
                ],
                if (post.description?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 18),
                  Text(
                    context.tr('About this property', 'বাসার বিস্তারিত'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 7),
                  Text(post.description!, style: theme.textTheme.bodyLarge),
                ],
                const SizedBox(height: 18),
                _DetailsPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Location', 'লোকেশন'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(post.location, style: theme.textTheme.bodyMedium),
                      if (post.hasLocation) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _openMap,
                          icon: const Icon(Icons.map_outlined),
                          label: Text(
                            context.tr(
                              'View on Barikoi',
                              'Barikoi ম্যাপে দেখুন',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (post.ownerId?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 16),
                  _DetailsPanel(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        foregroundImage:
                            post.ownerPhotoUrl?.trim().isNotEmpty == true
                            ? NetworkImage(post.ownerPhotoUrl!)
                            : null,
                        onForegroundImageError:
                            post.ownerPhotoUrl?.trim().isNotEmpty == true
                            ? (_, _) {}
                            : null,
                        child: const Icon(Icons.person_outline),
                      ),
                      title: Text(
                        post.ownerName?.trim().isNotEmpty == true
                            ? post.ownerName!
                            : 'Griyo User',
                      ),
                      subtitle: Text(context.tr('Listed by', 'পোস্ট করেছেন')),
                      trailing: NativeSupabaseAuth.enabled
                          ? null
                          : const Icon(Icons.chevron_right),
                      onTap: widget.isPreview || NativeSupabaseAuth.enabled
                          ? null
                          : () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ProfileScreen(userId: post.ownerId),
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: widget.isPreview
          ? _previewBar(context)
          : call || chat
          ? _contactBar(context, call, chat)
          : null,
    );
  }

  Widget _fact(IconData icon, String label) => Chip(
    avatar: Icon(icon, size: 18, color: AppColors.primaryDark),
    label: Text(label),
    backgroundColor: AppColors.primarySoft,
    side: BorderSide.none,
  );

  Widget _gallery(BuildContext context) {
    final images = _post.imageUrls;
    if (images.isEmpty) {
      return const ColoredBox(
        color: AppColors.primaryLight,
        child: Center(
          child: Icon(
            Icons.home_work_outlined,
            color: AppColors.primary,
            size: 58,
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: AppColors.textDark,
          child: PageView.builder(
            key: ValueKey(_post.id),
            itemCount: images.length,
            onPageChanged: (index) => setState(() => _imageIndex = index),
            itemBuilder: (_, index) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openGallery(index),
              child: ListingImage(
                source: images[index],
                cacheWidth: 1080,
                frame: index == 0 ? _post.coverFrame : null,
                allowLocal: widget.isPreview,
                fit: index == 0 && _post.coverFrame == null
                    ? BoxFit.cover
                    : BoxFit.contain,
              ),
            ),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 96,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x88000000), Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 10,
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xBD17142A),
              foregroundColor: Colors.white,
            ),
            onPressed: () =>
                _openGallery(_imageIndex.clamp(0, images.length - 1)),
            icon: const Icon(Icons.fullscreen),
            label: Text('${_imageIndex + 1} / ${images.length}'),
          ),
        ),
      ],
    );
  }

  void _openGallery(int index) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => ListingPhotoGallery(
        images: _post.imageUrls,
        initialIndex: index,
        allowLocal: widget.isPreview,
      ),
    ),
  );

  Widget _previewBar(BuildContext context) => Material(
    color: AppColors.surface,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Back to form', 'ফর্মে ফিরুন')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                widget.editingPreview
                    ? context.tr('Save changes', 'পরিবর্তন সেভ করুন')
                    : context.tr('Publish post', 'পোস্ট প্রকাশ করুন'),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _contactBar(BuildContext context, bool call, bool chat) {
    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Row(
          children: [
            if (chat)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openingChat ? null : _messageOwner,
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: Text(
                    _openingChat
                        ? context.tr('Opening…', 'খুলছে…')
                        : 'Griyo Chat',
                  ),
                ),
              ),
            if (chat && call) const SizedBox(width: 10),
            if (call)
              Expanded(
                child: FilledButton.icon(
                  onPressed: _callOwner,
                  icon: const Icon(Icons.call_outlined),
                  label: Text(context.tr('Call', 'কল করুন')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailsPanel extends StatelessWidget {
  const _DetailsPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: AppColors.border),
      borderRadius: BorderRadius.circular(18),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}
