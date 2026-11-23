import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../services/message_service.dart';
import '../services/user_activity_service.dart';
import '../theme/app_colors.dart';
import 'message_screen.dart';
import 'supabase_chat_screen.dart';
import 'profile_screen.dart';

class LookingForDetailsScreen extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> data;

  const LookingForDetailsScreen({
    super.key,
    required this.postId,
    required this.data,
  });

  @override
  State<LookingForDetailsScreen> createState() =>
      _LookingForDetailsScreenState();
}

class _LookingForDetailsScreenState extends State<LookingForDetailsScreen> {
  bool _startingChat = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recordOpen();
    });
  }

  Map<String, dynamic> get data => widget.data;

  String _text(String key, {String fallback = ''}) {
    final value = data[key];
    if (value == null) return fallback;

    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String get _userId {
    return _text('userId', fallback: _text('ownerId'));
  }

  bool get _isOwnPost {
    final uid = AuthService.uid;
    return uid != null &&
        uid.isNotEmpty &&
        _userId.isNotEmpty &&
        uid == _userId;
  }

  String get _title => _text('title', fallback: 'Looking for a home');

  String get _location => _text('location', fallback: 'Location not specified');

  String get _propertyType => _text(
    'propertyType',
    fallback: _text('lookingFor', fallback: 'Any home'),
  );

  String get _description => _text('description');

  String get _requesterName =>
      _text('userName', fallback: _text('displayName', fallback: 'Griyo User'));

  String? get _photoUrl {
    final value = _text('userPhotoUrl', fallback: _text('photoUrl'));

    return value.isEmpty ? null : value;
  }

  String get _phone {
    final direct = _text('contactNumber');

    if (direct.isNotEmpty) return direct;

    final contact = data['contact'];

    if (contact is Map) {
      final value = contact['phone'];
      if (value != null) {
        return value.toString().trim();
      }
    }

    return '';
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

  List<String> get _features {
    final value = data['features'];

    if (value is! Iterable) return const [];

    return value
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String get _budgetText {
    final min = _text('minBudget');
    final max = _text('maxBudget');

    if (min.isNotEmpty && max.isNotEmpty) {
      return '৳$min – ৳$max / month';
    }

    if (max.isNotEmpty) {
      return 'Up to ৳$max / month';
    }

    if (min.isNotEmpty) {
      return 'From ৳$min / month';
    }

    return 'Budget flexible';
  }

  bool get _callAllowed {
    if (_isOwnPost || _phone.isEmpty || _text('status') == 'closed') {
      return false;
    }

    if (_contactMethods.isEmpty) return true;

    return _contactMethods.any((method) => method.toLowerCase() == 'call');
  }

  bool get _chatAllowed {
    if (_isOwnPost || _userId.isEmpty || _text('status') == 'closed') {
      return false;
    }

    if (_contactMethods.isEmpty) return true;

    return _contactMethods.any(
      (method) =>
          method.toLowerCase() == 'griyo chat' ||
          method.toLowerCase() == 'chat',
    );
  }

  Future<void> _recordOpen() async {
    if (NativeSupabaseAuth.enabled) return;
    UserActivityService.recordPostView(
      postId: widget.postId,
      postType: 'looking_for',
      title: _title,
      category: _propertyType,
      location: _location,
    );

    try {
      await FirebaseFirestore.instance
          .collection('looking_for_posts')
          .doc(widget.postId)
          .update({'views': FieldValue.increment(1)});
    } catch (_) {
      // Analytics failure must never block the page.
    }
  }

  Future<void> _call() async {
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

  Future<void> _message() async {
    if (!_chatAllowed || _startingChat) return;

    setState(() {
      _startingChat = true;
    });

    try {
      if (NativeSupabaseAuth.enabled) {
        await openGriyoChat(context, 'looking_for', widget.postId);
        return;
      }
      final conversationId = await MessageService.createConversation(
        otherUserId: _userId,
        postId: widget.postId,
        postTitle: _title,
        postLocation: _location,
        postPrice: _budgetText,
        type: 'looking_for',
      );

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: _title,
            otherUserId: _userId,
          ),
        ),
      );
    } catch (error) {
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
    target: ReportTarget.lookingFor,
    targetId: widget.postId,
  );

  @override
  Widget build(BuildContext context) {
    final status = _text('status', fallback: 'active').toLowerCase();

    final isActive = status == 'active' || status == 'published';

    final bedrooms = _text('bedrooms', fallback: 'Any');

    final furnishing = _text('furnishing', fallback: 'Any');

    final preferredTenant = _text('preferredTenant', fallback: 'Any');

    final moveIn = _text('moveIn', fallback: 'Flexible');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        scrolledUnderElevation: 0.6,
        title: const Text(
          'Home Request',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!_isOwnPost &&
              (!NativeSupabaseAuth.enabled || _text('status') == 'active'))
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                if (value == 'report') {
                  _reportPost();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      const Icon(Icons.flag_outlined, size: 19),
                      const SizedBox(width: 10),
                      Text(
                        context.tr(
                          'Report request',
                          'বাসার চাহিদা রিপোর্ট করুন',
                        ),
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
          SliverToBoxAdapter(child: _buildHero(isActive: isActive)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildQuickFacts(
                    bedrooms: bedrooms,
                    furnishing: furnishing,
                    preferredTenant: preferredTenant,
                    moveIn: moveIn,
                  ),
                  const SizedBox(height: 18),
                  _buildRequesterCard(),
                  const SizedBox(height: 18),
                  _sectionCard(
                    title: 'Request details',
                    icon: Icons.fact_check_outlined,
                    child: Column(
                      children: [
                        _detailRow(
                          icon: Icons.home_work_outlined,
                          label: 'Property type',
                          value: _propertyType,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.location_on_outlined,
                          label: 'Preferred location',
                          value: _location,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.payments_outlined,
                          label: 'Monthly budget',
                          value: _budgetText,
                          valueColor: AppColors.accent,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.bed_outlined,
                          label: 'Bedrooms',
                          value: bedrooms,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.chair_outlined,
                          label: 'Furnishing',
                          value: furnishing,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.groups_2_outlined,
                          label: 'Preferred tenant',
                          value: preferredTenant,
                        ),
                        _detailDivider(),
                        _detailRow(
                          icon: Icons.event_available_outlined,
                          label: 'Move in',
                          value: moveIn,
                        ),
                      ],
                    ),
                  ),
                  if (_features.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _sectionCard(
                      title: 'Required features',
                      icon: Icons.auto_awesome_outlined,
                      child: _buildFeatures(),
                    ),
                  ],
                  const SizedBox(height: 18),
                  _sectionCard(
                    title: 'Description',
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
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomActions(),
    );
  }

  Widget _buildHero({required bool isActive}) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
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
                  color: const Color(0xFFEAF8F0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.manage_search_rounded,
                  size: 27,
                  color: AppColors.success,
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
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: const Text(
                            'LOOKING FOR',
                            style: TextStyle(
                              color: AppColors.success,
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
                            color: isActive
                                ? AppColors.primaryLight
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            isActive ? 'ACTIVE' : 'CLOSED',
                            style: TextStyle(
                              color: isActive
                                  ? AppColors.primary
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
          const SizedBox(height: 16),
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
                  _location,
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
                  Icons.account_balance_wallet_outlined,
                  size: 21,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Preferred budget',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _budgetText,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: AppColors.accent,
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

  Widget _buildQuickFacts({
    required String bedrooms,
    required String furnishing,
    required String preferredTenant,
    required String moveIn,
  }) {
    final facts = [
      (Icons.home_work_outlined, _propertyType, 'Type'),
      (Icons.bed_outlined, bedrooms, 'Bedrooms'),
      (Icons.chair_outlined, furnishing, 'Furnishing'),
      (Icons.event_available_outlined, moveIn, 'Move-in'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: facts.map((fact) {
            return SizedBox(
              width: width,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 35,
                      height: 35,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(fact.$1, color: AppColors.primary, size: 18),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fact.$3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            fact.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRequesterCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: NativeSupabaseAuth.enabled || _userId.isEmpty
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(userId: _userId),
                  ),
                );
              },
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
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: _photoUrl == null
                    ? const Icon(
                        Icons.person_rounded,
                        color: AppColors.primary,
                        size: 27,
                      )
                    : Image.network(
                        _photoUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.person_rounded,
                          color: AppColors.primary,
                          size: 27,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Request posted by',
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
                            _requesterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        if (data['phoneVerified'] == true ||
                            data['verified'] == true) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ],
                      ],
                    ),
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
                    'Your post',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else if (_userId.isNotEmpty)
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 15,
                  color: AppColors.textLight,
                ),
            ],
          ),
        ),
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

  Widget _buildFeatures() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _features.map((feature) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_featureIcon(feature), size: 15, color: AppColors.primary),
              const SizedBox(width: 5),
              Text(
                feature,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.chipText,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  IconData _featureIcon(String feature) {
    final value = feature.toLowerCase();

    if (value.contains('bath')) {
      return Icons.bathtub_outlined;
    }

    if (value.contains('balcony')) {
      return Icons.balcony_outlined;
    }

    if (value.contains('parking')) {
      return Icons.local_parking_outlined;
    }

    if (value.contains('lift')) {
      return Icons.elevator_outlined;
    }

    if (value.contains('gas')) {
      return Icons.local_fire_department_outlined;
    }

    if (value.contains('water')) {
      return Icons.water_drop_outlined;
    }

    if (value.contains('wi-fi') || value.contains('wifi')) {
      return Icons.wifi_rounded;
    }

    if (value.contains('security')) {
      return Icons.security_outlined;
    }

    if (value.contains('cctv')) {
      return Icons.videocam_outlined;
    }

    if (value.contains('generator')) {
      return Icons.electrical_services_outlined;
    }

    if (value.contains('furnished')) {
      return Icons.chair_outlined;
    }

    if (value.contains('pet')) {
      return Icons.pets_outlined;
    }

    return Icons.check_circle_outline_rounded;
  }

  Widget _buildContactPreferenceCard() {
    return _sectionCard(
      title: 'Contact preference',
      icon: Icons.contact_phone_outlined,
      child: Column(
        children: [
          if (_contactMethods.isEmpty)
            const Text(
              'No contact preference specified.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            )
          else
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
                        ? const Color(0xFFF0FDF4)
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
              'This is your home request',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    if (NativeSupabaseAuth.enabled && !_callAllowed && !_chatAllowed) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            if (!NativeSupabaseAuth.enabled || _chatAllowed)
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: _chatAllowed && !_startingChat ? _message : null,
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
            if (!NativeSupabaseAuth.enabled || (_chatAllowed && _callAllowed))
              const SizedBox(width: 10),
            if (!NativeSupabaseAuth.enabled || _callAllowed)
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _callAllowed ? _call : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      disabledBackgroundColor: AppColors.textLight.withValues(
                        alpha: .35,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: const Icon(Icons.call_rounded, size: 19),
                    label: const Text(
                      'Call',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
