import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';

import '../services/auth_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';
import '../widgets/language_picker.dart';
import 'forgot_password_screen.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key, required this.onPreview});

  final VoidCallback onPreview;

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final Set<String> _busy = <String>{};

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _updatePrivacy(String key, bool value) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));

    try {
      await UserProfileService.updatePrivacySetting(key: key, value: value);
    } catch (_) {
      _message('Setting update করা যায়নি। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _updateNotifications(String key, bool value) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));

    try {
      await UserProfileService.updateNotificationSetting(
        key: key,
        value: value,
      );
    } catch (_) {
      _message('Notification setting update করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You can sign in again anytime using your registered account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('Cancel', 'বাতিল')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(context.tr('Sign out', 'লগআউট')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await AuthService.signOut();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      _message('Sign out করা যায়নি। আবার চেষ্টা করুন।');
    }
  }

  void _showInformation({required String title, required String body}) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body, style: const TextStyle(height: 1.5)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('Got it', 'ঠিক আছে')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          context.tr('Settings & Privacy', 'সেটিংস ও গোপনীয়তা'),
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: UserProfileService.publicProfileStream(AuthService.uid ?? ''),
        builder: (context, profileSnapshot) {
          final profile = profileSnapshot.data?.data() ?? const {};

          return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: UserProfileService.accountStream(),
            builder: (context, accountSnapshot) {
              final account = accountSnapshot.data?.data() ?? const {};

              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: UserProfileService.preferencesStream(),
                builder: (context, preferenceSnapshot) {
                  final preferences =
                      preferenceSnapshot.data?.data() ?? const {};

                  if (profileSnapshot.connectionState ==
                          ConnectionState.waiting &&
                      !profileSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    children: [
                      _section(
                        title: context.tr('App language', 'অ্যাপের ভাষা'),
                        icon: Icons.language_rounded,
                        children: const [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: LanguagePicker(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _previewCard(profile),
                      const SizedBox(height: 16),
                      _section(
                        title: context.tr('Privacy', 'গোপনীয়তা'),
                        icon: Icons.shield_outlined,
                        children: [
                          _privacySwitch(
                            profile: profile,
                            keyName: 'isProfilePublic',
                            title: context.tr(
                              'Public profile',
                              'পাবলিক প্রোফাইল',
                            ),
                            subtitle: context.tr(
                              'People can open your profile and see the information you choose.',
                              'অন্যরা তোমার অনুমোদিত তথ্য প্রোফাইলে দেখতে পারবেন।',
                            ),
                            icon: Icons.public_rounded,
                          ),
                          _privacySwitch(
                            profile: profile,
                            keyName: 'showActiveListings',
                            title: context.tr(
                              'Show property listings',
                              'ভাড়ার পোস্ট দেখান',
                            ),
                            subtitle: context.tr(
                              'Show only your active properties.',
                              'চালু থাকা ভাড়ার পোস্টগুলো দেখান।',
                            ),
                            icon: Icons.home_work_outlined,
                          ),
                          _privacySwitch(
                            profile: profile,
                            keyName: 'showLookingForPosts',
                            title: context.tr(
                              'Show home requests',
                              'বাসা খোঁজার পোস্ট দেখান',
                            ),
                            subtitle: context.tr(
                              'Show your active Looking For posts.',
                              'চালু থাকা বাসা খোঁজার পোস্টগুলো দেখান।',
                            ),
                            icon: Icons.travel_explore_rounded,
                          ),
                          _privacySwitch(
                            profile: profile,
                            keyName: 'allowMessages',
                            title: context.tr(
                              'Allow profile messages',
                              'প্রোফাইল থেকে মেসেজের অনুমতি',
                            ),
                            subtitle: context.tr(
                              'Signed-in users can start a Griyo Chat from your profile.',
                              'লগইন করা ব্যবহারকারীরা এই প্রোফাইল থেকে চ্যাট শুরু করতে পারবেন।',
                            ),
                            icon: Icons.chat_bubble_outline_rounded,
                          ),
                          _privacySwitch(
                            profile: profile,
                            keyName: 'showFollowerCounts',
                            title: context.tr(
                              'Show follower counts',
                              'ফলোয়ারের সংখ্যা দেখান',
                            ),
                            subtitle: context.tr(
                              'Followers and following remain visible.',
                              'ফলোয়ার ও ফলোয়িংয়ের সংখ্যা দেখান।',
                            ),
                            icon: Icons.people_outline_rounded,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _section(
                        title: context.tr('Notifications', 'নোটিফিকেশন'),
                        icon: Icons.notifications_none_rounded,
                        children: [
                          _notificationSwitch(
                            preferences: preferences,
                            keyName: 'messageNotifications',
                            title: context.tr('Messages', 'মেসেজ'),
                            subtitle: context.tr(
                              'New conversations and replies.',
                              'নতুন মেসেজ ও উত্তর।',
                            ),
                            icon: Icons.forum_outlined,
                          ),
                          _notificationSwitch(
                            preferences: preferences,
                            keyName: 'serviceUpdates',
                            title: context.tr(
                              'Post & service updates',
                              'পোস্ট ও সেবার আপডেট',
                            ),
                            subtitle: context.tr(
                              'Requests, offers and listing activity.',
                              'অনুরোধ, অফার ও পোস্টের আপডেট।',
                            ),
                            icon: Icons.campaign_outlined,
                          ),
                          _notificationSwitch(
                            preferences: preferences,
                            keyName: 'recommendations',
                            title: context.tr('Recommendations', 'সুপারিশ'),
                            subtitle: context.tr(
                              'Rental matches and relevant service suggestions.',
                              'চাহিদার সঙ্গে মেলা বাসা ও সেবার পরামর্শ।',
                            ),
                            icon: Icons.auto_awesome_outlined,
                          ),
                          _settingsTile(
                            title: context.tr(
                              'Open notification center',
                              'নোটিফিকেশন দেখুন',
                            ),
                            subtitle: context.tr(
                              'See your latest Griyo activity.',
                              'Griyo-তে সর্বশেষ আপডেট দেখুন।',
                            ),
                            icon: Icons.notifications_active_outlined,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const NotificationsScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _section(
                        title: context.tr(
                          'Account & security',
                          'অ্যাকাউন্ট ও নিরাপত্তা',
                        ),
                        icon: Icons.lock_outline_rounded,
                        children: [
                          _accountTile(
                            title: context.tr(
                              'Registered phone',
                              'নিবন্ধিত নম্বর',
                            ),
                            value: _maskedPhone(account),
                            icon: Icons.phone_android_rounded,
                            verified: _phoneVerified(account),
                          ),
                          _accountTile(
                            title: context.tr(
                              'Account email',
                              'অ্যাকাউন্টের ইমেইল',
                            ),
                            value: _maskedEmail(account),
                            icon: Icons.alternate_email_rounded,
                          ),
                          _settingsTile(
                            title: context.tr(
                              'Change password',
                              'পাসওয়ার্ড বদলান',
                            ),
                            subtitle: context.tr(
                              'Verify your account before changing it.',
                              'পাসওয়ার্ড বদলানোর আগে অ্যাকাউন্ট যাচাই করুন।',
                            ),
                            icon: Icons.password_rounded,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _section(
                        title: context.tr(
                          'Help & information',
                          'সহায়তা ও তথ্য',
                        ),
                        icon: Icons.help_outline_rounded,
                        children: [
                          _settingsTile(
                            title: context.tr('My reports', 'আমার রিপোর্ট'),
                            subtitle: context.tr(
                              'See the status of your submitted reports.',
                              'পাঠানো রিপোর্টের অবস্থা দেখুন।',
                            ),
                            icon: Icons.flag_outlined,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReportsScreen(),
                              ),
                            ),
                          ),
                          _settingsTile(
                            title: context.tr(
                              'Safety on Griyo',
                              'Griyo-তে নিরাপত্তা',
                            ),
                            subtitle: context.tr(
                              'Protect your account and transactions.',
                              'অ্যাকাউন্ট ও লেনদেন সুরক্ষিত রাখুন।',
                            ),
                            icon: Icons.health_and_safety_outlined,
                            onTap: () => _showInformation(
                              title: context.tr(
                                'Stay safe on Griyo',
                                'Griyo-তে নিরাপদ থাকুন',
                              ),
                              body:
                                  'Keep conversations inside Griyo, verify property or service details in person, and never share an OTP, password or advance payment without proper confirmation.',
                            ),
                          ),
                          _settingsTile(
                            title: context.tr('About Griyo', 'Griyo সম্পর্কে'),
                            subtitle:
                                'Homes and trusted services in one place.',
                            icon: Icons.info_outline_rounded,
                            onTap: () => _showInformation(
                              title: context.tr(
                                'About Griyo',
                                'Griyo সম্পর্কে',
                              ),
                              body:
                                  'Griyo helps people find homes, publish housing needs and connect with local service providers. Your private account details are not placed on your public profile.',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        onPressed: _confirmSignOut,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          minimumSize: const Size.fromHeight(54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        icon: const Icon(Icons.logout_rounded),
                        label: Text(
                          context.tr('Sign Out', 'লগআউট'),
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _previewCard(Map<String, dynamic> profile) {
    final isPublic = profile['isProfilePublic'] != false;

    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        onTap: widget.onPreview,
        borderRadius: BorderRadius.circular(26),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.visibility_outlined,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        'View your public profile',
                        'পাবলিক প্রোফাইল দেখুন',
                      ),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isPublic
                          ? 'See exactly what other users can see.'
                          : 'Your profile is private right now.',
                      style: const TextStyle(color: Color(0xFFE0E7FF)),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 17,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppColors.primary, size: 21),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          ..._separated(children),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  List<Widget> _separated(List<Widget> children) {
    final result = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) {
        result.add(
          const Divider(height: 1, indent: 70, color: AppColors.border),
        );
      }
      result.add(children[index]);
    }
    return result;
  }

  Widget _privacySwitch({
    required Map<String, dynamic> profile,
    required String keyName,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final value = profile[keyName] is bool ? profile[keyName] as bool : true;

    return _switchTile(
      value: value,
      busy: _busy.contains(keyName),
      title: title,
      subtitle: subtitle,
      icon: icon,
      onChanged: (next) => _updatePrivacy(keyName, next),
    );
  }

  Widget _notificationSwitch({
    required Map<String, dynamic> preferences,
    required String keyName,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final value = preferences[keyName] is bool
        ? preferences[keyName] as bool
        : true;

    return _switchTile(
      value: value,
      busy: _busy.contains(keyName),
      title: title,
      subtitle: subtitle,
      icon: icon,
      onChanged: (next) => _updateNotifications(keyName, next),
    );
  }

  Widget _switchTile({
    required bool value,
    required bool busy,
    required String title,
    required String subtitle,
    required IconData icon,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      value: value,
      onChanged: busy ? null : onChanged,
      activeThumbColor: AppColors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      secondary: _smallIcon(icon),
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textDark,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      leading: _smallIcon(icon),
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textDark,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios_rounded,
        size: 16,
        color: AppColors.textLight,
      ),
    );
  }

  Widget _accountTile({
    required String title,
    required String value,
    required IconData icon,
    bool verified = false,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      leading: _smallIcon(icon),
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textDark,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(value, style: const TextStyle(color: AppColors.textMuted)),
      trailing: verified
          ? const Icon(Icons.verified_rounded, color: AppColors.success)
          : null,
    );
  }

  Widget _smallIcon(IconData icon) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, size: 21, color: AppColors.textMuted),
    );
  }

  bool _phoneVerified(Map<String, dynamic> account) {
    return (AuthService.currentUser?.phoneNumber ?? '').trim().isNotEmpty ||
        account['phoneVerified'] == true;
  }

  String _maskedPhone(Map<String, dynamic> account) {
    final raw = [AuthService.currentUser?.phoneNumber, account['phone']]
        .map((value) => value?.toString().trim() ?? '')
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');

    if (raw.isEmpty) {
      return context.tr(
        'No verified phone linked',
        'যাচাই করা মোবাইল নম্বর নেই',
      );
    }
    final digits = raw.replaceAll(RegExp(r'\s'), '');
    if (digits.length <= 6) return digits;
    return '${digits.substring(0, 4)}••••${digits.substring(digits.length - 3)}';
  }

  String _maskedEmail(Map<String, dynamic> account) {
    final candidates = [AuthService.currentUser?.email, account['email']];

    var email = '';
    for (final candidate in candidates) {
      final value = candidate?.toString().trim() ?? '';
      if (value.isNotEmpty && !value.endsWith('@griyo.app')) {
        email = value;
        break;
      }
    }

    if (email.isEmpty || !email.contains('@')) {
      return context.tr('No public email shown', 'কোনো পাবলিক ইমেইল নেই');
    }
    final parts = email.split('@');
    final name = parts.first;
    final visible = name.length <= 2
        ? name.substring(0, 1)
        : name.substring(0, 2);
    return '$visible•••@${parts.last}';
  }
}
