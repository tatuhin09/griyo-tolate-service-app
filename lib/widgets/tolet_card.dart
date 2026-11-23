import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:share_plus/share_plus.dart';

import '../models/listing_cover_frame.dart';
import '../models/tolet_post.dart';
import '../services/saved_service.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import 'content_report.dart';
import '../theme/app_colors.dart';

import 'listing_images.dart';

class ToLetCard extends StatefulWidget {
  final ToLetPost post;
  final VoidCallback? onTap;

  const ToLetCard({super.key, required this.post, this.onTap});

  @override
  State<ToLetCard> createState() => _ToLetCardState();
}

class _ToLetCardState extends State<ToLetCard> {
  Future<void> _toggleSaved() async {
    try {
      final saved = await SavedService.toggleSaved(
        postId: widget.post.id,
        postData: widget.post.toMap(includeServerTimestamp: false),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? context.tr(
                    'Saved to your shortlist',
                    'সংরক্ষিত তালিকায় যোগ হয়েছে',
                  )
                : context.tr(
                    'Removed from saved',
                    'সংরক্ষিত তালিকা থেকে সরানো হয়েছে',
                  ),
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Could not save this post.', 'সংরক্ষণ করা যায়নি।'),
          ),
        ),
      );
    }
  }

  Future<void> _sharePost() async {
    final post = widget.post;
    await SharePlus.instance.share(
      ShareParams(
        text:
            '''
${post.title}

📍 ${post.location}
💰 ৳ ${post.price}/মাস
🏠 ${post.category}

Griyo - Find. Connect. Move In.
''',
      ),
    );
  }

  void _showMoreOptions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.post.ownerId != AuthService.uid)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(
                      context.tr(
                        'Report this property',
                        'পোস্টটি রিপোর্ট করুন',
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      if (mounted) {
                        showContentReport(
                          this.context,
                          target: ReportTarget.property,
                          targetId: widget.post.id,
                        );
                      }
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.ios_share_rounded),
                  title: Text(context.tr('Share property', 'পোস্ট শেয়ার করুন')),
                  onTap: () {
                    Navigator.pop(context);
                    _sharePost();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.045),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_buildImageSection(post), _buildDetailsSection(post)],
          ),
        ),
      ),
    );
  }

  Widget _buildImageSection(ToLetPost post) {
    final imageUrl = post.imageUrls.isNotEmpty ? post.imageUrls.first : '';

    return AspectRatio(
      aspectRatio: ListingCoverFrame.aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          imageUrl.isEmpty
              ? _imagePlaceholder()
              : ListingImage(
                  source: imageUrl,
                  frame: post.coverFrame,
                  cacheWidth: 1440,
                ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x1A000000), Color(0x52000000)],
                stops: [0.45, 1],
              ),
            ),
          ),
          if (imageUrl.isNotEmpty)
            Positioned.fill(
              child: Semantics(
                button: true,
                label: context.tr('View full photos', 'পূর্ণ ছবি দেখুন'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ListingPhotoGallery(images: post.imageUrls),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 13,
            top: 13,
            child: Row(
              children: [
                if (post.isFeatured)
                  _badge(
                    icon: Icons.star_rounded,
                    label: context.tr('Featured', 'ফিচার্ড'),
                    foreground: AppColors.primaryDark,
                  ),
                if (post.isFeatured && (post.isVerified || post.isAvailable))
                  const SizedBox(width: 6),
                if (post.isVerified)
                  _badge(
                    icon: Icons.verified_rounded,
                    label: context.tr('Verified', 'যাচাই করা'),
                    foreground: AppColors.primaryDark,
                  )
                else if (post.isAvailable)
                  _badge(
                    icon: Icons.bolt_rounded,
                    label: context.tr('Available', 'খালি আছে'),
                    foreground: AppColors.success,
                  ),
              ],
            ),
          ),
          Positioned(
            top: 11,
            right: 11,
            child: StreamBuilder<bool>(
              stream: SavedService.isSavedStream(post.id),
              builder: (context, snapshot) {
                final saved = snapshot.data ?? false;
                return Material(
                  color: Colors.white.withValues(alpha: 0.96),
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: _toggleSaved,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 39,
                      height: 39,
                      child: Icon(
                        saved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 21,
                        color: saved ? AppColors.primary : AppColors.textDark,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (post.imageUrls.length > 1)
            Positioned(
              right: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.photo_library_outlined,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${post.imageUrls.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailsSection(ToLetPost post) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  post.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    height: 1.3,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textDark,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _compactCategory(post.category),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  post.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '৳ ${post.price}',
                style: const TextStyle(
                  fontSize: 20,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: AppColors.accent,
                  letterSpacing: -0.35,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 1),
                child: Text(
                  switch (post.rentPeriod.trim().toLowerCase()) {
                    'daily' ||
                    'day' ||
                    'দৈনিক' ||
                    'দিন' => context.tr('/day', '/দিন'),
                    'weekly' ||
                    'week' ||
                    'সাপ্তাহিক' ||
                    'সপ্তাহ' => context.tr('/week', '/সপ্তাহ'),
                    'monthly' ||
                    'month' ||
                    'মাসিক' ||
                    'মাস' ||
                    'per month' => context.tr('/month', '/মাস'),
                    _ => '',
                  },
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          _buildPropertyInfo(post),
          if (post.amenities.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildAmenities(post.amenities),
          ],
          const SizedBox(height: 13),
          const Divider(),
          const SizedBox(height: 11),
          Row(
            children: [
              _ownerAvatar(post),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.ownerName?.isNotEmpty == true
                          ? post.ownerName!
                          : 'Griyo User',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _postedText(post.createdAt),
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _actionButton(icon: Icons.ios_share_rounded, onTap: _sharePost),
              const SizedBox(width: 2),
              _actionButton(
                icon: Icons.more_horiz_rounded,
                onTap: _showMoreOptions,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPropertyInfo(ToLetPost post) {
    final items = <Widget>[];

    if (post.bedrooms != null) {
      items.add(
        _infoItem(
          Icons.bed_outlined,
          context.tr('${post.bedrooms} Bed', '${post.bedrooms} বেডরুম'),
        ),
      );
    }
    if (post.bathrooms != null) {
      items.add(
        _infoItem(
          Icons.bathtub_outlined,
          context.tr('${post.bathrooms} Bath', '${post.bathrooms} বাথরুম'),
        ),
      );
    }
    if (post.areaSqft != null) {
      items.add(
        _infoItem(
          Icons.square_foot_rounded,
          context.tr(
            '${post.areaSqft!.toStringAsFixed(0)} sqft',
            '${post.areaSqft!.toStringAsFixed(0)} বর্গফুট',
          ),
        ),
      );
    }
    if (post.audience?.isNotEmpty == true) {
      items.add(_infoItem(Icons.people_outline_rounded, post.audience!));
    }

    if (items.isEmpty) {
      items.add(_infoItem(Icons.home_work_outlined, post.category));
      items.add(
        _infoItem(
          post.isAvailable
              ? Icons.check_circle_outline_rounded
              : Icons.schedule_rounded,
          post.isAvailable
              ? context.tr('Available', 'খালি আছে')
              : context.tr('Booked', 'বুক করা হয়েছে'),
        ),
      );
    }

    return Wrap(spacing: 7, runSpacing: 7, children: items);
  }

  Widget _infoItem(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textBody,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmenities(List<String> amenities) {
    final visible = amenities.take(2).toList();
    final extra = amenities.length - visible.length;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ...visible.map(
          (item) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              item,
              style: const TextStyle(
                fontSize: 9.5,
                color: AppColors.chipText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (extra > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '+$extra more',
              style: const TextStyle(
                fontSize: 9.5,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  Widget _ownerAvatar(ToLetPost post) {
    if (post.ownerPhotoUrl?.isNotEmpty == true) {
      return CircleAvatar(
        radius: 15,
        backgroundImage: NetworkImage(post.ownerPhotoUrl!),
      );
    }

    return const CircleAvatar(
      radius: 15,
      backgroundColor: AppColors.primaryLight,
      child: Icon(
        Icons.person_outline_rounded,
        size: 17,
        color: AppColors.primary,
      ),
    );
  }

  Widget _actionButton({required IconData icon, required VoidCallback onTap}) {
    return IconButton(
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      style: IconButton.styleFrom(backgroundColor: AppColors.surfaceMuted),
      icon: Icon(icon, size: 17.5, color: AppColors.textMuted),
    );
  }

  Widget _badge({
    required IconData icon,
    required String label,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 9,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactCategory(String category) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 96),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        category,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 9.5,
          color: AppColors.chipText,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      color: AppColors.surfaceMuted,
      child: const Center(
        child: Icon(
          Icons.home_work_outlined,
          size: 50,
          color: AppColors.textLight,
        ),
      ),
    );
  }

  String _postedText(DateTime? date) {
    if (date == null) {
      return context.tr('Recently posted', 'সম্প্রতি পোস্ট করা হয়েছে');
    }

    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return context.tr('Just now', 'এইমাত্র');
    if (difference.inMinutes < 60) {
      return context.tr(
        '${difference.inMinutes}m ago',
        '${difference.inMinutes} মিনিট আগে',
      );
    }
    if (difference.inHours < 24) {
      return context.tr(
        '${difference.inHours}h ago',
        '${difference.inHours} ঘণ্টা আগে',
      );
    }
    if (difference.inDays < 7) {
      return context.tr(
        '${difference.inDays}d ago',
        '${difference.inDays} দিন আগে',
      );
    }
    return context.tr('Recently posted', 'সম্প্রতি পোস্ট করা হয়েছে');
  }
}
