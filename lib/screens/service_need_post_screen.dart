import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/service_data.dart';
import '../models/service_models.dart';
import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';
import '../services/service_need_service.dart';
import '../theme/app_colors.dart';
import 'service_needs_screen.dart';

class ServiceNeedPostScreen extends StatefulWidget {
  const ServiceNeedPostScreen({super.key, this.initialCategoryId});

  final String? initialCategoryId;

  @override
  State<ServiceNeedPostScreen> createState() => _ServiceNeedPostScreenState();
}

class _ServiceNeedPostScreenState extends State<ServiceNeedPostScreen> {
  final _formKey = GlobalKey<FormState>();

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _area = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  final List<File> _images = [];

  late final List<ServiceDefinition> _categories;
  late String _categoryId;

  DateTime? _preferredDate;
  String _preferredTime = 'Flexible';

  bool _urgent = false;
  bool _atHomeService = true;
  bool _saving = false;

  static const _maxImages = 5;

  static const _times = ['Flexible', 'Morning', 'Afternoon', 'Evening'];

  @override
  void initState() {
    super.initState();

    _categories = ServiceData.allServices
        .where((service) => service.id != 'more')
        .toList();

    if (_categories.isEmpty) {
      throw StateError('No service categories configured.');
    }

    final requested = widget.initialCategoryId?.trim();

    _categoryId =
        requested != null &&
            _categories.any((service) => service.id == requested)
        ? requested
        : _categories.first.id;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _area.dispose();
    super.dispose();
  }

  ServiceDefinition get _selectedCategory {
    return _categories.firstWhere(
      (service) => service.id == _categoryId,
      orElse: () => _categories.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedCategory;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        title: Text(
          context.tr('Post a service need', 'সার্ভিস চাহিদা পোস্ট করুন'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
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
          child: FilledButton.icon(
            onPressed: _saving ? null : _publish,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.campaign_outlined),
            label: Text(
              _saving
                  ? context.tr('Posting…', 'পোস্ট হচ্ছে…')
                  : context.tr(
                      'Post service need',
                      'সার্ভিস চাহিদা পোস্ট করুন',
                    ),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
          child: Column(
            children: [
              _intro(selected),
              const SizedBox(height: 12),
              _section(
                title: 'What do you need?',
                icon: Icons.home_repair_service_outlined,
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _categoryId,
                      isExpanded: true,
                      decoration: _input(
                        label: 'Service category',
                        icon: selected.icon,
                      ),
                      items: _categories
                          .map(
                            (service) => DropdownMenuItem(
                              value: service.id,
                              child: Text(
                                service.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }

                        setState(() {
                          _categoryId = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _title,
                      maxLength: 80,
                      decoration: _input(
                        label: 'Job title',
                        hint: 'e.g. AC is not cooling properly',
                        icon: Icons.title_rounded,
                      ),
                      validator: (value) {
                        if ((value?.trim().length ?? 0) < 5) {
                          return 'Write a clear job title.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _description,
                      minLines: 4,
                      maxLines: 7,
                      maxLength: 700,
                      decoration: _input(
                        label: 'Describe the problem',
                        hint: 'Explain what happened and what work you need.',
                        icon: Icons.notes_rounded,
                      ),
                      validator: (value) {
                        if ((value?.trim().length ?? 0) < 10) {
                          return 'Add a little more detail.';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              _section(
                title: 'Photos',
                icon: Icons.photo_library_outlined,
                subtitle: 'Optional • Up to $_maxImages photos.',
                child: _photoPicker(),
              ),
              _section(
                title: 'Service Area',
                icon: Icons.location_on_outlined,
                subtitle:
                    'Only area-level location is shared before booking. Do not enter your exact flat/house number.',
                child: TextFormField(
                  controller: _area,
                  decoration: _input(
                    label: 'Area / location',
                    hint: 'e.g. Dhanmondi, Dhaka',
                    icon: Icons.map_outlined,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Add your service area.';
                    }
                    return null;
                  },
                ),
              ),
              _section(
                title: 'When do you need it?',
                icon: Icons.event_outlined,
                child: Column(
                  children: [
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(13),
                      child: InputDecorator(
                        decoration: _input(
                          label: 'Preferred date',
                          icon: Icons.calendar_today_outlined,
                        ),
                        child: Text(
                          _preferredDate == null
                              ? 'Flexible date'
                              : _formatDate(_preferredDate!),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _preferredTime,
                      decoration: _input(
                        label: 'Preferred time',
                        icon: Icons.schedule_outlined,
                      ),
                      items: _times
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _preferredTime = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _urgent,
                      onChanged: (value) {
                        setState(() {
                          _urgent = value;
                        });
                      },
                      activeThumbColor: AppColors.primary,
                      title: const Text(
                        'Urgent Service',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: const Text(
                        'Matched providers can see that faster help is needed.',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _atHomeService,
                      onChanged: (value) {
                        setState(() {
                          _atHomeService = value;
                        });
                      },
                      activeThumbColor: AppColors.primary,
                      title: const Text(
                        'Service at my location',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: const Text(
                        'Provider needs to come to your area.',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _privacyCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _intro(ServiceDefinition selected) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: selected.color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(selected.icon, color: selected.color),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tell Griyo what you need',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Matched providers can offer to help with your job.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoPicker() {
    return Column(
      children: [
        if (_images.isNotEmpty) ...[
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.file(
                        _images[index],
                        width: 82,
                        height: 82,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      right: 3,
                      top: 3,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _images.removeAt(index);
                          });
                        },
                        child: Container(
                          width: 23,
                          height: 23,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .62),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 9),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _images.length >= _maxImages ? null : _pickImages,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(
              _images.isEmpty
                  ? 'Add Photos'
                  : 'Add More (${_images.length}/$_maxImages)',
            ),
          ),
        ),
      ],
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    String? subtitle,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 11),
          child,
        ],
      ),
    );
  }

  Widget _privacyCard() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.successBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: Color(0xFF15803D)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your phone number and exact home address are not posted. Matched providers send offers through Griyo; you can talk in Griyo Chat after booking.',
              style: TextStyle(
                color: Color(0xFF166534),
                fontSize: 9.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _input({
    required String label,
    String? hint,
    IconData? icon,
    String? prefix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      prefixIcon: icon == null
          ? null
          : Icon(icon, size: 19, color: AppColors.textMuted),
      filled: true,
      fillColor: AppColors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: AppColors.primary),
      ),
    );
  }

  Future<void> _pickImages() async {
    final remaining = _maxImages - _images.length;

    if (remaining <= 0) return;

    try {
      final picked = await _picker.pickMultiImage(imageQuality: 82);

      if (!mounted || picked.isEmpty) {
        return;
      }

      setState(() {
        _images.addAll(picked.take(remaining).map((item) => File(item.path)));
      });
    } catch (_) {
      _message('ছবি নির্বাচন করা যাচ্ছে না।');
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();

    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
      initialDate: _preferredDate ?? now,
    );

    if (!mounted || selected == null) {
      return;
    }

    setState(() {
      _preferredDate = selected;
    });
  }

  Future<void> _publish() async {
    FocusScope.of(context).unfocus();

    if (_formKey.currentState?.validate() != true) {
      _message(
        context.tr('Check the highlighted fields.', 'চিহ্নিত ঘরগুলো ঠিক করুন।'),
      );
      return;
    }

    if (AuthService.currentUser == null) {
      _message('পোস্ট করার আগে লগইন করুন।');
      return;
    }

    if (_saving) return;

    setState(() {
      _saving = true;
    });

    try {
      List<String> imageUrls = const [];

      if (_images.isNotEmpty) {
        imageUrls = await CloudinaryService.uploadMultipleImages(
          _images.map((file) => file.path).toList(),
        );

        if (imageUrls.length != _images.length) {
          throw Exception('Some photos could not be uploaded.');
        }
      }

      final category = _selectedCategory;

      final postId = await ServiceNeedService.createMarketplaceNeed(
        categoryId: category.id,
        categoryTitle: category.title,
        title: _title.text,
        description: _description.text,
        imageUrls: imageUrls,
        area: _area.text,
        preferredDate: _preferredDate,
        preferredTime: _preferredTime,
        urgent: _urgent,
        atHomeService: _atHomeService,
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ServiceNeedDetailsScreen(needId: postId),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
      );
  }

  static String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');

    return '$day/$month/${value.year}';
  }
}
