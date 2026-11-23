import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../models/tolet_post.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../services/message_service.dart';
import '../services/provider_account_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';
import '../widgets/listing_images.dart';
import 'add_post_screen.dart';
import 'details_screen.dart';
import 'edit_user_profile_screen.dart';
import 'login_screen.dart';
import 'looking_for_details_screen.dart';
import 'message_screen.dart';
import 'notifications_screen.dart';
import 'profile_settings_screen.dart';
import 'provider_center_screen.dart';
import 'saved_screen.dart';
import 'post_type_screen.dart';
import 'service_details_screen.dart';
import 'service_provider_profile_screen.dart';

enum _ProfileContentKind { property, lookingFor, service }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.userId, this.publicPreview = false});

  final String? userId;
  final bool publicPreview;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _preparingProfile = false;
  bool _startingChat = false;
  bool _followBusy = false;

  String get _profileId {
    final requested = widget.userId?.trim() ?? '';
    return requested.isNotEmpty ? requested : AuthService.uid?.trim() ?? '';
  }

  bool get _isOwner {
    final uid = AuthService.uid?.trim() ?? '';
    return uid.isNotEmpty && uid == _profileId;
  }

  bool get _canManage => _isOwner && !widget.publicPreview;

  bool get _standalone =>
      (widget.userId?.trim().isNotEmpty ?? false) || widget.publicPreview;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isOwner) {
        _ensureProfile();
      } else {
        UserProfileService.recordProfileView(_profileId);
      }
    });
  }

  Future<void> _ensureProfile() async {
    if (_preparingProfile || !_isOwner) return;
    setState(() => _preparingProfile = true);

    try {
      await UserProfileService.ensureCurrentProfile();
    } catch (_) {
      _message('Profile প্রস্তুত করা যায়নি। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _preparingProfile = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Map<String, dynamic> _mergeOwnData(
    Map<String, dynamic> publicProfile,
    Map<String, dynamic> account,
  ) {
    final result = <String, dynamic>{...publicProfile};

    void fallback(String key, dynamic value) {
      final current = result[key]?.toString().trim() ?? '';
      if (current.isEmpty &&
          value != null &&
          value.toString().trim().isNotEmpty) {
        result[key] = value;
      }
    }

    fallback('displayName', account['displayName'] ?? AuthService.displayName);
    fallback('photoUrl', account['photoUrl'] ?? AuthService.photoUrl);
    result['phoneVerified'] =
        publicProfile['phoneVerified'] == true ||
        account['phoneVerified'] == true ||
        (AuthService.currentUser?.phoneNumber ?? '').trim().isNotEmpty;

    return result;
  }

  Future<void> _openEdit(Map<String, dynamic> profile) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditUserProfileScreen(initialProfile: profile),
      ),
    );
  }

  void _openPreview() {
    final uid = AuthService.uid;
    if (uid == null || uid.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(userId: uid, publicPreview: true),
      ),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileSettingsScreen(onPreview: _openPreview),
      ),
    );
  }

  void _openProviderCenter() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProviderCenterScreen()),
    );
  }

  void _openProviderProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceProviderProfileScreen(providerId: _profileId),
      ),
    );
  }

  Future<void> _startChat(Map<String, dynamic> profile) async {
    if (_startingChat || _isOwner || profile['allowMessages'] == false) return;
    setState(() => _startingChat = true);

    final name = _profileText(profile, 'displayName', fallback: 'Griyo User');
    final photo = _profileText(profile, 'photoUrl');
    final location = _profileText(profile, 'location');

    try {
      final conversationId = await MessageService.createConversation(
        otherUserId: _profileId,
        postTitle: name,
        postImage: photo.isEmpty ? null : photo,
        postLocation: location.isEmpty ? null : location,
        type: 'profile',
      );

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: name,
            otherUserId: _profileId,
          ),
        ),
      );
    } catch (_) {
      _message('Griyo Chat শুরু করা যায়নি।');
    } finally {
      if (mounted) setState(() => _startingChat = false);
    }
  }

  Future<void> _toggleFollow() async {
    if (_followBusy || _isOwner) return;
    setState(() => _followBusy = true);

    try {
      await UserProfileService.toggleFollow(_profileId);
    } catch (_) {
      _message('Follow setting update করা যায়নি।');
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _shareProfile(Map<String, dynamic> profile) async {
    final name = _profileText(profile, 'displayName', fallback: 'Griyo User');
    final identity = _profileText(profile, 'professionalIdentity');
    final location = _profileText(profile, 'location');

    final details = [
      if (identity.isNotEmpty) identity,
      if (location.isNotEmpty) '📍 $location',
    ].join('\n');
    final extra = details.isEmpty ? '' : '$details\n';

    await SharePlus.instance.share(
      ShareParams(
        text:
            '$name\n${extra}View this profile on Griyo.\nProfile ID: $_profileId',
      ),
    );
  }

  Future<void> _showReportSheet() => showContentReport(
    context,
    target: ReportTarget.profile,
    targetId: _profileId,
  );

  Future<void> _handleMenu(String action, Map<String, dynamic> profile) async {
    switch (action) {
      case 'preview':
        _openPreview();
        break;
      case 'settings':
        _openSettings();
        break;
      case 'share':
        await _shareProfile(profile);
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: _profileId));
        _message('Profile ID copied.');
        break;
      case 'report':
        await _showReportSheet();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isSignedIn || _profileId.isEmpty) {
      return _signedOutState();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: UserProfileService.publicProfileStream(_profileId),
      builder: (context, profileSnapshot) {
        if (profileSnapshot.connectionState == ConnectionState.waiting &&
            !profileSnapshot.hasData) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (profileSnapshot.hasError) {
          final errorText = profileSnapshot.error.toString().toLowerCase();
          return _unavailableState(
            privateProfile:
                !_isOwner && errorText.contains('permission-denied'),
          );
        }

        final publicProfile = profileSnapshot.data?.data();

        if (publicProfile == null) {
          if (_isOwner) return _setupState();
          return _unavailableState(privateProfile: false);
        }

        if (!_isOwner) {
          return _profileBody(publicProfile, const {});
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: UserProfileService.accountStream(),
          builder: (context, accountSnapshot) {
            final account = accountSnapshot.data?.data() ?? const {};
            return _profileBody(_mergeOwnData(publicProfile, account), account);
          },
        );
      },
    );
  }

  Widget _profileBody(
    Map<String, dynamic> profile,
    Map<String, dynamic> account,
  ) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: UserProfileService.providerPublicProfileStream(_profileId),
      builder: (context, providerSnapshot) {
        final providerProfile = providerSnapshot.data?.data() ?? const {};
        final accountEnabled = ProviderAccountService.providerModeEnabledFrom(
          account,
        );
        final providerProfilePublished =
            providerProfile['enabled'] == true && (!_isOwner || accountEnabled);
        final providerEnabled = _isOwner
            ? accountEnabled
            : providerProfilePublished;

        return _profileScaffold(
          profile: profile,
          providerEnabled: providerEnabled,
          providerProfilePublished: providerProfilePublished,
        );
      },
    );
  }

  Widget _profileScaffold({
    required Map<String, dynamic> profile,
    required bool providerEnabled,
    required bool providerProfilePublished,
  }) {
    final name = _profileText(profile, 'displayName', fallback: 'Griyo User');

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              automaticallyImplyLeading: false,
              expandedHeight: 210,
              backgroundColor: AppColors.primaryDark,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              leading: _standalone
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: _headerIconButton(
                        icon: Icons.arrow_back_rounded,
                        onTap: () => Navigator.maybePop(context),
                      ),
                    )
                  : null,
              title: Text(
                _canManage ? 'My Profile' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              actions: [
                if (_canManage)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: _headerIconButton(
                      icon: Icons.notifications_none_rounded,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const NotificationsScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 10, 8),
                  child: PopupMenuButton<String>(
                    tooltip: 'More options',
                    onSelected: (value) => _handleMenu(value, profile),
                    itemBuilder: (_) => _menuItems(),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .22),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.more_horiz_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    _cover(profile),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x660F172A), Color(0x330F172A)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _identitySection(
                profile: profile,
                providerEnabled: providerEnabled,
                providerProfilePublished: providerProfilePublished,
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _ProfileTabsDelegate(
                const TabBar(
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textMuted,
                  indicatorColor: AppColors.primary,
                  indicatorWeight: 3,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: [
                    Tab(
                      icon: Icon(Icons.home_work_outlined),
                      text: 'Properties',
                    ),
                    Tab(
                      icon: Icon(Icons.travel_explore_rounded),
                      text: 'Looking For',
                    ),
                  ],
                ),
              ),
            ),
          ],
          body: TabBarView(
            children: [
              _ProfileContentList(
                userId: _profileId,
                kind: _ProfileContentKind.property,
                canManage: _canManage,
                visible: _canManage || profile['showActiveListings'] != false,
              ),
              _ProfileContentList(
                userId: _profileId,
                kind: _ProfileContentKind.lookingFor,
                canManage: _canManage,
                visible: _canManage || profile['showLookingForPosts'] != false,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<String>> _menuItems() {
    if (_canManage) {
      return [
        PopupMenuItem(
          value: 'preview',
          child: _MenuLabel(
            icon: Icons.visibility_outlined,
            label: context.tr('Public preview', 'পাবলিক প্রিভিউ'),
          ),
        ),
        PopupMenuItem(
          value: 'settings',
          child: _MenuLabel(
            icon: Icons.settings_outlined,
            label: context.tr('Settings & privacy', 'সেটিংস ও গোপনীয়তা'),
          ),
        ),
        PopupMenuItem(
          value: 'share',
          child: _MenuLabel(
            icon: Icons.ios_share_outlined,
            label: context.tr('Share profile', 'প্রোফাইল শেয়ার করুন'),
          ),
        ),
        PopupMenuItem(
          value: 'copy',
          child: _MenuLabel(
            icon: Icons.copy_rounded,
            label: context.tr('Copy profile ID', 'প্রোফাইল আইডি কপি করুন'),
          ),
        ),
      ];
    }

    if (widget.publicPreview) {
      return [
        PopupMenuItem(
          value: 'share',
          child: _MenuLabel(
            icon: Icons.ios_share_outlined,
            label: context.tr('Share profile', 'প্রোফাইল শেয়ার করুন'),
          ),
        ),
        PopupMenuItem(
          value: 'copy',
          child: _MenuLabel(
            icon: Icons.copy_rounded,
            label: context.tr('Copy profile ID', 'প্রোফাইল আইডি কপি করুন'),
          ),
        ),
      ];
    }

    return [
      PopupMenuItem(
        value: 'share',
        child: _MenuLabel(
          icon: Icons.ios_share_outlined,
          label: context.tr('Share profile', 'প্রোফাইল শেয়ার করুন'),
        ),
      ),
      PopupMenuItem(
        value: 'copy',
        child: _MenuLabel(
          icon: Icons.copy_rounded,
          label: context.tr('Copy profile ID', 'প্রোফাইল আইডি কপি করুন'),
        ),
      ),
      PopupMenuDivider(),
      PopupMenuItem(
        value: 'report',
        child: _MenuLabel(
          icon: Icons.flag_outlined,
          label: context.tr('Report profile', 'প্রোফাইল রিপোর্ট করুন'),
          danger: true,
        ),
      ),
    ];
  }

  Widget _identitySection({
    required Map<String, dynamic> profile,
    required bool providerEnabled,
    required bool providerProfilePublished,
  }) {
    final name = _profileText(profile, 'displayName', fallback: 'Griyo User');
    final storedIdentity = _profileText(profile, 'professionalIdentity');
    final identity = storedIdentity == 'Service Provider' ? '' : storedIdentity;
    final location = _profileText(profile, 'location');
    final bio = _profileText(profile, 'bio');
    final phoneVerified = profile['phoneVerified'] == true;
    final profilePublic = profile['isProfilePublic'] != false;

    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: .05),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _profileAvatar(profile),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _profileNameBlock(
                        name: name,
                        identity: identity,
                        location: location,
                        phoneVerified: phoneVerified,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bio.isNotEmpty)
                      Text(
                        bio,
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      )
                    else if (_canManage)
                      InkWell(
                        onTap: () => _openEdit(profile),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text(
                            '+ Add something about yourself',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 18),
                    _profileMetrics(profile),
                    const SizedBox(height: 18),
                    _primaryActions(profile),
                    if (!_canManage && providerProfilePublished) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _openProviderProfile,
                          style: _outlinedButtonStyle(),
                          icon: const Icon(
                            Icons.home_repair_service_outlined,
                            size: 20,
                          ),
                          label: const Text('View Service Provider Profile'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (widget.publicPreview) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: profilePublic
                    ? AppColors.primaryLight
                    : const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: profilePublic
                      ? const Color(0xFFC7D2FE)
                      : const Color(0xFFFED7AA),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    profilePublic
                        ? Icons.visibility_outlined
                        : Icons.lock_outline_rounded,
                    color: profilePublic
                        ? AppColors.primary
                        : const Color(0xFFEA580C),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      profilePublic
                          ? 'Public preview — this is what other Griyo users see.'
                          : 'Preview only — other users cannot open this private profile.',
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_canManage) ...[
            if (providerEnabled) ...[
              const SizedBox(height: 12),
              _providerAccountCard(
                providerEnabled: true,
                providerProfilePublished: providerProfilePublished,
              ),
            ],
            const SizedBox(height: 12),
            _completionCard(profile),
            const SizedBox(height: 12),
            _quickActions(),
          ],
        ],
      ),
    );
  }

  Widget _profileNameBlock({
    required String name,
    required String identity,
    required String location,
    required bool phoneVerified,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 23,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (phoneVerified) ...[
              const SizedBox(width: 5),
              const Icon(
                Icons.verified_rounded,
                size: 20,
                color: AppColors.primary,
              ),
            ],
          ],
        ),
        if (identity.isNotEmpty || location.isNotEmpty) ...[
          const SizedBox(height: 9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              if (identity.isNotEmpty)
                _profileChip(icon: Icons.badge_outlined, label: identity),
              if (location.isNotEmpty)
                _profileChip(icon: Icons.location_on_outlined, label: location),
            ],
          ),
        ],
      ],
    );
  }

  Widget _profileMetrics(Map<String, dynamic> profile) {
    final showFollowers = _canManage || profile['showFollowerCounts'] != false;

    if (_canManage) {
      return Row(
        children: [
          Expanded(
            child: _PropertyLiveMetric(label: 'Properties', userId: _profileId),
          ),
          Expanded(
            child: _LiveMetric(
              label: 'Requests',
              stream: UserProfileService.homeRequestsStream(_profileId),
            ),
          ),
          Expanded(
            child: _LiveMetric(
              label: 'Followers',
              stream: UserProfileService.followersStream(_profileId),
            ),
          ),
          Expanded(
            child: _LiveMetric(
              label: 'Views',
              stream: UserProfileService.profileViewsStream(_profileId),
            ),
          ),
        ],
      );
    }

    if (showFollowers) {
      return Row(
        children: [
          Expanded(
            child: _PropertyLiveMetric(
              label: 'Listings',
              userId: _profileId,
              activeOnly: true,
            ),
          ),
          Expanded(
            child: _LiveMetric(
              label: 'Followers',
              stream: UserProfileService.followersStream(_profileId),
            ),
          ),
          Expanded(
            child: _LiveMetric(
              label: 'Following',
              stream: UserProfileService.followingStream(_profileId),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: _PropertyLiveMetric(
            label: 'Properties',
            userId: _profileId,
            activeOnly: true,
          ),
        ),
        Expanded(
          child: _LiveMetric(
            label: 'Requests',
            stream: UserProfileService.homeRequestsStream(_profileId),
            activeOnly: true,
          ),
        ),
      ],
    );
  }

  Widget _primaryActions(Map<String, dynamic> profile) {
    if (_canManage) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _openEdit(profile),
              style: _filledButtonStyle(),
              icon: const Icon(Icons.edit_outlined, size: 20),
              label: const Text('Edit Profile'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _openPreview,
              style: _outlinedButtonStyle(),
              icon: const Icon(Icons.visibility_outlined, size: 20),
              label: const Text('Public View'),
            ),
          ),
        ],
      );
    }

    if (widget.publicPreview) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => Navigator.maybePop(context),
          style: _outlinedButtonStyle(),
          icon: const Icon(Icons.close_rounded, size: 20),
          label: const Text('Exit Preview'),
        ),
      );
    }

    return StreamBuilder<bool>(
      stream: UserProfileService.isFollowingStream(_profileId),
      builder: (context, snapshot) {
        final following = snapshot.data == true;
        final allowMessages = profile['allowMessages'] != false;

        return Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _followBusy ? null : _toggleFollow,
                style: _filledButtonStyle(
                  background: following ? AppColors.primaryLight : null,
                  foreground: following ? AppColors.primary : null,
                ),
                icon: _followBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        following
                            ? Icons.person_remove_outlined
                            : Icons.person_add_alt_1_rounded,
                        size: 20,
                      ),
                label: Text(following ? 'Following' : 'Follow'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: !allowMessages || _startingChat
                    ? null
                    : () => _startChat(profile),
                style: _outlinedButtonStyle(),
                icon: _startingChat
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                label: Text(allowMessages ? 'Message' : 'Messages Off'),
              ),
            ),
          ],
        );
      },
    );
  }

  ButtonStyle _filledButtonStyle({Color? background, Color? foreground}) {
    return FilledButton.styleFrom(
      backgroundColor: background ?? AppColors.primary,
      foregroundColor: foreground ?? Colors.white,
      minimumSize: const Size.fromHeight(49),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontWeight: FontWeight.w800),
    );
  }

  ButtonStyle _outlinedButtonStyle() {
    return OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      side: const BorderSide(color: Color(0xFFC7D2FE)),
      minimumSize: const Size.fromHeight(49),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontWeight: FontWeight.w800),
    );
  }

  Widget _completionCard(Map<String, dynamic> profile) {
    final fields = [
      _profileText(profile, 'displayName'),
      _profileText(profile, 'photoUrl'),
      _profileText(profile, 'coverPhotoUrl'),
      _profileText(profile, 'bio'),
      _profileText(profile, 'location'),
    ];
    final complete = fields.where((item) => item.isNotEmpty).length;
    final percent = complete / fields.length;

    if (percent >= 1) return const SizedBox.shrink();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: () => _openEdit(profile),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: percent,
                      strokeWidth: 5,
                      backgroundColor: AppColors.primaryLight,
                      color: AppColors.primary,
                    ),
                    Center(
                      child: Text(
                        '${(percent * 100).round()}%',
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Complete your profile',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'A complete profile builds more trust.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.textLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _providerAccountCard({
    required bool providerEnabled,
    required bool providerProfilePublished,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: providerEnabled ? AppColors.primaryLight : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: providerEnabled ? const Color(0xFFC7D2FE) : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: providerEnabled
                      ? Colors.white
                      : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  providerEnabled
                      ? Icons.workspace_premium_outlined
                      : Icons.home_repair_service_outlined,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      providerEnabled
                          ? 'Service Provider account'
                          : 'Want to offer home services?',
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      providerEnabled
                          ? 'Jobs, earnings and services stay in Provider Center.'
                          : 'Enable Provider Mode and create your provider profile.',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          if (providerEnabled)
            Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openProviderCenter,
                    style: _filledButtonStyle(),
                    icon: const Icon(Icons.dashboard_outlined, size: 18),
                    label: const Text('Provider Center'),
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _openProviderProfile,
                    style: _outlinedButtonStyle(),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: Text(
                      providerProfilePublished
                          ? 'Public Profile'
                          : 'Set Up Profile',
                    ),
                  ),
                ),
              ],
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _openProviderCenter,
                style: _filledButtonStyle(),
                icon: const Icon(Icons.add_business_outlined, size: 19),
                label: const Text('Start as a Service Provider'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quickActions() {
    final actions = <_QuickAction>[
      _QuickAction(
        icon: Icons.bookmark_outline_rounded,
        label: context.tr('Saved', 'সংরক্ষিত'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SavedScreen()),
        ),
      ),
      _QuickAction(
        icon: Icons.notifications_none_rounded,
        label: context.tr('Notifications', 'নোটিফিকেশন'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        ),
      ),
      _QuickAction(
        icon: Icons.settings_outlined,
        label: context.tr('Settings', 'সেটিংস'),
        onTap: _openSettings,
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Your Griyo',
              style: TextStyle(
                color: AppColors.textDark,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: actions
                .map(
                  (action) => Expanded(
                    child: InkWell(
                      onTap: action.onTap,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Column(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                action.icon,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              action.label,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _profileAvatar(Map<String, dynamic> profile) {
    final photo = _profileText(profile, 'photoUrl');

    return Container(
      width: 96,
      height: 96,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipOval(
        child: photo.isEmpty
            ? const ColoredBox(
                color: AppColors.primaryLight,
                child: Icon(
                  Icons.person_rounded,
                  size: 52,
                  color: AppColors.primary,
                ),
              )
            : Image.network(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: AppColors.primaryLight,
                  child: Icon(
                    Icons.person_rounded,
                    size: 52,
                    color: AppColors.primary,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _profileChip({required IconData icon, required String label}) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cover(Map<String, dynamic> profile) {
    final cover = _profileText(profile, 'coverPhotoUrl');

    if (cover.isNotEmpty) {
      return Image.network(
        cover,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _coverFallback(),
      );
    }

    return _coverFallback();
  }

  Widget _coverFallback() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4338CA), Color(0xFF7C3AED), Color(0xFFA78BFA)],
        ),
      ),
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Icon(
            Icons.home_work_outlined,
            color: Color(0x55FFFFFF),
            size: 96,
          ),
        ),
      ),
    );
  }

  Widget _headerIconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: .22),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, color: Colors.white),
        ),
      ),
    );
  }

  Widget _signedOutState() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _CenteredState(
        icon: Icons.person_outline_rounded,
        title: 'Your Griyo profile',
        subtitle: 'Sign in to edit your profile and manage your posts.',
        buttonText: 'Sign In',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          );
          if (!mounted) return;
          setState(() {});
          _ensureProfile();
        },
      ),
    );
  }

  Widget _setupState() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _CenteredState(
        icon: Icons.manage_accounts_outlined,
        title: 'Preparing your profile',
        subtitle: 'This only takes a moment.',
        buttonText: _preparingProfile ? 'Please wait...' : 'Try Again',
        onPressed: _preparingProfile ? null : _ensureProfile,
        loading: _preparingProfile,
      ),
    );
  }

  Widget _unavailableState({required bool privateProfile}) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _standalone
          ? AppBar(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.textDark,
              elevation: 0,
            )
          : null,
      body: _CenteredState(
        icon: privateProfile
            ? Icons.lock_outline_rounded
            : Icons.person_off_outlined,
        title: privateProfile
            ? 'This profile is private'
            : 'Profile unavailable',
        subtitle: privateProfile
            ? 'Only information approved by the profile owner is visible.'
            : 'This Griyo profile is not available right now.',
      ),
    );
  }

  String _profileText(
    Map<String, dynamic> profile,
    String key, {
    String fallback = '',
  }) {
    final value = profile[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }
}

class _ProfileContentList extends StatelessWidget {
  const _ProfileContentList({
    required this.userId,
    required this.kind,
    required this.canManage,
    required this.visible,
  });

  final String userId;
  final _ProfileContentKind kind;
  final bool canManage;
  final bool visible;

  Stream<QuerySnapshot<Map<String, dynamic>>> get _firestoreStream {
    switch (kind) {
      case _ProfileContentKind.property:
        throw StateError('Property content uses PropertyRepository.');
      case _ProfileContentKind.lookingFor:
        return UserProfileService.homeRequestsStream(userId);
      case _ProfileContentKind.service:
        return UserProfileService.servicesStream(userId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const _ContentState(
        icon: Icons.visibility_off_outlined,
        title: 'Hidden by profile owner',
        subtitle: 'This section is not visible on the public profile.',
      );
    }

    if (kind == _ProfileContentKind.property) {
      return StreamBuilder<List<PropertyRecord>>(
        stream: PropertyRepositories.current.watchByOwner(userId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return _loadError();

          var records = snapshot.data?.toList() ?? <PropertyRecord>[];
          if (!canManage) {
            records = records
                .where((record) => _isActive(record.data['status']))
                .toList();
          }
          records.sort(
            (a, b) => _date(
              b.data['createdAt'],
            ).compareTo(_date(a.data['createdAt'])),
          );
          if (records.isEmpty) return _emptyState();

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
            itemCount: records.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final record = records[index];
              return _ProfilePostCard(
                documentId: record.id,
                data: record.data,
                kind: kind,
                canManage: canManage,
              );
            },
          );
        },
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestoreStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return _loadError();

        var docs = snapshot.data?.docs.toList() ?? [];
        if (!canManage) {
          docs = docs.where((doc) => _isActive(doc.data()['status'])).toList();
        }
        docs.sort(
          (a, b) => _date(
            b.data()['createdAt'],
          ).compareTo(_date(a.data()['createdAt'])),
        );
        if (docs.isEmpty) return _emptyState();

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final document = docs[index];
            return _ProfilePostCard(
              documentId: document.id,
              data: document.data(),
              kind: kind,
              canManage: canManage,
            );
          },
        );
      },
    );
  }

  Widget _loadError() {
    return const _ContentState(
      icon: Icons.cloud_off_outlined,
      title: 'Could not load posts',
      subtitle: 'Check your connection and try again.',
    );
  }

  Widget _emptyState() {
    return _ContentState(
      icon: _iconForKind(kind),
      title: _emptyTitle(kind, canManage),
      subtitle: canManage
          ? 'Your published and previous posts will appear here.'
          : 'There are no active posts in this section.',
    );
  }

  static bool _isActive(dynamic value) {
    final status = value?.toString().trim().toLowerCase() ?? 'active';
    return status == 'active' || status == 'published' || status == 'available';
  }

  static DateTime _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static IconData _iconForKind(_ProfileContentKind kind) {
    switch (kind) {
      case _ProfileContentKind.property:
        return Icons.home_work_outlined;
      case _ProfileContentKind.lookingFor:
        return Icons.travel_explore_rounded;
      case _ProfileContentKind.service:
        return Icons.handyman_outlined;
    }
  }

  static String _emptyTitle(_ProfileContentKind kind, bool owner) {
    if (owner) {
      switch (kind) {
        case _ProfileContentKind.property:
          return 'No property posts yet';
        case _ProfileContentKind.lookingFor:
          return 'No home requests yet';
        case _ProfileContentKind.service:
          return 'No service posts yet';
      }
    }
    return 'Nothing active here';
  }
}

class _ProfilePostCard extends StatefulWidget {
  const _ProfilePostCard({
    required this.documentId,
    required this.data,
    required this.kind,
    required this.canManage,
  });

  final String documentId;
  final Map<String, dynamic> data;
  final _ProfileContentKind kind;
  final bool canManage;

  @override
  State<_ProfilePostCard> createState() => _ProfilePostCardState();
}

class _ProfilePostCardState extends State<_ProfilePostCard> {
  bool _updating = false;

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return const {};
  }

  String _firstText(Iterable<dynamic> values, {String fallback = ''}) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  String get _title => _firstText(
    [widget.data['title']],
    fallback: switch (widget.kind) {
      _ProfileContentKind.property => 'Property for Rent',
      _ProfileContentKind.lookingFor => 'Looking for a Home',
      _ProfileContentKind.service => 'Home Service',
    },
  );

  String get _subtitle {
    final location = _map(widget.data['location']);
    return switch (widget.kind) {
      _ProfileContentKind.property => _firstText([
        location['displayAddress'],
        location['address'],
        [location['area'], location['district']]
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .join(', '),
        widget.data['location'] is String ? widget.data['location'] : null,
      ], fallback: 'Location not specified'),
      _ProfileContentKind.lookingFor => _firstText([
        widget.data['location'],
      ], fallback: 'Preferred location not specified'),
      _ProfileContentKind.service => _firstText([
        widget.data['serviceArea'],
      ], fallback: 'Service area not specified'),
    };
  }

  String get _price {
    final pricing = _map(widget.data['pricing']);
    switch (widget.kind) {
      case _ProfileContentKind.property:
        final value = _firstText([
          widget.data['rent'],
          widget.data['price'],
          pricing['price'],
        ]);
        if (value.isEmpty) return context.tr('Ask for rent', 'ভাড়া জানতে চান');
        final period = _firstText([
          widget.data['rentPeriod'],
          pricing['period'],
        ], fallback: 'monthly').toLowerCase();
        final suffix = switch (period) {
          'monthly' || 'month' => context.tr('/ month', '/ মাস'),
          'weekly' || 'week' => context.tr('/ week', '/ সপ্তাহ'),
          'daily' || 'day' => context.tr('/ day', '/ দিন'),
          _ => '',
        };
        return '৳ $value $suffix'.trim();
      case _ProfileContentKind.lookingFor:
        final min = _firstText([widget.data['minBudget']]);
        final max = _firstText([widget.data['maxBudget']]);
        if (min.isNotEmpty && max.isNotEmpty) return '৳ $min – $max budget';
        if (min.isNotEmpty) return 'Budget from ৳ $min';
        if (max.isNotEmpty) return 'Budget up to ৳ $max';
        return 'Budget not specified';
      case _ProfileContentKind.service:
        return context.tr('Free booking', 'ফ্রি বুকিং');
    }
  }

  String get _status =>
      _firstText([widget.data['status']], fallback: 'active').toLowerCase();

  List<String> get _images {
    final result = <String>[];
    final media = _map(widget.data['media']);

    for (final value in [media['imageUrls'], widget.data['imageUrls']]) {
      if (value is Iterable) {
        result.addAll(
          value
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty),
        );
      }
    }

    final cover = _firstText([media['coverImageUrl'], widget.data['imageUrl']]);
    if (result.isEmpty && cover.isNotEmpty) result.add(cover);
    return result;
  }

  String get _collection => switch (widget.kind) {
    _ProfileContentKind.property => 'posts',
    _ProfileContentKind.lookingFor => 'looking_for_posts',
    _ProfileContentKind.service => 'service_posts',
  };

  void _openDetails() {
    switch (widget.kind) {
      case _ProfileContentKind.property:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DetailsScreen(
              post: ToLetPost.fromMap(widget.documentId, widget.data),
            ),
          ),
        );
        break;
      case _ProfileContentKind.lookingFor:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LookingForDetailsScreen(
              postId: widget.documentId,
              data: widget.data,
            ),
          ),
        );
        break;
      case _ProfileContentKind.service:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ServiceDetailsScreen(
              postId: widget.documentId,
              data: widget.data,
            ),
          ),
        );
        break;
    }
  }

  Future<void> _editRental() async {
    if (!widget.canManage || _updating) return;
    setState(() => _updating = true);
    try {
      final latest = await PropertyRepositories.current.fetchById(
        widget.documentId,
      );
      if (!mounted) return;
      if (latest == null || latest.data['ownerId'] != AuthService.uid) {
        throw StateError('Post is unavailable');
      }
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => AddPostScreen(existing: latest)),
      );
    } catch (_) {
      if (mounted) {
        _message(
          context.tr(
            'Could not open the editor.',
            'সম্পাদনার ফর্ম খোলা যায়নি।',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _manage() async {
    final terminalStatus =
        _status == 'rented' || _status == 'fulfilled' || _status == 'archived';

    final statuses = switch (widget.kind) {
      _ProfileContentKind.property => const <(String, String, IconData)>[
        ('active', 'Active / Published', Icons.visibility_outlined),
        ('paused', 'Pause / Hide', Icons.pause_circle_outline_rounded),
        ('rented', 'Mark as Rented', Icons.key_outlined),
        ('archived', 'Archive', Icons.inventory_2_outlined),
      ],
      _ProfileContentKind.lookingFor => const <(String, String, IconData)>[
        ('active', 'Active / Published', Icons.visibility_outlined),
        ('paused', 'Pause / Hide', Icons.pause_circle_outline_rounded),
        ('fulfilled', 'Mark as Fulfilled', Icons.task_alt_rounded),
        ('archived', 'Archive', Icons.inventory_2_outlined),
      ],
      _ProfileContentKind.service => const <(String, String, IconData)>[
        ('active', 'Active / Published', Icons.visibility_outlined),
        ('paused', 'Pause / Hide', Icons.pause_circle_outline_rounded),
        ('archived', 'Archive', Icons.inventory_2_outlined),
      ],
    };

    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    'Manage post',
                    style: TextStyle(
                      color: AppColors.textDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.open_in_new_rounded),
                  title: const Text('Open details'),
                  onTap: () => Navigator.pop(sheetContext, 'open'),
                ),
                if (widget.kind == _ProfileContentKind.property)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(
                      context.tr('Edit rental post', 'ভাড়ার পোস্ট সম্পাদনা'),
                    ),
                    onTap: () => Navigator.pop(sheetContext, 'edit'),
                  ),
                if (widget.kind == _ProfileContentKind.service)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(context.tr('Edit service', 'সার্ভিস সম্পাদনা')),
                    onTap: () => Navigator.pop(sheetContext, 'editService'),
                  ),
                ...statuses.map((option) {
                  final enabled =
                      option.$1 != _status &&
                      !(terminalStatus && option.$1 == 'active');

                  return ListTile(
                    enabled: enabled,
                    leading: Icon(option.$3),
                    title: Text(option.$2),
                    trailing: option.$1 == _status
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.success,
                          )
                        : null,
                    onTap: !enabled
                        ? null
                        : () => Navigator.pop(sheetContext, option.$1),
                  );
                }),
                if (terminalStatus)
                  ListTile(
                    leading: const Icon(
                      Icons.replay_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text(
                      'Relist as a new post',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text('Keeps this post in your history.'),
                    onTap: () => Navigator.pop(sheetContext, 'relist'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (result == null || !mounted) return;
    if (result == 'open') {
      _openDetails();
      return;
    }
    if (result == 'editService') {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ServicePostScreen.edit(
            postId: widget.documentId,
            initial: widget.data,
          ),
        ),
      );
      return;
    }
    if (result == 'edit') {
      await _editRental();
      return;
    }

    setState(() => _updating = true);
    try {
      if (result == 'relist') {
        await UserProfileService.relistContent(
          collection: _collection,
          documentId: widget.documentId,
        );
        _message('A new active post was created.');
      } else {
        await UserProfileService.updateContentStatus(
          collection: _collection,
          documentId: widget.documentId,
          status: result,
        );
        _message('Post status updated.');
      }
    } catch (_) {
      _message('Post update করা যায়নি।');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rental = widget.kind == _ProfileContentKind.property
        ? ToLetPost.fromMap(widget.documentId, widget.data)
        : null;
    final images = rental?.imageUrls ?? _images;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: _openDetails,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: SizedBox(
                  width: 100,
                  height: rental == null ? 108 : 72,
                  child: images.isEmpty
                      ? ColoredBox(
                          color: AppColors.primaryLight,
                          child: Icon(
                            _ProfileContentList._iconForKind(widget.kind),
                            color: AppColors.primary,
                            size: 35,
                          ),
                        )
                      : rental == null
                      ? ListingImage(source: images.first)
                      : Semantics(
                          button: true,
                          label: context.tr(
                            'View full photos',
                            'পূর্ণ ছবি দেখুন',
                          ),
                          child: GestureDetector(
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    ListingPhotoGallery(images: images),
                              ),
                            ),
                            child: ColoredBox(
                              color: AppColors.primarySoft,
                              child: ListingImage(
                                source: images.first,
                                frame: rental.coverFrame,
                                cacheWidth: 450,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            _title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (widget.canManage)
                          InkWell(
                            onTap: _updating ? null : _manage,
                            customBorder: const CircleBorder(),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: _updating
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.more_vert_rounded,
                                      size: 21,
                                      color: AppColors.textMuted,
                                    ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Text(
                      _price,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.accentDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _StatusChip(status: _status),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final active = _ProfileContentList._isActive(status);
    final fulfilled = status == 'rented' || status == 'fulfilled';
    final color = active
        ? AppColors.success
        : fulfilled
        ? AppColors.primary
        : AppColors.textMuted;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          status
              .split('_')
              .map(
                (part) => part.isEmpty
                    ? ''
                    : '${part[0].toUpperCase()}${part.substring(1)}',
              )
              .join(' '),
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _PropertyLiveMetric extends StatelessWidget {
  const _PropertyLiveMetric({
    required this.label,
    required this.userId,
    this.activeOnly = false,
  });

  final String label;
  final String userId;
  final bool activeOnly;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PropertyRecord>>(
      stream: PropertyRepositories.current.watchByOwner(userId),
      builder: (context, snapshot) {
        final records = snapshot.data ?? const <PropertyRecord>[];
        final count = activeOnly
            ? records
                  .where(
                    (record) =>
                        _ProfileContentList._isActive(record.data['status']),
                  )
                  .length
            : records.length;

        return Column(
          children: [
            Text(
              snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData
                  ? '—'
                  : '$count',
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LiveMetric extends StatelessWidget {
  const _LiveMetric({
    required this.label,
    required this.stream,
    this.activeOnly = false,
  });

  final String label;
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final bool activeOnly;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final count = activeOnly
            ? docs.where((doc) {
                return _ProfileContentList._isActive(doc.data()['status']);
              }).length
            : docs.length;

        return Column(
          children: [
            Text(
              snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData
                  ? '—'
                  : '$count',
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProfileTabsDelegate extends SliverPersistentHeaderDelegate {
  const _ProfileTabsDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => 72;

  @override
  double get maxExtent => 72;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _ProfileTabsDelegate oldDelegate) => false;
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({
    required this.icon,
    required this.label,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.textDark;
    return Row(
      children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.buttonText,
    this.onPressed,
    this.loading = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? buttonText;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.primary, size: 40),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            if (buttonText != null) ...[
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: onPressed,
                icon: loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.arrow_forward_rounded),
                label: Text(buttonText!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContentState extends StatelessWidget {
  const _ContentState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(30, 70, 30, 110),
      children: [
        Icon(icon, color: AppColors.textLight, size: 54),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textDark,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, height: 1.45),
        ),
      ],
    );
  }
}

class _QuickAction {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}
