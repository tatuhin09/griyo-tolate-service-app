import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/property/supabase_property_repository.dart';
import '../services/supabase_rental_requests.dart';
import '../core/localization/app_language.dart';
import '../core/property/rental_search.dart';

import '../services/auth_service.dart';
import '../services/provider_account_service.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_ui.dart';
import 'add_post_screen.dart';
import 'location_picker_screen.dart';
import 'login_screen.dart';
import 'provider_profile_edit_screen.dart';

// ============================================================
// POST TYPE SCREEN
// ============================================================

class PostTypeScreen extends StatelessWidget {
  const PostTypeScreen({super.key});

  static Future<bool> _ensureSignedIn(BuildContext context) async {
    if (AuthService.isSignedIn) return true;

    final loggedIn = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );

    if (!context.mounted) return false;
    return loggedIn == true && AuthService.isSignedIn;
  }

  Future<void> _openAfterLogin(BuildContext context, Widget screen) async {
    if (!await _ensureSignedIn(context) || !context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  static Future<void> openServicePost(BuildContext context) async {
    if (!await _ensureSignedIn(context) || !context.mounted) return;

    bool providerEnabled;
    try {
      providerEnabled = await ProviderAccountService.isProviderModeEnabled();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Provider account check করা যায়নি।')),
      );
      return;
    }

    if (!context.mounted) return;

    if (!providerEnabled) {
      final enableProvider = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Enable Provider Mode'),
          content: const Text(
            'Service publish করতে Provider Mode চালু হবে। এরপর Provider Center থেকে public profile ও services manage করতে পারবেন।',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Enable & Continue'),
            ),
          ],
        ),
      );

      if (enableProvider != true || !context.mounted) return;

      try {
        await ProviderAccountService.enableProviderMode();
      } catch (_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Provider Mode চালু করা যায়নি।')),
        );
        return;
      }
    }

    if (!context.mounted) return;

    final uid = AuthService.uid;
    if (uid == null) return;
    try {
      final profile = await FirebaseFirestore.instance
          .collection('provider_profiles')
          .doc(uid)
          .get();
      if (!context.mounted) return;
      final data = profile.data() ?? const <String, dynamic>{};
      if (data['enabled'] != true || data['profileStatus'] == 'draft') {
        final published = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => ProviderProfileEditScreen(initialProfile: data),
          ),
        );
        if (published != true || !context.mounted) return;
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Provider profile could not be loaded. Please try again.',
              'প্রোভাইডার প্রোফাইল লোড হয়নি। আবার চেষ্টা করুন।',
            ),
          ),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ServicePostScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(context.tr('Create a post', 'পোস্ট তৈরি করুন')),
      ),
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 19),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.20),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const GriyoBrandMark(size: 52, showWordmark: false),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(
                            'What do you want to post?',
                            'কী পোস্ট করতে চান?',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _PostOptionCard(
              icon: Icons.home_work_outlined,
              iconBackground: AppColors.primaryLight,
              iconColor: AppColors.primary,
              title: context.tr('Property for Rent', 'সম্পত্তি ভাড়া দিন'),
              description: context.tr(
                'List a house, flat, room, office, shop or other property.',
                'বাসা, ফ্ল্যাট, রুম, অফিস বা দোকানের বিজ্ঞাপন দিন।',
              ),
              tag: context.tr('OWNER / LANDLORD', 'বাড়ির মালিক'),
              buttonText: context.tr('Post property', 'ভাড়ার পোস্ট দিন'),
              onTap: () => _openAfterLogin(context, const AddPostScreen()),
            ),
            const SizedBox(height: 12),
            _PostOptionCard(
              icon: Icons.travel_explore_rounded,
              iconBackground: AppColors.successSoft,
              iconColor: AppColors.success,
              title: context.tr('Looking for a Home', 'বাসা খুঁজছি'),
              description: context.tr(
                'Share your budget and preferences so property owners can reach you.',
                'বাজেট ও পছন্দের এলাকা জানান, যাতে মালিকেরা যোগাযোগ করতে পারেন।',
              ),
              tag: context.tr('HOME SEEKER', 'বাসা খুঁজছেন'),
              buttonText: context.tr('Post what I need', 'চাহিদা পোস্ট করুন'),
              onTap: () =>
                  _openAfterLogin(context, const LookingForPostScreen()),
            ),
            const SizedBox(height: 12),
            _PostOptionCard(
              icon: Icons.home_repair_service_outlined,
              iconBackground: AppColors.warningSoft,
              iconColor: AppColors.warning,
              title: context.tr('Offer Home Services', 'হোম সার্ভিস দিন'),
              description: context.tr(
                'Publish your service and connect with nearby customers who need help.',
                'আপনার সার্ভিস প্রকাশ করুন এবং কাছাকাছি এলাকার গ্রাহকদের কাছ থেকে বুকিং পান।',
              ),
              tag: context.tr('SERVICE PROVIDER', 'সার্ভিস প্রোভাইডার'),
              buttonText: context.tr('Post service', 'সার্ভিস পোস্ট করুন'),
              onTap: () => openServicePost(context),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                'You can manage every post later from your profile.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostOptionCard extends StatelessWidget {
  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String description;
  final String tag;
  final String buttonText;
  final VoidCallback onTap;

  const _PostOptionCard({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.tag,
    required this.buttonText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow.withValues(alpha: 0.035),
                blurRadius: 20,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: iconColor, size: 25),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag,
                      style: TextStyle(
                        color: iconColor,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .55,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          buttonText,
                          style: TextStyle(
                            color: iconColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: iconColor,
                        ),
                      ],
                    ),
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

// ============================================================
// LOOKING FOR POST SCREEN
// ============================================================

class LookingForPostScreen extends StatefulWidget {
  const LookingForPostScreen({super.key});

  @override
  State<LookingForPostScreen> createState() => _LookingForPostScreenState();
}

class _LookingForPostScreenState extends State<LookingForPostScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _draftId = SupabasePropertyRepository.draftId();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _minBudgetController = TextEditingController();
  final _maxBudgetController = TextEditingController();
  final _bedroomController = TextEditingController();
  final _phoneController = TextEditingController();

  String _lookingFor = 'Apartment / Flat';
  String _furnishing = 'Any';
  String _moveIn = 'Flexible';
  String _preferredTenant = 'Any';

  bool _saving = false;
  LatLng? _preferredArea;

  final Set<String> _features = {};
  final Set<String> _contactMethods = {
    'Griyo Chat',
    if (NativeSupabaseAuth.enabled) 'Call',
  };

  static const Color _primary = AppColors.primary;
  static const Color _background = AppColors.background;
  static const Color _textDark = AppColors.textDark;
  static const Color _textMuted = AppColors.textMuted;
  static const Color _border = AppColors.border;

  static const List<String> _lookingTypes = [
    'Apartment / Flat',
    'House',
    'Single Room',
    'Roommate',
    'Sublet',
    'Hostel / Mess',
    'Studio Apartment',
    'Shared Apartment',
    'Other',
  ];

  static const List<String> _featuresList = [
    'Attached Bath',
    'Balcony',
    'Parking',
    'Lift',
    'Gas',
    'Water',
    'Wi-Fi',
    'Security',
    'CCTV',
    'Generator',
    'Furnished',
    'Pet Friendly',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _minBudgetController.dispose();
    _maxBudgetController.dispose();
    _bedroomController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool _isValidBangladeshiPhone(String value) {
    try {
      AuthService.normalizeBangladeshPhone(value);
      return true;
    } on FormatException {
      return false;
    }
  }

  void _toggleFeature(String value) {
    setState(() {
      if (_features.contains(value)) {
        _features.remove(value);
      } else {
        _features.add(value);
      }
    });
  }

  void _toggleContact(String value) {
    setState(() {
      if (_contactMethods.contains(value)) {
        _contactMethods.remove(value);
      } else {
        _contactMethods.add(value);
      }
    });
  }

  void _message(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _pickPreferredArea() async {
    final picked = await Navigator.push<LocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _preferredArea,
          choosingSearchArea: true,
        ),
      ),
    );
    if (picked != null && mounted) {
      final point = picked.latLng;
      setState(() {
        _preferredArea = LatLng(
          (point.latitude * 100).round() / 100,
          (point.longitude * 100).round() / 100,
        );
      });
    }
  }

  Future<void> _publish() async {
    FocusScope.of(context).unfocus();

    if (_formKey.currentState?.validate() != true) {
      _message(
        context.tr(
          'Check the highlighted fields before publishing.',
          'পোস্ট করার আগে চিহ্নিত ঘরগুলো ঠিক করুন।',
        ),
      );
      return;
    }

    if (_contactMethods.isEmpty) {
      _message('কমপক্ষে একটি contact method নির্বাচন করুন।');
      return;
    }

    final uid = AuthService.uid;

    if (uid == null) {
      _message('পোস্ট করার আগে লগইন করুন।');
      return;
    }

    final minBudget = rentalAmount(_minBudgetController.text);
    final maxBudget = rentalAmount(_maxBudgetController.text);
    final bedrooms = rentalAmount(_bedroomController.text);
    if ((_minBudgetController.text.trim().isNotEmpty && minBudget == null) ||
        (_maxBudgetController.text.trim().isNotEmpty && maxBudget == null) ||
        (_bedroomController.text.trim().isNotEmpty &&
            (bedrooms == null || bedrooms != bedrooms.round()))) {
      _message(
        context.tr(
          'Enter valid amounts and a whole number of bedrooms.',
          'সঠিক বাজেট এবং পূর্ণ সংখ্যায় বেডরুম লিখুন।',
        ),
      );
      return;
    }

    if (minBudget != null && maxBudget != null && minBudget > maxBudget) {
      _message('Minimum budget maximum budget-এর চেয়ে বেশি হতে পারে না।');
      return;
    }

    if (NativeSupabaseAuth.enabled &&
        (_titleController.text.trim().runes.length < 3 ||
            _locationController.text.trim().runes.length < 2 ||
            (minBudget != null && minBudget >= 1000000000) ||
            (maxBudget != null && maxBudget >= 1000000000) ||
            (bedrooms != null && bedrooms > 100))) {
      _message(
        context.tr(
          'Use a clear title, area, and valid budget and bedroom count.',
          'স্পষ্ট শিরোনাম ও এলাকা দিন, আর বাজেট ও বেডরুমের সংখ্যা মিলিয়ে দেখুন।',
        ),
      );
      return;
    }

    if (_saving) return;

    setState(() {
      _saving = true;
    });

    try {
      final data = <String, dynamic>{
        'userId': uid,
        'userName': AuthService.displayName,
        'userEmail': null,
        'userPhotoUrl': AuthService.photoUrl,
        'userPhone': _contactMethods.contains('Call')
            ? AuthService.normalizeBangladeshPhone(_phoneController.text)
            : null,

        // BASIC
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        'propertyType': _lookingFor,

        // LOCATION
        'location': _locationController.text.trim(),
        if (_preferredArea case final area?)
          'matchLocation': {
            'latE2': (area.latitude * 100).round(),
            'lngE2': (area.longitude * 100).round(),
          },

        // BUDGET
        'minBudget': minBudget,
        'maxBudget': maxBudget,

        // REQUIREMENTS
        'bedrooms': bedrooms?.toInt(),
        'furnishing': _furnishing,
        'preferredTenant': _preferredTenant,
        'moveIn': _moveIn,
        'features': _features.toList(),

        // CONTACT
        'contact': {
          'phone': _contactMethods.contains('Call')
              ? AuthService.normalizeBangladeshPhone(_phoneController.text)
              : '',
          'methods': _contactMethods.toList(),
        },

        // BACKWARD COMPATIBILITY
        'contactNumber': _contactMethods.contains('Call')
            ? AuthService.normalizeBangladeshPhone(_phoneController.text)
            : '',

        // ANALYTICS
        'views': 0,
        'saveCount': 0,
      };
      if (NativeSupabaseAuth.enabled) {
        await SupabaseRentalRequests.create(_draftId, data);
      } else {
        final postRef = FirebaseFirestore.instance
            .collection('looking_for_posts')
            .doc();
        await postRef.set({
          ...data,
          'postId': postRef.id,
          'postType': 'looking_for',
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;

      _message(
        context.tr(
          'Home request published.',
          'বাসা খোঁজার পোস্ট প্রকাশ হয়েছে।',
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      _message(
        context.tr(
          'Could not publish your request. Try again.',
          'পোস্ট প্রকাশ করা যায়নি। আবার চেষ্টা করুন।',
        ),
      );

      debugPrint('Looking For Publish Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: Text(
          context.tr('Looking for a home', 'বাসা খুঁজছি'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: _textDark,
        elevation: 0,
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: FilledButton(
          onPressed: _saving ? null : _publish,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            backgroundColor: _primary,
            disabledBackgroundColor: _primary.withValues(alpha: .55),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.3,
                    color: Colors.white,
                  ),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.publish_rounded, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Publish Request',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          child: Column(
            children: [
              _section(
                icon: Icons.search_rounded,
                title: 'What are you looking for?',
                child: Column(
                  children: [
                    _dropdown(
                      label: 'Property type',
                      value: _lookingFor,
                      items: _lookingTypes,
                      icon: Icons.apartment_outlined,
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _lookingFor = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    _field(
                      controller: _titleController,
                      label: 'Request title',
                      hint: 'e.g. Need 2 Bed Flat in Dhanmondi',
                      icon: Icons.title_rounded,
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.location_on_outlined,
                title: context.tr('Preferred location', 'পছন্দের এলাকা'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _field(
                      controller: _locationController,
                      label: context.tr('Area', 'এলাকা'),
                      hint: context.tr(
                        'e.g. Dhanmondi, Dhaka',
                        'যেমন ধানমন্ডি, ঢাকা',
                      ),
                      icon: Icons.place_outlined,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _pickPreferredArea,
                      icon: const Icon(Icons.map_outlined),
                      label: Text(
                        _preferredArea == null
                            ? context.tr(
                                'Choose an area on the map',
                                'ম্যাপে এলাকা বাছুন',
                              )
                            : context.tr(
                                'Change selected area',
                                'বাছা এলাকা বদলান',
                              ),
                      ),
                    ),
                    if (_preferredArea != null)
                      TextButton(
                        onPressed: () => setState(() => _preferredArea = null),
                        child: Text(
                          context.tr('Remove map area', 'ম্যাপের এলাকা মুছুন'),
                        ),
                      ),
                    Text(
                      context.tr(
                        'Optional. Helps match nearby rentals using an approximate area.',
                        'ঐচ্ছিক। আনুমানিক এলাকা ধরে আশপাশের বাসা মেলাতে সাহায্য করে।',
                      ),
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.payments_outlined,
                title: 'Budget',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _field(
                        controller: _minBudgetController,
                        label: 'Minimum',
                        hint: '15000',
                        icon: Icons.arrow_downward_rounded,
                        keyboard: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        controller: _maxBudgetController,
                        label: 'Maximum',
                        hint: '25000',
                        icon: Icons.arrow_upward_rounded,
                        keyboard: TextInputType.number,
                      ),
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.tune_rounded,
                title: 'Requirements',
                child: Column(
                  children: [
                    _field(
                      controller: _bedroomController,
                      label: 'Bedrooms',
                      hint: 'e.g. 2',
                      icon: Icons.bed_outlined,
                      keyboard: TextInputType.number,
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: 'Furnishing',
                      value: _furnishing,
                      icon: Icons.chair_outlined,
                      items: const [
                        'Any',
                        'Furnished',
                        'Semi-Furnished',
                        'Unfurnished',
                      ],
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _furnishing = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: 'Preferred tenant',
                      value: _preferredTenant,
                      icon: Icons.people_outline_rounded,
                      items: const [
                        'Any',
                        'Family',
                        'Bachelor',
                        'Students',
                        'Couple',
                      ],
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _preferredTenant = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: 'Move-in',
                      value: _moveIn,
                      icon: Icons.calendar_month_outlined,
                      items: const [
                        'Flexible',
                        'Immediately',
                        'Within 1 month',
                        'Within 2 months',
                        'Within 3 months',
                      ],
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _moveIn = value;
                        });
                      },
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.auto_awesome_outlined,
                title: 'Preferred features',
                child: Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: _featuresList.map((feature) {
                    final selected = _features.contains(feature);

                    return FilterChip(
                      label: Text(feature, overflow: TextOverflow.ellipsis),
                      selected: selected,
                      showCheckmark: false,
                      avatar: Icon(
                        _featureIcon(feature),
                        size: 15,
                        color: selected ? _primary : _textMuted,
                      ),
                      onSelected: (_) {
                        _toggleFeature(feature);
                      },
                      backgroundColor: Colors.white,
                      selectedColor: _primary.withValues(alpha: .10),
                      side: BorderSide(
                        color: selected
                            ? _primary.withValues(alpha: .35)
                            : _border,
                      ),
                    );
                  }).toList(),
                ),
              ),

              _section(
                icon: Icons.notes_rounded,
                title: 'Additional information',
                child: _field(
                  controller: _descriptionController,
                  label: 'Description',
                  hint: 'Tell owners exactly what you need...',
                  icon: Icons.description_outlined,
                  required: false,
                  maxLines: 5,
                  maxLength: 1000,
                ),
              ),

              _section(
                icon: Icons.contact_phone_outlined,
                title: 'Contact',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _contactCard(
                            icon: Icons.call_outlined,
                            title: 'Call',
                            selected: _contactMethods.contains('Call'),
                            onTap: () {
                              _toggleContact('Call');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _contactCard(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Griyo Chat',
                            selected: _contactMethods.contains('Griyo Chat'),
                            onTap: () {
                              _toggleContact('Griyo Chat');
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_contactMethods.contains('Call')) ...[
                      const SizedBox(height: 12),
                      _field(
                        controller: _phoneController,
                        label: 'Phone number',
                        hint: '01XXXXXXXXX',
                        icon: Icons.phone_android_outlined,
                        keyboard: TextInputType.phone,
                        customValidator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'মোবাইল নম্বর দিন';
                          }

                          if (!_isValidBangladeshiPhone(value)) {
                            return 'সঠিক বাংলাদেশি নম্বর দিন';
                          }

                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDEAF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: _primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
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

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboard,
    bool required = true,
    int maxLines = 1,
    int? maxLength,
    String? Function(String?)? customValidator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      maxLines: maxLines,
      maxLength: maxLength,
      validator:
          customValidator ??
          (value) {
            if (required && (value == null || value.trim().isEmpty)) {
              return 'Required';
            }

            return null;
          },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 19),
        filled: true,
        fillColor: const Color(0xFFFAF9FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 19),
        filled: true,
        fillColor: const Color(0xFFFAF9FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
      ),
      items: items.map((item) {
        return DropdownMenuItem<String>(
          value: item,
          child: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget _contactCard({
    required IconData icon,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected
          ? _primary.withValues(alpha: .08)
          : const Color(0xFFFAF9FC),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? _primary.withValues(alpha: .35) : _border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? _primary : _textMuted),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? _primary : _textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _featureIcon(String value) {
    switch (value) {
      case 'Attached Bath':
        return Icons.bathtub_outlined;
      case 'Balcony':
        return Icons.balcony_outlined;
      case 'Parking':
        return Icons.local_parking_outlined;
      case 'Lift':
        return Icons.elevator_outlined;
      case 'Gas':
        return Icons.local_fire_department_outlined;
      case 'Water':
        return Icons.water_drop_outlined;
      case 'Wi-Fi':
        return Icons.wifi_outlined;
      case 'Security':
        return Icons.security_outlined;
      case 'CCTV':
        return Icons.videocam_outlined;
      case 'Generator':
        return Icons.electric_bolt_outlined;
      case 'Furnished':
        return Icons.chair_outlined;
      case 'Pet Friendly':
        return Icons.pets_outlined;
      default:
        return Icons.check_circle_outline;
    }
  }
}

// ============================================================
// SERVICE POST SCREEN
// ============================================================

class ServicePostScreen extends StatefulWidget {
  const ServicePostScreen({super.key}) : postId = null, initial = null;

  const ServicePostScreen.edit({
    super.key,
    required String this.postId,
    required Map<String, dynamic> this.initial,
  });

  final String? postId;
  final Map<String, dynamic>? initial;

  @override
  State<ServicePostScreen> createState() => _ServicePostScreenState();
}

class _ServicePostScreenState extends State<ServicePostScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _areaController = TextEditingController();
  final _experienceController = TextEditingController();
  final _phoneController = TextEditingController();

  String _category = 'Electrician';
  String _availability = 'Anytime';

  bool _emergency = false;
  bool _saving = false;

  final Set<String> _contactMethods = {'Griyo Chat'};

  static const Color _primary = AppColors.primary;
  static const Color _background = AppColors.background;
  static const Color _textDark = AppColors.textDark;
  static const Color _textMuted = AppColors.textMuted;
  static const Color _border = AppColors.border;

  static const List<String> _categories = [
    'Electrician',
    'Plumber',
    'AC Service',
    'Cleaning',
    'Carpenter',
    'Painting',
    'Moving',
    'Appliance Repair',
    'Pest Control',
    'Internet & Networking',
    'Home Tutor',
    'Security',
    'Other',
  ];

  static const _times = [
    'Anytime',
    'Morning',
    'Afternoon',
    'Evening',
    'Weekends',
  ];

  @override
  void initState() {
    super.initState();
    final post = widget.initial;
    if (post == null) return;

    _titleController.text = post['title']?.toString() ?? '';
    _descriptionController.text = post['description']?.toString() ?? '';
    _areaController.text = post['serviceArea']?.toString() ?? '';
    _experienceController.text = post['experience']?.toString() ?? '';
    final category = post['category']?.toString();
    if (category != null && category.isNotEmpty) _category = category;
    final availability = post['availability'];
    if (availability is Map) {
      final time = availability['time']?.toString();
      if (_times.contains(time)) _availability = time!;
      _emergency = availability['emergencyService'] == true;
    }
    final contact = post['contact'];
    if (contact is Map) {
      final methods = contact['methods'];
      if (methods is Iterable) {
        final normalized = methods.map(
          (method) => method.toString().toLowerCase(),
        );
        _contactMethods.clear();
        if (normalized.contains('call')) _contactMethods.add('Call');
        if (normalized.contains('griyo chat') || _contactMethods.isEmpty) {
          _contactMethods.add('Griyo Chat');
        }
      }
      _phoneController.text = contact['phone']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _areaController.dispose();
    _experienceController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool _isValidBangladeshiPhone(String value) {
    try {
      AuthService.normalizeBangladeshPhone(value);
      return true;
    } on FormatException {
      return false;
    }
  }

  void _message(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
      );
  }

  void _toggleContact(String value) {
    setState(() {
      if (_contactMethods.contains(value)) {
        _contactMethods.remove(value);
      } else {
        _contactMethods.add(value);
      }
    });
  }

  Future<void> _publish() async {
    FocusScope.of(context).unfocus();

    if (_formKey.currentState?.validate() != true) {
      _message(
        context.tr(
          'Check the highlighted fields before publishing.',
          'পোস্ট করার আগে চিহ্নিত ঘরগুলো ঠিক করুন।',
        ),
      );
      return;
    }

    if (_contactMethods.isEmpty) {
      _message('কমপক্ষে একটি contact method নির্বাচন করুন।');
      return;
    }

    final user = AuthService.currentUser;

    if (user == null) {
      _message('Service publish করার আগে লগইন করুন।');
      return;
    }

    if (_saving) return;
    setState(() => _saving = true);

    try {
      final enabled = await ProviderAccountService.isProviderModeEnabled();
      if (!mounted) return;
      if (!enabled) {
        _message(
          context.tr(
            'Enable Provider Mode before publishing.',
            'সার্ভিস প্রকাশের আগে প্রোভাইডার মোড চালু করুন।',
          ),
        );
        return;
      }

      final postId = widget.postId;
      final postRef = FirebaseFirestore.instance
          .collection('service_posts')
          .doc(postId);
      final phone = _contactMethods.contains('Call')
          ? AuthService.normalizeBangladeshPhone(_phoneController.text)
          : '';
      final fields = <String, dynamic>{
        'providerName': AuthService.displayName,
        'providerEmail': null,
        'providerPhotoUrl': user.photoURL?.trim(),
        'providerPhone': phone.isEmpty ? null : phone,

        'category': _category,
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),

        'serviceArea': _areaController.text.trim(),

        'experience': _experienceController.text.trim(),

        'pricing': {'type': 'Free', 'price': null},

        'availability': {'time': _availability, 'emergencyService': _emergency},

        'contact': {'phone': phone, 'methods': _contactMethods.toList()},

        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (postId == null) {
        await postRef.set({
          ...fields,
          'postId': postRef.id,
          'postType': 'service',
          'status': 'active',
          'providerId': user.uid,
          'viewCount': 0,
          'saveCount': 0,
          'rating': 0,
          'reviewCount': 0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await postRef.update(fields);
      }

      if (!mounted) return;

      _message(
        postId == null
            ? context.tr('Service published.', 'সার্ভিস প্রকাশ হয়েছে।')
            : context.tr('Changes saved.', 'পরিবর্তন সেভ হয়েছে।'),
      );

      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Service Publish Error: $e');

      if (!mounted) return;

      _message('Service publish করা যায়নি। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: Text(
          widget.postId == null
              ? context.tr('Post a service', 'সার্ভিস পোস্ট করুন')
              : context.tr('Edit service', 'সার্ভিস সম্পাদনা'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: _textDark,
        elevation: 0,
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: FilledButton(
          onPressed: _saving ? null : _publish,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            backgroundColor: _primary,
            disabledBackgroundColor: _primary.withValues(alpha: .55),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.3,
                    color: Colors.white,
                  ),
                )
              : Text(
                  widget.postId == null
                      ? context.tr('Publish service', 'সার্ভিস প্রকাশ করুন')
                      : context.tr('Save changes', 'পরিবর্তন সেভ করুন'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          child: Column(
            children: [
              _section(
                icon: Icons.home_repair_service_outlined,
                title: 'Service information',
                child: Column(
                  children: [
                    _dropdown(
                      label: 'Service category',
                      value: _category,
                      items: [
                        ..._categories,
                        if (!_categories.contains(_category)) _category,
                      ],
                      icon: Icons.category_outlined,
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _category = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    _field(
                      controller: _titleController,
                      label: 'Service title',
                      hint: 'e.g. Professional AC Installation',
                      icon: Icons.title_rounded,
                    ),
                    const SizedBox(height: 12),
                    _field(
                      controller: _descriptionController,
                      label: 'Description',
                      hint: 'Describe your service...',
                      icon: Icons.description_outlined,
                      maxLines: 5,
                      maxLength: 1500,
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.location_on_outlined,
                title: 'Service area',
                child: _field(
                  controller: _areaController,
                  label: 'Area',
                  hint: 'e.g. Dhanmondi, Mohammadpur',
                  icon: Icons.map_outlined,
                ),
              ),

              _section(
                icon: Icons.workspace_premium_outlined,
                title: context.tr('Experience', 'অভিজ্ঞতা'),
                child: Column(
                  children: [
                    _field(
                      controller: _experienceController,
                      label: context.tr(
                        'Experience (optional)',
                        'অভিজ্ঞতা (ঐচ্ছিক)',
                      ),
                      hint: 'e.g. 5 years',
                      icon: Icons.work_outline_rounded,
                      required: false,
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.schedule_outlined,
                title: 'Availability',
                child: Column(
                  children: [
                    _dropdown(
                      label: 'Available time',
                      value: _availability,
                      icon: Icons.access_time_rounded,
                      items: _times,
                      onChanged: (value) {
                        if (value == null) return;

                        setState(() {
                          _availability = value;
                        });
                      },
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Emergency service',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Available for urgent service requests',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      value: _emergency,
                      activeThumbColor: _primary,
                      onChanged: (value) {
                        setState(() {
                          _emergency = value;
                        });
                      },
                    ),
                  ],
                ),
              ),

              _section(
                icon: Icons.contact_phone_outlined,
                title: 'Contact',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _contactCard(
                            icon: Icons.call_outlined,
                            title: 'Call',
                            selected: _contactMethods.contains('Call'),
                            onTap: () {
                              _toggleContact('Call');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _contactCard(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Griyo Chat',
                            selected: _contactMethods.contains('Griyo Chat'),
                            onTap: () {
                              _toggleContact('Griyo Chat');
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_contactMethods.contains('Call')) ...[
                      const SizedBox(height: 12),
                      _field(
                        controller: _phoneController,
                        label: 'Phone number',
                        hint: '01XXXXXXXXX',
                        icon: Icons.phone_android_outlined,
                        keyboard: TextInputType.phone,
                        customValidator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'মোবাইল নম্বর দিন';
                          }

                          if (!_isValidBangladeshiPhone(value)) {
                            return 'সঠিক বাংলাদেশি নম্বর দিন';
                          }

                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDEAF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: _primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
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

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboard,
    int maxLines = 1,
    int? maxLength,
    bool required = true,
    String? Function(String?)? customValidator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      maxLines: maxLines,
      maxLength: maxLength,
      validator:
          customValidator ??
          (value) {
            if (required && (value == null || value.trim().isEmpty)) {
              return context.tr('Required', 'এই ঘরটি পূরণ করুন');
            }

            return null;
          },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 19),
        filled: true,
        fillColor: const Color(0xFFFAF9FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 19),
        filled: true,
        fillColor: const Color(0xFFFAF9FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: _border),
        ),
      ),
      items: items.map((item) {
        return DropdownMenuItem<String>(
          value: item,
          child: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget _contactCard({
    required IconData icon,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected
          ? _primary.withValues(alpha: .08)
          : const Color(0xFFFAF9FC),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? _primary.withValues(alpha: .35) : _border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? _primary : _textMuted),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? _primary : _textDark,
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
