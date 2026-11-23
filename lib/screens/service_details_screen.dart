import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../services/message_service.dart';
import '../services/user_activity_service.dart';
import '../theme/app_colors.dart';
import 'login_screen.dart';
import 'message_screen.dart';
import 'service_provider_profile_screen.dart';

class ServiceDetailsScreen extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> data;

  const ServiceDetailsScreen({
    super.key,
    required this.postId,
    required this.data,
  });

  @override
  State<ServiceDetailsScreen> createState() => _ServiceDetailsScreenState();
}

class _ServiceDetailsScreenState extends State<ServiceDetailsScreen> {
  bool _startingChat = false;
  int _currentImageIndex = 0;
  final PageController _pageController = PageController();

  Map<String, dynamic> get data => widget.data;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recordOpen();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _text(String key, {String fallback = ''}) {
    final value = data[key];
    if (value == null) return fallback;

    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String get _providerId => _text('providerId', fallback: _text('userId'));

  String get _providerName => _text(
    'providerName',
    fallback: _text('userName', fallback: 'Griyo Service Provider'),
  );

  String? get _providerPhoto {
    final value = _text('providerPhotoUrl', fallback: _text('userPhotoUrl'));

    return value.isEmpty ? null : value;
  }

  String get _title => _text('title', fallback: 'Home Service');

  String get _category => _text('category', fallback: 'Home Service');

  String get _serviceArea =>
      _text('serviceArea', fallback: 'Service area not specified');

  String get _experience => _text('experience', fallback: 'Not specified');

  String get _description => _text('description');

  bool get _isOwnPost {
    final uid = AuthService.uid;

    return uid != null &&
        uid.isNotEmpty &&
        _providerId.isNotEmpty &&
        uid == _providerId;
  }

  Map<String, dynamic> get _availability {
    final value = data['availability'];

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  String get _availabilityText {
    final value = (_availability['time'] ?? data['availabilityText'] ?? '')
        .toString()
        .trim();

    return value.isEmpty ? 'Contact provider' : value;
  }

  bool get _emergencyService {
    final nested = _availability['emergencyService'];
    final direct = data['emergencyService'];

    if (nested is bool) return nested;
    if (direct is bool) return direct;

    return false;
  }

  String get _phone {
    final contact = data['contact'];

    if (contact is Map) {
      final value = contact['phone'];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return _text('contactNumber', fallback: _text('providerPhone'));
  }

  List<String> get _contactMethods {
    final contact = data['contact'];

    if (contact is Map && contact['methods'] is Iterable) {
      return (contact['methods'] as Iterable)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final value = data['contactMethods'];

    if (value is Iterable) {
      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return const ['Call', 'Griyo Chat'];
  }

  List<String> get _images {
    final candidates = [data['imageUrls'], data['images'], data['photos']];

    for (final candidate in candidates) {
      if (candidate is Iterable) {
        final result = candidate
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();

        if (result.isNotEmpty) {
          return result;
        }
      }
    }

    final single = (data['imageUrl'] ?? data['photoUrl'] ?? '')
        .toString()
        .trim();

    return single.isEmpty ? const [] : [single];
  }

  int get _ratingCount {
    final value = data['reviewCount'];

    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double get _rating {
    final value = data['rating'];

    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int get _completedJobs {
    final value = data['completedJobs'];

    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool get _isVerified {
    return data['verified'] == true ||
        data['providerVerified'] == true ||
        data['phoneVerified'] == true;
  }

  bool get _callAllowed {
    if (_isOwnPost || _phone.isEmpty) return false;

    if (_contactMethods.isEmpty) return true;

    return _contactMethods.any((method) => method.toLowerCase() == 'call');
  }

  bool get _chatAllowed {
    if (_isOwnPost || _providerId.isEmpty) return false;

    if (_contactMethods.isEmpty) return true;

    return _contactMethods.any((method) {
      final value = method.toLowerCase();
      return value == 'griyo chat' || value == 'chat';
    });
  }

  Future<void> _recordOpen() async {
    UserActivityService.recordPostView(
      postId: widget.postId,
      postType: 'service',
      title: _title,
      category: _category,
      location: _serviceArea,
    );

    try {
      await FirebaseFirestore.instance
          .collection('service_posts')
          .doc(widget.postId)
          .update({'viewCount': FieldValue.increment(1)});
    } catch (_) {
      // Analytics must never block the details page.
    }
  }

  Future<void> _callProvider() async {
    if (!_callAllowed) return;

    final uri = Uri(scheme: 'tel', path: _phone);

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

  Future<void> _startChat() async {
    if (!_chatAllowed || _startingChat) return;

    setState(() {
      _startingChat = true;
    });

    try {
      final conversationId = await MessageService.createConversation(
        otherUserId: _providerId,
        postId: widget.postId,
        postTitle: _title,
        postImage: _images.isNotEmpty ? _images.first : null,
        postLocation: _serviceArea,
        postPrice: '',
        type: 'service',
      );

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: _title,
            otherUserId: _providerId,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Griyo Chat শুরু করা যায়নি। আবার চেষ্টা করুন।'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _startingChat = false;
        });
      }
    }
  }

  Future<void> _reportPost() => showContentReport(
    context,
    target: ReportTarget.service,
    targetId: widget.postId,
  );

  @override
  Widget build(BuildContext context) {
    final status = _text('status', fallback: 'active').toLowerCase();

    final active = status == 'active' || status == 'published';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        scrolledUnderElevation: .6,
        title: const Text(
          'Service Details',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!_isOwnPost)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                if (value == 'report') {
                  _reportPost();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      const Icon(Icons.flag_outlined, size: 19),
                      const SizedBox(width: 10),
                      Text(
                        context.tr('Report service', 'সার্ভিস রিপোর্ট করুন'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          if (_images.isNotEmpty) SliverToBoxAdapter(child: _buildGallery()),
          SliverToBoxAdapter(child: _buildHero(active: active)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildProviderCard(),
                  const SizedBox(height: 18),
                  _sectionCard(
                    title: 'Service information',
                    icon: Icons.home_repair_service_outlined,
                    child: Column(
                      children: [
                        _detailRow(
                          icon: Icons.category_outlined,
                          label: 'Category',
                          value: _category,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.location_on_outlined,
                          label: 'Service area',
                          value: _serviceArea,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.schedule_outlined,
                          label: 'Availability',
                          value: _availabilityText,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.workspace_premium_outlined,
                          label: 'Experience',
                          value: _experience,
                        ),
                        if (_emergencyService) ...[
                          _detailDivider(),
                          _detailRow(
                            icon: Icons.bolt_rounded,
                            label: 'Emergency service',
                            value: 'Available',
                            valueColor: AppColors.success,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionCard(
                    title: 'About this service',
                    icon: Icons.notes_rounded,
                    child: Text(
                      _description.isEmpty
                          ? 'No additional description was provided.'
                          : _description,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.6,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildContactPreferenceCard(),
                  if (_rating > 0 ||
                      _ratingCount > 0 ||
                      _completedJobs > 0) ...[
                    const SizedBox(height: 18),
                    _buildTrustStats(),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: active || _isOwnPost ? _buildBottomActions() : null,
    );
  }

  Widget _buildGallery() {
    return SizedBox(
      height: 235,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _images.length,
            onPageChanged: (index) {
              setState(() {
                _currentImageIndex = index;
              });
            },
            itemBuilder: (_, index) {
              return Image.network(
                _images[index],
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) {
                  if (progress == null) {
                    return child;
                  }

                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                },
                errorBuilder: (_, _, _) {
                  return Container(
                    color: AppColors.primaryLight,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.image_not_supported_outlined,
                      size: 46,
                      color: AppColors.primary,
                    ),
                  );
                },
              );
            },
          ),
          if (_images.length > 1)
            Positioned(
              right: 14,
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .58),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_currentImageIndex + 1}/${_images.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHero({required bool active}) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.home_repair_service_rounded,
                  color: AppColors.primary,
                  size: 27,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: const Text(
                            'HOME SERVICE',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? AppColors.successSoft
                                : AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            active ? 'AVAILABLE' : 'UNAVAILABLE',
                            style: TextStyle(
                              color: active
                                  ? AppColors.success
                                  : AppColors.textMuted,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      _title,
                      style: const TextStyle(
                        fontSize: 21,
                        height: 1.22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textDark,
                        letterSpacing: -.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.location_on_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _serviceArea,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: const Color(0xFFF7FFFA),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFFD9F5E5)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available_outlined,
                  size: 21,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Booking',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr('Free', 'ফ্রি'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_emergencyService)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 15,
                          color: Color(0xFFF97316),
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Emergency',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF97316),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderCard() {
    final canOpenProfile = _providerId.isNotEmpty;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: canOpenProfile
            ? () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ServiceProviderProfileScreen(
                      providerId: _providerId,
                      seedData: data,
                    ),
                  ),
                );
              }
            : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: _providerPhoto == null
                    ? const Icon(
                        Icons.person_rounded,
                        color: AppColors.primary,
                        size: 28,
                      )
                    : Image.network(
                        _providerPhoto!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(
                              Icons.person_rounded,
                              color: AppColors.primary,
                              size: 28,
                            ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Service provider',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _providerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        if (_isVerified) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            color: AppColors.primary,
                            size: 17,
                          ),
                        ],
                      ],
                    ),
                    if (_rating > 0) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                          if (_ratingCount > 0)
                            Text(
                              ' ($_ratingCount)',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (_isOwnPost)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Text(
                    'Your service',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else if (canOpenProfile)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textLight,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrustStats() {
    final stats = <(IconData, String, String)>[];

    if (_rating > 0) {
      stats.add((Icons.star_rounded, _rating.toStringAsFixed(1), 'Rating'));
    }

    if (_ratingCount > 0) {
      stats.add((Icons.reviews_outlined, '$_ratingCount', 'Reviews'));
    }

    if (_completedJobs > 0) {
      stats.add((Icons.task_alt_rounded, '$_completedJobs', 'Jobs done'));
    }

    return _sectionCard(
      title: 'Provider trust',
      icon: Icons.verified_user_outlined,
      child: Row(
        children: List.generate(stats.length, (index) {
          final stat = stats[index];

          return Expanded(
            child: Container(
              margin: EdgeInsets.only(right: index == stats.length - 1 ? 0 : 8),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(stat.$1, size: 19, color: AppColors.primary),
                  const SizedBox(height: 5),
                  Text(
                    stat.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    stat.$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildContactPreferenceCard() {
    return _sectionCard(
      title: 'Contact preference',
      icon: Icons.contact_phone_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _contactMethods.map((method) {
              final isCall = method.toLowerCase() == 'call';

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isCall
                      ? AppColors.successSoft
                      : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCall
                          ? Icons.call_outlined
                          : Icons.chat_bubble_outline_rounded,
                      size: 16,
                      color: isCall ? AppColors.success : AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      method,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isCall ? AppColors.success : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          if (_phone.isNotEmpty && _callAllowed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.phone_outlined,
                  size: 17,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _phone,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: AppColors.primary),
              const SizedBox(width: 7),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFFF6F7FB),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: AppColors.textMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailDivider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 11),
      child: Divider(height: 1, color: AppColors.border),
    );
  }

  Widget _buildBottomActions() {
    if (_isOwnPost) {
      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Container(
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Text(
              'This is your service post',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: _providerId.isEmpty
                  ? null
                  : () async {
                      if (!AuthService.isSignedIn) {
                        await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        );
                      }
                      if (!mounted || !AuthService.isSignedIn) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ServiceProviderProfileScreen(
                            providerId: _providerId,
                            seedData: data,
                            openRequestOnStart: true,
                            initialServiceId: widget.postId,
                          ),
                        ),
                      );
                    },
              icon: const Icon(Icons.event_available_outlined),
              label: Text(context.tr('Request booking', 'বুকিং অনুরোধ করুন')),
            ),
            if (_chatAllowed || _callAllowed)
              Row(
                children: [
                  if (_chatAllowed)
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          onPressed: _chatAllowed && !_startingChat
                              ? _startChat
                              : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: BorderSide(
                              color: _chatAllowed
                                  ? AppColors.primary
                                  : AppColors.border,
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          icon: _startingChat
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                )
                              : const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 19,
                                ),
                          label: const Text(
                            'Griyo Chat',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  if (_chatAllowed && _callAllowed) const SizedBox(width: 10),
                  if (_callAllowed)
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _callAllowed ? _callProvider : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.textLight
                                .withValues(alpha: .35),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 19),
                          label: Text(
                            context.tr('Call', 'ফোন করুন'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
