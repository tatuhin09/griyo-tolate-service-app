import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';

class EditUserProfileScreen extends StatefulWidget {
  const EditUserProfileScreen({super.key, required this.initialProfile});

  final Map<String, dynamic> initialProfile;

  @override
  State<EditUserProfileScreen> createState() => _EditUserProfileScreenState();
}

class _EditUserProfileScreenState extends State<EditUserProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  late final TextEditingController _locationController;

  static const _identities = <String>[
    '',
    'Property Owner',
    'Agent / Broker',
    'Property Manager',
    'Business',
  ];

  late String _identity;
  late String _photoUrl;
  late String _coverUrl;
  XFile? _newPhoto;
  XFile? _newCover;
  bool _saving = false;

  String _text(String key, {String fallback = ''}) {
    final value = widget.initialProfile[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(
      text: _text('displayName', fallback: AuthService.displayName),
    );
    _bioController = TextEditingController(text: _text('bio'));
    _locationController = TextEditingController(text: _text('location'));

    final storedIdentity = _text('professionalIdentity');
    final identity = storedIdentity == 'Service Provider' ? '' : storedIdentity;
    _identity = _identities.contains(identity) ? identity : '';
    _photoUrl = _text('photoUrl', fallback: AuthService.photoUrl?.trim() ?? '');
    _coverUrl = _text('coverPhotoUrl');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _pickImage({
    required bool cover,
    required ImageSource source,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 84,
      maxWidth: cover ? 1800 : 1000,
      maxHeight: cover ? 1200 : 1000,
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (cover) {
        _newCover = picked;
      } else {
        _newPhoto = picked;
      }
    });
  }

  Future<void> _showPhotoMenu({required bool cover}) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        final hasImage = cover
            ? _newCover != null || _coverUrl.isNotEmpty
            : _newPhoto != null || _photoUrl.isNotEmpty;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickImage(cover: cover, source: ImageSource.gallery);
                  },
                ),
                if (!cover)
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: const Text('Take a photo'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _pickImage(cover: false, source: ImageSource.camera);
                    },
                  ),
                if (hasImage)
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.danger,
                    ),
                    title: const Text(
                      'Remove photo',
                      style: TextStyle(color: AppColors.danger),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        if (cover) {
                          _newCover = null;
                          _coverUrl = '';
                        } else {
                          _newPhoto = null;
                          _photoUrl = '';
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      var photoUrl = _photoUrl;
      var coverUrl = _coverUrl;

      if (_newPhoto != null) {
        final uploaded = await CloudinaryService.uploadImage(_newPhoto!.path);
        if (uploaded == null || uploaded.trim().isEmpty) {
          throw Exception('Profile photo upload failed.');
        }
        photoUrl = uploaded.trim();
      }

      if (_newCover != null) {
        final uploaded = await CloudinaryService.uploadImage(_newCover!.path);
        if (uploaded == null || uploaded.trim().isEmpty) {
          throw Exception('Cover photo upload failed.');
        }
        coverUrl = uploaded.trim();
      }

      await UserProfileService.saveProfile(
        displayName: _nameController.text,
        bio: _bioController.text,
        location: _locationController.text,
        professionalIdentity: _identity,
        photoUrl: photoUrl,
        coverPhotoUrl: coverUrl,
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      _message(
        error
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Invalid argument(s): ', ''),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Edit Profile',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: false,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            _photoEditor(),
            const SizedBox(height: 16),
            _section(
              title: 'Profile information',
              subtitle: 'This information appears on your public profile.',
              child: Column(
                children: [
                  _field(
                    controller: _nameController,
                    label: 'Display name',
                    icon: Icons.person_outline_rounded,
                    maxLength: 80,
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.length < 2) {
                        return 'Enter at least 2 characters.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _field(
                    controller: _bioController,
                    label: 'About you',
                    hint: 'Tell people a little about yourself',
                    icon: Icons.notes_rounded,
                    maxLength: 400,
                    maxLines: 5,
                  ),
                  const SizedBox(height: 14),
                  _field(
                    controller: _locationController,
                    label: 'Area / city',
                    hint: 'Example: Dhanmondi, Dhaka',
                    icon: Icons.location_on_outlined,
                    maxLength: 100,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _identity,
                    decoration: _decoration(
                      label: 'Professional identity (optional)',
                      icon: Icons.badge_outlined,
                    ),
                    items: _identities
                        .map(
                          (item) => DropdownMenuItem(
                            value: item,
                            child: Text(
                              item.isEmpty ? 'None — regular Griyo user' : item,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _identity = value ?? ''),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Professional identity is optional. To offer home services, use Provider Mode from Home Services; this choice does not enable or disable provider tools.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: .55,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.3,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                _saving ? 'Saving profile...' : 'Save Changes',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoEditor() {
    return Container(
      height: 230,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _coverImage(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x990F172A)],
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: _roundEditButton(
              icon: Icons.photo_camera_outlined,
              tooltip: 'Change cover',
              onTap: () => _showPhotoMenu(cover: true),
            ),
          ),
          Positioned(
            left: 20,
            bottom: 20,
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(child: _avatarImage()),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: _roundEditButton(
                        icon: Icons.edit_rounded,
                        tooltip: 'Change profile photo',
                        compact: true,
                        onTap: () => _showPhotoMenu(cover: false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile & cover photos',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Use clear, recent photos',
                      style: TextStyle(color: AppColors.border),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coverImage() {
    if (_newCover != null) {
      return Image.file(File(_newCover!.path), fit: BoxFit.cover);
    }
    if (_coverUrl.isNotEmpty) {
      return Image.network(
        _coverUrl,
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
          colors: [AppColors.primaryDark, Color(0xFF8B5CF6), Color(0xFFC4B5FD)],
        ),
      ),
    );
  }

  Widget _avatarImage() {
    if (_newPhoto != null) {
      return Image.file(File(_newPhoto!.path), fit: BoxFit.cover);
    }
    if (_photoUrl.isNotEmpty) {
      return Image.network(
        _photoUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _avatarFallback(),
      );
    }
    return _avatarFallback();
  }

  Widget _avatarFallback() {
    return const ColoredBox(
      color: AppColors.primaryLight,
      child: Icon(Icons.person_rounded, size: 52, color: AppColors.primary),
    );
  }

  Widget _roundEditButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    final size = compact ? 34.0 : 42.0;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: compact ? AppColors.primary : Colors.white,
        shape: const CircleBorder(),
        elevation: 3,
        child: InkWell(
          onTap: _saving ? null : onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: compact ? 18 : 21,
              color: compact ? Colors.white : AppColors.textDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  InputDecoration _decoration({
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: AppColors.background,
      counterStyle: const TextStyle(color: AppColors.textLight),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required int maxLength,
    String? hint,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: maxLines > 1 ? 3 : 1,
      textCapitalization: TextCapitalization.sentences,
      validator: validator,
      decoration: _decoration(label: label, icon: icon, hint: hint),
    );
  }
}
