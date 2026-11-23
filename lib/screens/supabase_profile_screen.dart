import 'package:flutter/material.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/supabase_property_repository.dart';
import '../services/report_service.dart';
import '../services/supabase_phone_push.dart';
import '../theme/app_colors.dart';
import '../widgets/language_picker.dart';
import '../widgets/griyo_ui.dart';
import '../widgets/listing_images.dart';
import 'add_post_screen.dart';
import 'griyo_managed_content_ui.dart';
import 'supabase_blocked_contacts_screen.dart';
import 'supabase_reports_screen.dart';
import 'supabase_phone_otp_screen.dart';

/// Redesigned Profile tab.
///
/// Fixes "Bad state: Stream has already been listened to": the owner's posts
/// stream is subscribed by ONE StreamBuilder that wraps the whole ListView, so
/// scrolling can never dispose and re-subscribe it.
class SupabaseProfileScreen extends StatefulWidget {
  const SupabaseProfileScreen({super.key, required this.initial});

  final Map<String, dynamic> initial;

  @override
  State<SupabaseProfileScreen> createState() => _SupabaseProfileScreenState();
}

class _SupabaseProfileScreenState extends State<SupabaseProfileScreen> {
  late String _name = (widget.initial['display_name'] ?? '').toString();
  late String _city = (widget.initial['city'] ?? '').toString();
  late String _bio = (widget.initial['bio'] ?? '').toString();
  late Stream<List<PropertyRecord>> _mine = PropertyRepositories.current
      .watchByOwner(widget.initial['id'] as String);
  bool _busy = false;

  void _feedback(String english, String bangla) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr(english, bangla))));
  }

  Future<void> _edit() async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(
        builder: (_) => _EditProfileScreen(name: _name, city: _city, bio: _bio),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _name = result['name'] ?? _name;
      _city = result['city'] ?? _city;
      _bio = result['bio'] ?? _bio;
    });
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await SupabasePhonePush.unbind();
      await NativeSupabaseAuth.signOut();
    } catch (_) {
      if (mounted) _feedback('Could not sign out.', 'লগআউট করা যায়নি।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _linkPhone() async {
    final linked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const SupabasePhoneOtpScreen(
          linking: true,
          request: NativeSupabaseAuth.requestPhoneLink,
          verify: NativeSupabaseAuth.verifyPhoneLink,
        ),
      ),
    );
    if (mounted && linked == true) {
      _feedback('Mobile number verified.', 'মোবাইল নম্বর যাচাই হয়েছে।');
    }
  }

  Future<void> _postRental() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddPostScreen()),
    );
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
      if (action == 'confirm-availability' &&
          repository is SupabasePropertyRepository) {
        await repository.confirmAvailability(record.id);
        if (mounted) {
          _feedback(
            'Availability confirmed.',
            'বাসাটি খালি আছে বলে নিশ্চিত করা হয়েছে।',
          );
        }
        return;
      }
      if (action == 'relist') {
        await repository.relist(record.id);
      } else {
        await repository.updateStatus(documentId: record.id, status: action);
      }
      if (mounted) _feedback('Post updated.', 'পোস্ট আপডেট হয়েছে।');
    } catch (error) {
      if (mounted) {
        if (ReportService.isModerationHold(error)) {
          _feedback(
            'Griyo hid this post during review.',
            'যাচাইয়ের পর Griyo এই পোস্টটি লুকিয়েছে।',
          );
        } else {
          _feedback('Could not update this post.', 'পোস্ট আপডেট করা যায়নি।');
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshPosts() async {
    setState(() {
      _mine = PropertyRepositories.current.watchByOwner(
        widget.initial['id'] as String,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final email = NativeSupabaseAuth.user?.email ?? '';
    return Scaffold(
      backgroundColor: AppColors.background,
      body: StreamBuilder<List<PropertyRecord>>(
        stream: _mine,
        builder: (context, snapshot) {
          final records = snapshot.data ?? const <PropertyRecord>[];
          var active = 0;
          var rented = 0;
          for (final record in records) {
            final status = record.toPost().status;
            if (status == 'active') active++;
            if (status == 'rented') rented++;
          }
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              _ProfileHeader(
                name: _name,
                photoUrl: NativeSupabaseAuth.photoUrl,
                email: email,
                city: _city,
                bio: _bio,
                onEdit: _edit,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(
                  children: [
                    _StatTile(
                      value: records.length,
                      label: context.tr('Posts', 'পোস্ট'),
                      icon: Icons.home_work_outlined,
                    ),
                    const SizedBox(width: 10),
                    _StatTile(
                      value: active,
                      label: context.tr('Active', 'চালু'),
                      icon: Icons.bolt_outlined,
                    ),
                    const SizedBox(width: 10),
                    _StatTile(
                      value: rented,
                      label: context.tr('Rented', 'ভাড়া হয়েছে'),
                      icon: Icons.check_circle_outline,
                    ),
                  ],
                ),
              ),
              _SectionCard(
                title: context.tr('Your Griyo', 'আপনার Griyo'),
                children: [
                  _MenuTile(
                    icon: Icons.flag_outlined,
                    title: context.tr('My reports', 'আমার রিপোর্ট'),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const SupabaseReportsScreen(),
                      ),
                    ),
                  ),
                  _MenuTile(
                    icon: Icons.block_outlined,
                    title: context.tr(
                      'Blocked accounts',
                      'ব্লক করা অ্যাকাউন্ট',
                    ),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const SupabaseBlockedContactsScreen(),
                      ),
                    ),
                  ),
                  if (NativeSupabaseAuth.phoneOtpEnabled &&
                      NativeSupabaseAuth.user?.email?.isNotEmpty == true)
                    _MenuTile(
                      icon: Icons.phone_android_outlined,
                      title: context.tr(
                        'Link or change mobile number',
                        'মোবাইল নম্বর যুক্ত করুন বা বদলান',
                      ),
                      onTap: _linkPhone,
                    ),
                  if (SupabasePhonePush.available) const _PhonePushTile(),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: LanguagePicker(),
                  ),
                ],
              ),
              _SectionCard(
                title: context.tr('Your rental posts', 'আপনার ভাড়ার পোস্ট'),
                trailing: TextButton.icon(
                  onPressed: _postRental,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(context.tr('New post', 'নতুন পোস্ট')),
                ),
                children: [
                  if (snapshot.hasError)
                    GriyoEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: context.tr(
                        'Could not load your posts',
                        'আপনার পোস্ট লোড হয়নি',
                      ),
                      subtitle: context.tr(
                        'Check your connection.',
                        'ইন্টারনেট সংযোগ দেখুন।',
                      ),
                      actionLabel: context.tr('Retry', 'আবার চেষ্টা করুন'),
                      onAction: _refreshPosts,
                    )
                  else if (!snapshot.hasData)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (records.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          context.tr(
                            'You have not posted any rental yet.',
                            'আপনি এখনো কোনো ভাড়ার পোস্ট দেননি।',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    for (final record in records)
                      _PostTile(
                        record: record,
                        busy: _busy,
                        onAction: (action) => _managePost(record, action),
                      ),
                ],
              ),
              const GriyoSupportLinks(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _signOut,
                  icon: const Icon(Icons.logout),
                  label: Text(context.tr('Sign out', 'লগআউট')),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.photoUrl,
    required this.email,
    required this.city,
    required this.bio,
    required this.onEdit,
  });

  final String name;
  final String? photoUrl;
  final String email;
  final String city;
  final String bio;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
    final photo = photoUrl;
    final canOpenPhoto = photo != null && isRemoteListingMedia(photo);
    final avatar = CircleAvatar(
      radius: 34,
      backgroundColor: Colors.white,
      foregroundImage: canOpenPhoto ? NetworkImage(photo) : null,
      onForegroundImageError: canOpenPhoto ? (_, _) {} : null,
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w900,
          color: AppColors.primary,
        ),
      ),
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 20,
        20,
        24,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (canOpenPhoto)
                Tooltip(
                  message: context.tr(
                    'View profile photo',
                    'প্রোফাইল ছবি দেখুন',
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ListingPhotoGallery(images: [photo]),
                      ),
                    ),
                    child: avatar,
                  ),
                )
              else
                avatar,
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trimmed.isEmpty
                          ? context.tr('Griyo user', 'Griyo ব্যবহারকারী')
                          : trimmed,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                    if (city.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              city.trim(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (bio.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                bio.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
              ),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(context.tr('Edit profile', 'প্রোফাইল এডিট করুন')),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.icon,
  });

  final int value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(height: 6),
          Text('$value', style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        ...children,
      ],
    ),
  );
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: AppColors.primary, size: 22),
    ),
    title: Text(title, style: Theme.of(context).textTheme.labelLarge),
    trailing: const Icon(Icons.chevron_right, color: AppColors.textLight),
    onTap: onTap,
  );
}

class _PostTile extends StatelessWidget {
  const _PostTile({
    required this.record,
    required this.busy,
    required this.onAction,
  });

  final PropertyRecord record;
  final bool busy;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final post = record.toPost();
    final status = post.status;
    final moderation = record.data['moderationStatus'];
    final moderationNote = record.data['moderationNote'] as String?;
    final rejected = moderation == 'rejected';

    final (String label, Color color, Color soft) = rejected
        ? (
            context.tr('Hidden', 'লুকানো'),
            AppColors.danger,
            AppColors.dangerSoft,
          )
        : switch (status) {
            'paused' => (
              context.tr('Paused', 'সাময়িক বন্ধ'),
              AppColors.warning,
              AppColors.warningSoft,
            ),
            'rented' => (
              context.tr('Rented', 'ভাড়া হয়েছে'),
              AppColors.info,
              const Color(0xFFEAF2FF),
            ),
            'archived' => (
              context.tr('Archived', 'আর্কাইভ করা'),
              AppColors.textMuted,
              AppColors.surfaceMuted,
            ),
            _ => (
              context.tr('Active', 'চালু'),
              AppColors.success,
              AppColors.successSoft,
            ),
          };

    return ListTile(
      title: Text(
        post.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              rejected && moderationNote != null && moderationNote.isNotEmpty
                  ? moderationNote
                  : label,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
      trailing: PopupMenuButton<String>(
        enabled: !busy,
        tooltip: context.tr('Manage post', 'পোস্ট পরিচালনা'),
        onSelected: onAction,
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'edit',
            child: Text(context.tr('Edit', 'সম্পাদনা')),
          ),
          if (status == 'active' &&
              post.isAvailable &&
              PropertyRepositories.current is SupabasePropertyRepository)
            PopupMenuItem(
              value: 'confirm-availability',
              child: Text(context.tr('Still available', 'এখনো খালি আছে')),
            ),
          if (status == 'active')
            PopupMenuItem(
              value: 'paused',
              child: Text(context.tr('Pause', 'সাময়িক বন্ধ করুন')),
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
              child: Text(context.tr('Mark as rented', 'ভাড়া হয়েছে জানাও')),
            ),
            PopupMenuItem(
              value: 'archived',
              child: Text(context.tr('Archive', 'আর্কাইভ করুন')),
            ),
          ],
          if ((status == 'rented' || status == 'archived') && !rejected)
            PopupMenuItem(
              value: 'relist',
              child: Text(context.tr('Relist', 'আবার প্রকাশ করুন')),
            ),
        ],
      ),
    );
  }
}

class _PhonePushTile extends StatefulWidget {
  const _PhonePushTile();

  @override
  State<_PhonePushTile> createState() => _PhonePushTileState();
}

class _PhonePushTileState extends State<_PhonePushTile> {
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
              'ফোনের নোটিফিকেশন সেটিং বদলানো যায়নি। Android-এ অনুমতি দেখে আবার চেষ্টা করুন।',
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
      secondary: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.notifications_outlined,
          color: AppColors.primary,
          size: 22,
        ),
      ),
      title: Text(
        context.tr('Phone notifications', 'ফোনের নোটিফিকেশন'),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      subtitle: Text(
        context.tr(
          'Messages, booking updates and rental matches',
          'মেসেজ, বুকিংয়ের খবর ও ভাড়ার মিল',
        ),
      ),
      value: snapshot.data ?? false,
      onChanged: _saving || snapshot.connectionState != ConnectionState.done
          ? null
          : _change,
    ),
  );
}

class _EditProfileScreen extends StatefulWidget {
  const _EditProfileScreen({
    required this.name,
    required this.city,
    required this.bio,
  });

  final String name;
  final String city;
  final String bio;

  @override
  State<_EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<_EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _city = TextEditingController(text: widget.city);
  late final _bio = TextEditingController(text: widget.bio);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _bio.dispose();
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
      if (!mounted) return;
      Navigator.pop(context, <String, String>{
        'name': _name.text.trim(),
        'city': _city.text.trim(),
        'bio': _bio.text.trim(),
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Could not save your profile.',
              'প্রোফাইল সেভ করা যায়নি।',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Edit profile', 'প্রোফাইল এডিট'))),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _name,
            enabled: !_busy,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.tr('Name', 'নাম'),
              prefixIcon: const Icon(Icons.person_outline),
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? context.tr('Enter your name.', 'নাম লিখুন।')
                : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _city,
            enabled: !_busy,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: context.tr('City', 'শহর'),
              prefixIcon: const Icon(Icons.location_city_outlined),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _bio,
            enabled: !_busy,
            maxLength: 1000,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: context.tr('About you', 'আপনার সম্পর্কে'),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : Text(context.tr('Save profile', 'প্রোফাইল সেভ করুন')),
          ),
        ],
      ),
    ),
  );
}
