import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';
import '../theme/app_colors.dart';

class ProviderProfileEditScreen extends StatefulWidget {
  const ProviderProfileEditScreen({super.key, required this.initialProfile});

  final Map<String, dynamic> initialProfile;

  @override
  State<ProviderProfileEditScreen> createState() =>
      _ProviderProfileEditScreenState();
}

class _ProviderProfileEditScreenState extends State<ProviderProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _businessName;
  late final TextEditingController _professionalTitle;
  late final TextEditingController _bio;
  late final TextEditingController _serviceArea;
  late final TextEditingController _serviceAreas;
  late final TextEditingController _experienceYears;
  late final TextEditingController _languages;
  late final TextEditingController _serviceRadius;
  late final TextEditingController _establishedYear;
  late final TextEditingController _teamSize;
  late final TextEditingController _businessType;
  late final TextEditingController _serviceGuarantee;
  late final TextEditingController _warrantyDays;
  late final TextEditingController _cancellationPolicy;

  bool _availableNow = true;
  bool _emergencyService = false;
  bool _saving = false;

  String _responseTime = 'Within a few hours';
  String _unavailableStatus = 'Booking for later';

  String? _coverUrl;
  XFile? _newCover;
  final List<String> _portfolioUrls = [];
  final List<XFile> _newPortfolio = [];

  Map<String, dynamic> get _initialMeta {
    final value = widget.initialProfile['serviceProvider'];
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  dynamic _value(String key) {
    final nested = _initialMeta[key];
    if (nested != null) return nested;
    return widget.initialProfile[key];
  }

  String _text(String key) => _value(key)?.toString().trim() ?? '';

  bool _bool(String key, {bool fallback = false}) {
    final value = _value(key);
    return value is bool ? value : fallback;
  }

  List<String> _list(String key) {
    final value = _value(key);
    if (value is! Iterable) return [];

    return value
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  String _initialExperienceYears() {
    final direct = _text('experienceYears');
    if (direct.isNotEmpty) return direct;

    final match = RegExp(r'\d+').firstMatch(_text('experience'));
    return match?.group(0) ?? '';
  }

  String _initialProviderPhoto() {
    for (final key in ['providerPhotoUrl', 'photoUrl', 'userPhotoUrl']) {
      final value = _text(key);
      if (value.isNotEmpty) return value;
    }

    return '';
  }

  @override
  void initState() {
    super.initState();

    _businessName = TextEditingController(text: _text('businessName'));
    _professionalTitle = TextEditingController(
      text: _text('professionalTitle'),
    );
    _bio = TextEditingController(text: _text('bio'));
    _serviceArea = TextEditingController(text: _text('serviceArea'));
    _serviceAreas = TextEditingController(
      text: _list('serviceAreas').join(', '),
    );
    _experienceYears = TextEditingController(text: _initialExperienceYears());
    _languages = TextEditingController(text: _list('languages').join(', '));
    _serviceRadius = TextEditingController(text: _text('serviceRadiusKm'));
    _establishedYear = TextEditingController(text: _text('establishedYear'));
    _teamSize = TextEditingController(text: _text('teamSize'));
    _businessType = TextEditingController(text: _text('businessType'));
    _serviceGuarantee = TextEditingController(text: _text('serviceGuarantee'));
    _warrantyDays = TextEditingController(text: _text('warrantyDays'));
    _cancellationPolicy = TextEditingController(
      text: _text('cancellationPolicy'),
    );

    _availableNow = _bool('availableNow', fallback: true);
    _emergencyService = _bool('emergencyService');

    final response = _text('responseTime');
    if (_responseOptions.contains(response)) {
      _responseTime = response;
    }

    final availability = _text('availabilityStatus');
    if (_unavailableOptions.contains(availability)) {
      _unavailableStatus = availability;
    }

    final cover = _text('coverPhotoUrl');
    _coverUrl = cover.isEmpty ? null : cover;
    _portfolioUrls.addAll(_list('portfolioUrls').take(8));
  }

  static const _responseOptions = [
    'Under 15 minutes',
    'Within 1 hour',
    'Within a few hours',
    'Within a day',
  ];

  static const _unavailableOptions = [
    'Booking for later',
    'Busy today',
    'Currently unavailable',
  ];

  @override
  void dispose() {
    for (final controller in [
      _businessName,
      _professionalTitle,
      _bio,
      _serviceArea,
      _serviceAreas,
      _experienceYears,
      _languages,
      _serviceRadius,
      _establishedYear,
      _teamSize,
      _businessType,
      _serviceGuarantee,
      _warrantyDays,
      _cancellationPolicy,
    ]) {
      controller.dispose();
    }

    super.dispose();
  }

  List<String> _commaList(String value, {int limit = 16}) {
    final result = <String>[];

    for (final item in value.split(',')) {
      final clean = item.trim();
      if (clean.isEmpty || result.contains(clean)) continue;
      result.add(clean);
      if (result.length == limit) break;
    }

    return result;
  }

  int? _positiveInt(String value) {
    final parsed = int.tryParse(value.trim());
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  double? _positiveDouble(String value) {
    final parsed = double.tryParse(value.trim());
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  String _limited(String value, int maxLength) {
    final clean = value.trim();
    return clean.length <= maxLength ? clean : clean.substring(0, maxLength);
  }

  String? _wholeNumberValidator(String? value, {required int maximum}) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return null;

    final number = int.tryParse(clean);
    if (number == null || number < 0 || number > maximum) {
      return '০ থেকে $maximum-এর মধ্যে সংখ্যা দিন';
    }

    return null;
  }

  String? _decimalNumberValidator(String? value, {required double maximum}) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return null;

    final number = double.tryParse(clean);
    if (number == null || number < 0 || number > maximum) {
      return '০ থেকে ${maximum.toInt()}-এর মধ্যে সংখ্যা দিন';
    }

    return null;
  }

  Future<void> _pickCover() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 84,
      maxWidth: 1800,
    );

    if (file == null || !mounted) return;
    setState(() => _newCover = file);
  }

  Future<void> _pickPortfolio() async {
    final remaining = 8 - _portfolioUrls.length - _newPortfolio.length;

    if (remaining <= 0) {
      _message('সর্বোচ্চ ৮টি portfolio photo রাখা যাবে।');
      return;
    }

    final files = await _picker.pickMultiImage(
      imageQuality: 82,
      maxWidth: 1600,
    );

    if (files.isEmpty || !mounted) return;

    setState(() {
      _newPortfolio.addAll(files.take(remaining));
    });
  }

  void _message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate() || _saving) return;

    final uid = AuthService.uid;
    if (uid == null || uid.isEmpty) {
      _message('Profile save করতে আবার login করুন।');
      return;
    }

    setState(() => _saving = true);

    try {
      var coverUrl = _coverUrl;

      if (_newCover != null) {
        coverUrl = await CloudinaryService.uploadImage(_newCover!.path);
        if (coverUrl == null || coverUrl.isEmpty) {
          throw Exception('Cover upload failed');
        }
      }

      final portfolio = List<String>.from(_portfolioUrls);

      for (final file in _newPortfolio) {
        final url = await CloudinaryService.uploadImage(file.path);
        if (url == null || url.isEmpty) {
          throw Exception('Portfolio upload failed');
        }
        portfolio.add(url);
      }

      final profile = <String, dynamic>{
        'providerId': uid,
        'enabled': true,
        'profileStatus': 'published',
        'providerName': _limited(AuthService.displayName, 100),
        'providerPhotoUrl': (AuthService.photoUrl ?? '').trim().isNotEmpty
            ? AuthService.photoUrl!.trim()
            : _initialProviderPhoto(),
        'phoneVerified': (AuthService.currentUser?.phoneNumber ?? '')
            .trim()
            .isNotEmpty,
        'businessName': _businessName.text.trim(),
        'professionalTitle': _professionalTitle.text.trim(),
        'bio': _bio.text.trim(),
        'serviceArea': _serviceArea.text.trim(),
        'serviceAreas': _commaList(_serviceAreas.text),
        'experienceYears': _positiveInt(_experienceYears.text) ?? 0,
        'languages': _commaList(_languages.text, limit: 8),
        'responseTime': _responseTime,
        'availableNow': _availableNow,
        'availabilityStatus': _availableNow
            ? 'Available Now'
            : _unavailableStatus,
        'emergencyService': _emergencyService,
        'serviceRadiusKm': _positiveDouble(_serviceRadius.text) ?? 0,
        'coverPhotoUrl': coverUrl ?? '',
        'portfolioUrls': portfolio.take(8).toList(),
        'establishedYear': _establishedYear.text.trim(),
        'teamSize': _teamSize.text.trim(),
        'businessType': _businessType.text.trim(),
        'serviceGuarantee': _serviceGuarantee.text.trim(),
        'warrantyDays': _positiveInt(_warrantyDays.text) ?? 0,
        'cancellationPolicy': _cancellationPolicy.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final ref = FirebaseFirestore.instance
          .collection('provider_profiles')
          .doc(uid);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final current = await transaction.get(ref);

        transaction.set(ref, {
          ...profile,
          if (!current.exists) 'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      if (!mounted) return;

      _message('Public provider profile updated.');
      Navigator.pop(context, true);
    } catch (_) {
      _message('Profile save করা যায়নি। Internet ও permission check করুন।');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit Public Profile',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            Text(
              'Customers will see this information',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
          children: [
            _completionHint(),
            const SizedBox(height: 12),
            _section(
              icon: Icons.wallpaper_rounded,
              title: 'Cover & Work Photos',
              subtitle: 'Real work photos help customers trust your profile.',
              child: Column(
                children: [
                  _coverPicker(),
                  const SizedBox(height: 13),
                  _portfolioPicker(),
                ],
              ),
            ),
            _section(
              icon: Icons.badge_outlined,
              title: 'Professional Identity',
              subtitle: 'Use a clear title that explains what you do.',
              child: Column(
                children: [
                  _field(
                    controller: _businessName,
                    label: 'Business or display name (optional)',
                    icon: Icons.storefront_outlined,
                    maxLength: 80,
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _professionalTitle,
                    label: 'Professional title',
                    hint: 'Example: AC & Refrigerator Technician',
                    icon: Icons.home_repair_service_outlined,
                    maxLength: 80,
                    required: true,
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _bio,
                    label: 'About your service',
                    hint:
                        'Experience, work quality and what customers can expect',
                    icon: Icons.notes_rounded,
                    minLines: 4,
                    maxLines: 7,
                    maxLength: 700,
                    required: true,
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          controller: _experienceYears,
                          label: 'Experience',
                          hint: 'Years',
                          icon: Icons.workspace_premium_outlined,
                          keyboardType: TextInputType.number,
                          validator: (value) =>
                              _wholeNumberValidator(value, maximum: 80),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _field(
                          controller: _languages,
                          label: 'Languages',
                          hint: 'Bangla, English',
                          icon: Icons.language_rounded,
                          maxLength: 200,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  _dropdown(
                    label: 'Typical response time',
                    icon: Icons.schedule_outlined,
                    value: _responseTime,
                    items: _responseOptions,
                    onChanged: (value) {
                      if (value != null) setState(() => _responseTime = value);
                    },
                  ),
                ],
              ),
            ),
            _section(
              icon: Icons.map_outlined,
              title: 'Service Coverage',
              subtitle: 'Tell customers where you can provide service.',
              child: Column(
                children: [
                  _field(
                    controller: _serviceArea,
                    label: 'Primary service area',
                    hint: 'Example: Mirpur, Dhaka',
                    icon: Icons.location_on_outlined,
                    maxLength: 100,
                    required: true,
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _serviceAreas,
                    label: 'Other areas (comma separated)',
                    hint: 'Uttara, Dhanmondi, Mohammadpur',
                    icon: Icons.add_location_alt_outlined,
                    maxLength: 400,
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _serviceRadius,
                    label: 'Approximate service radius',
                    hint: 'Kilometres',
                    icon: Icons.near_me_outlined,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) =>
                        _decimalNumberValidator(value, maximum: 500),
                  ),
                ],
              ),
            ),
            _section(
              icon: Icons.event_available_outlined,
              title: 'Availability',
              subtitle:
                  'Keep this current so customers know when to contact you.',
              child: Column(
                children: [
                  _switchTile(
                    icon: Icons.online_prediction_rounded,
                    title: 'Available now',
                    subtitle: 'Show a green availability status',
                    value: _availableNow,
                    onChanged: (value) => setState(() => _availableNow = value),
                  ),
                  if (!_availableNow) ...[
                    const SizedBox(height: 11),
                    _dropdown(
                      label: 'Current status',
                      icon: Icons.event_busy_outlined,
                      value: _unavailableStatus,
                      items: _unavailableOptions,
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _unavailableStatus = value);
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 11),
                  _switchTile(
                    icon: Icons.bolt_rounded,
                    title: 'Emergency service',
                    subtitle: 'Accept urgent customer requests',
                    value: _emergencyService,
                    accent: const Color(0xFFF97316),
                    onChanged: (value) {
                      setState(() => _emergencyService = value);
                    },
                  ),
                ],
              ),
            ),
            _section(
              icon: Icons.business_outlined,
              title: 'Business Information',
              subtitle: 'Optional—leave blank if you work independently.',
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          controller: _establishedYear,
                          label: 'Established',
                          hint: '2020',
                          icon: Icons.calendar_month_outlined,
                          keyboardType: TextInputType.number,
                          maxLength: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _field(
                          controller: _teamSize,
                          label: 'Team size',
                          hint: '1–5 people',
                          icon: Icons.groups_outlined,
                          maxLength: 40,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _businessType,
                    label: 'Business type',
                    hint: 'Independent / Company / Team',
                    icon: Icons.business_center_outlined,
                    maxLength: 80,
                  ),
                ],
              ),
            ),
            _section(
              icon: Icons.policy_outlined,
              title: 'Charges & Service Policies',
              subtitle: 'Optional information shown before a request is sent.',
              child: Column(
                children: [
                  _field(
                    controller: _serviceGuarantee,
                    label: 'Service guarantee',
                    hint: 'Example: Free revisit within 7 days',
                    icon: Icons.shield_outlined,
                    maxLength: 180,
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _warrantyDays,
                    label: 'Warranty days',
                    hint: '0 if not offered',
                    icon: Icons.verified_outlined,
                    keyboardType: TextInputType.number,
                    validator: (value) =>
                        _wholeNumberValidator(value, maximum: 3650),
                  ),
                  const SizedBox(height: 11),
                  _field(
                    controller: _cancellationPolicy,
                    label: 'Cancellation policy',
                    hint: 'Explain any cancellation charge or notice period',
                    icon: Icons.event_busy_outlined,
                    maxLines: 3,
                    maxLength: 240,
                  ),
                ],
              ),
            ),
            _privacyNote(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded),
              label: Text(
                _saving ? 'Saving profile...' : 'Save Public Profile',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _completionHint() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5145CD), Color(0xFF7667FF)],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 25),
          SizedBox(width: 11),
          Expanded(
            child: Text(
              'Complete information and real work photos help customers choose you faster.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                height: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _coverPicker() {
    final hasImage = _newCover != null || _coverUrl?.isNotEmpty == true;

    return InkWell(
      onTap: _pickCover,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 150,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_newCover != null)
              Image.file(File(_newCover!.path), fit: BoxFit.cover)
            else if (_coverUrl?.isNotEmpty == true)
              Image.network(
                _coverUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _imageFallback(),
              )
            else
              _imageFallback(),
            if (hasImage)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0x99000000)],
                  ),
                ),
              ),
            Align(
              alignment: hasImage ? Alignment.bottomCenter : Alignment.center,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: hasImage ? Colors.white : AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 18,
                        color: hasImage ? AppColors.primary : Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        hasImage ? 'Change cover' : 'Add cover photo',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: hasImage ? AppColors.primary : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imageFallback() {
    return const Center(
      child: Icon(
        Icons.add_photo_alternate_outlined,
        size: 42,
        color: AppColors.primary,
      ),
    );
  }

  Widget _portfolioPicker() {
    final total = _portfolioUrls.length + _newPortfolio.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Work portfolio',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '$total/8',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 88,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _addPhotoTile(),
              for (var index = 0; index < _portfolioUrls.length; index++) ...[
                const SizedBox(width: 8),
                _portfolioTile(
                  image: Image.network(
                    _portfolioUrls[index],
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _imageFallback(),
                  ),
                  onRemove: () {
                    setState(() => _portfolioUrls.removeAt(index));
                  },
                ),
              ],
              for (var index = 0; index < _newPortfolio.length; index++) ...[
                const SizedBox(width: 8),
                _portfolioTile(
                  image: Image.file(
                    File(_newPortfolio[index].path),
                    fit: BoxFit.cover,
                  ),
                  onRemove: () {
                    setState(() => _newPortfolio.removeAt(index));
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _addPhotoTile() {
    return InkWell(
      onTap: _pickPortfolio,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        width: 88,
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFFD8D5FF)),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: AppColors.primary, size: 27),
            SizedBox(height: 3),
            Text(
              'Add photos',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _portfolioTile({
    required Widget image,
    required VoidCallback onRemove,
  }) {
    return SizedBox(
      width: 88,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: image,
            ),
          ),
          Positioned(
            right: 4,
            top: 4,
            child: InkWell(
              onTap: onRemove,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 25,
                height: 25,
                decoration: const BoxDecoration(
                  color: Color(0xCC0F172A),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .025),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          child,
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    int minLines = 1,
    int maxLines = 1,
    int? maxLength,
    bool required = false,
    FormFieldValidator<String>? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      textInputAction: maxLines > 1
          ? TextInputAction.newline
          : TextInputAction.next,
      validator: (value) {
        if (required && (value == null || value.trim().isEmpty)) {
          return 'এই তথ্যটি দিন';
        }

        return validator?.call(value);
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 20),
        alignLabelWithHint: maxLines > 1,
        filled: true,
        fillColor: const Color(0xFFF9FAFC),
        counterStyle: const TextStyle(fontSize: 9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required IconData icon,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      items: items
          .map(
            (item) => DropdownMenuItem<String>(
              value: item,
              child: Text(item, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        filled: true,
        fillColor: const Color(0xFFF9FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Color accent = AppColors.primary,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 7, 10),
        decoration: BoxDecoration(
          color: value
              ? accent.withValues(alpha: .07)
              : const Color(0xFFF9FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: value ? accent.withValues(alpha: .28) : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: accent, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: accent,
            ),
          ],
        ),
      ),
    );
  }

  Widget _privacyNote() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFF3D98B)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.privacy_tip_outlined, color: Color(0xFF946A00), size: 21),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Your account phone is not edited here. Public Call availability follows the Contact Methods of your active service posts.',
              style: TextStyle(
                color: Color(0xFF755500),
                fontSize: 10.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
