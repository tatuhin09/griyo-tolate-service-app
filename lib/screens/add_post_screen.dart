import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../models/tolet_post.dart';
import '../services/cloudinary_service.dart';
import '../theme/app_colors.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'location_picker_screen.dart';

class AddPostScreen extends StatefulWidget {
  const AddPostScreen({super.key});

  @override
  State<AddPostScreen> createState() => _AddPostScreenState();
}

class _AddPostScreenState extends State<AddPostScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _priceController = TextEditingController();
  final _contactController = TextEditingController();
  final _descriptionController = TextEditingController();
  String _selectedCategory = 'ফ্যামিলি';
  bool _isSaving = false;
  LatLng? _pickedLatLng;
  String? _pickedAddress;

  final List<File> _selectedImages = [];
  final ImagePicker _picker = ImagePicker();
  static const int _maxImages = 6;

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _priceController.dispose();
    _contactController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_selectedImages.length >= _maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('সর্বোচ্চ $_maxImages টি ছবি যোগ করা যাবে')),
      );
      return;
    }

    final pickedFiles = await _picker.pickMultiImage(imageQuality: 70);
    if (pickedFiles.isEmpty) return;

    setState(() {
      final remaining = _maxImages - _selectedImages.length;
      _selectedImages.addAll(
        pickedFiles.take(remaining).map((f) => File(f.path)),
      );
    });
  }

  void _removeImage(int index) {
    setState(() => _selectedImages.removeAt(index));
  }

  Widget _buildImageTile({required Widget child, VoidCallback? onTap}) {
    return Material(
      color: const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 100, height: 100, child: child),
      ),
    );
  }

  Widget _buildInput({
    required String label,
    required TextEditingController controller,
    String? hintText,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    const categories = ['ফ্যামিলি', 'ব্যাচেলর', 'সাবলেট', 'মেস'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: categories.map((category) {
        return ChoiceChip(
          label: Text(category),
          selected: _selectedCategory == category,
          selectedColor: AppColors.primary.withValues(alpha: 0.15),
          labelStyle: TextStyle(
            color: _selectedCategory == category
                ? AppColors.primary
                : AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => setState(() => _selectedCategory = category),
        );
      }).toList(),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      List<String> imageUrls = [];

      if (_selectedImages.isNotEmpty) {
        imageUrls = await CloudinaryService.uploadMultipleImages(
          _selectedImages.map((f) => f.path).toList(),
        );

        if (imageUrls.isEmpty && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('ছবি আপলোড করতে সমস্যা হয়েছে, আবার চেষ্টা করুন'),
            ),
          );
          setState(() => _isSaving = false);
          return;
        }
      }

      final post = ToLetPost(
        id: '',
        title: _titleController.text,
        location: _locationController.text,
        price: _priceController.text,
        category: _selectedCategory,
        contactNumber: _contactController.text,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        imageUrls: imageUrls,
        latitude: _pickedLatLng?.latitude,
        longitude: _pickedLatLng?.longitude,
      );

      await FirebaseFirestore.instance.collection('posts').add(post.toMap());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('পোস্ট করতে সমস্যা হয়েছে: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('নতুন পোস্ট করুন'),
        elevation: 0,
        backgroundColor: AppColors.primary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Material(
                borderRadius: BorderRadius.circular(24),
                color: Colors.white,
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'বাসার ছবি',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'সর্বোচ্চ $_maxImages টি ছবি যোগ করতে পারেন',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            ..._selectedImages.asMap().entries.map((entry) {
                              final index = entry.key;
                              final file = entry.value;
                              return Stack(
                                children: [
                                  _buildImageTile(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Image.file(
                                        file,
                                        width: 100,
                                        height: 100,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: GestureDetector(
                                      onTap: () => _removeImage(index),
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: const BoxDecoration(
                                          color: Colors.black54,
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
                            }),
                            if (_selectedImages.length < _maxImages)
                              _buildImageTile(
                                onTap: _pickImages,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: const [
                                    Icon(
                                      Icons.add_a_photo_outlined,
                                      color: Colors.grey,
                                      size: 28,
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      'ছবি যোগ করুন',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _buildInput(
                          label: 'শিরোনাম',
                          controller: _titleController,
                          validator: (v) =>
                              (v == null || v.isEmpty) ? 'শিরোনাম দিন' : null,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _buildInput(
                                label: 'লোকেশন',
                                controller: _locationController,
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'লোকেশন দিন'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(top: 20),
                              child: SizedBox(
                                height: 48,
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    final result =
                                        await Navigator.push<dynamic>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const LocationPickerScreen(),
                                          ),
                                        );
                                    if (result != null && context.mounted) {
                                      setState(() {
                                        _pickedLatLng = result.latLng;
                                        _pickedAddress = result.address;
                                        _locationController.text =
                                            _pickedAddress ??
                                            'লোকেশন নির্বাচিত';
                                      });
                                    }
                                  },
                                  icon: const Icon(Icons.location_on, size: 18),
                                  label: const Text('মানচিত্র'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _buildInput(
                                label: 'ভাড়া (৳)',
                                controller: _priceController,
                                keyboardType: TextInputType.number,
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'ভাড়া দিন'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildInput(
                                label: 'মোবাইল নাম্বার',
                                controller: _contactController,
                                keyboardType: TextInputType.phone,
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'মোবাইল নাম্বার দিন'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'ক্যাটাগরি',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildCategoryChips(),
                        const SizedBox(height: 18),
                        _buildInput(
                          label: 'বিস্তারিত বিবরণ (ঐচ্ছিক)',
                          controller: _descriptionController,
                          maxLines: 5,
                          maxLength: 500,
                          hintText:
                              'যেমন: গ্যাস, লিফট, ওয়াইফাই সুবিধা ইত্যাদি',
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 0,
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'পোস্ট প্রকাশ করুন',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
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
      ),
    );
  }
}
