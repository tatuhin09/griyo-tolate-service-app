import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_colors.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../core/backend/native_supabase_auth.dart';
import '../core/localization/app_language.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/supabase_property_repository.dart';
import '../core/property/property_repository.dart';
import '../core/property/rental_search.dart';
import '../models/listing_cover_frame.dart';
import '../models/tolet_post.dart';
import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';
import '../services/listing_video_service.dart';
import '../widgets/listing_images.dart';
import 'details_screen.dart';
import 'listing_cover_editor.dart';
import 'listing_video_screen.dart';
import 'location_picker_screen.dart';

class AddPostScreen extends StatefulWidget {
  const AddPostScreen({super.key, this.existing});

  final PropertyRecord? existing;

  @override
  State<AddPostScreen> createState() => _AddPostScreenState();
}

class _AddPostScreenState extends State<AddPostScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  final _price = TextEditingController();
  final _phone = TextEditingController();
  final _area = TextEditingController();
  final _building = TextEditingController();
  final _road = TextEditingController();
  final _roadWidth = TextEditingController();
  final _house = TextEditingController();
  final _advance = TextEditingController();
  final _serviceCharge = TextEditingController();
  final _floor = TextEditingController();
  final _unit = TextEditingController();
  final _photosKey = GlobalKey();
  final _locationKey = GlobalKey();
  final _availabilityKey = GlobalKey();
  late final String _draftId = _makeDraftId();

  final ImagePicker _picker = ImagePicker();
  final List<String> _images = [];
  final Map<String, String> _uploadedImages = {};
  final Map<String, String> _uploadedVideos = {};
  ListingCoverFrame? _coverFrame;

  String? _video;
  double? _videoProgress;
  bool _workingWithVideo = false;
  bool _compressing = false;
  bool _cancelVideo = false;
  bool _previewing = false;
  String? _savingStep;
  LatLng? _pickedLatLng;

  bool _saving = false;
  bool _availableNow = true;

  String _propertyType = 'Apartment / Flat';
  String _listedBy = 'Owner';
  String _furnishing = 'Unfurnished';
  String _areaUnit = 'sq ft';
  String _rentPeriod = 'Monthly';
  String _preferredTenant = 'Family';
  String _negotiable = 'Not specified';
  String _availableFrom = '';

  int _bedrooms = 0;
  int _bathrooms = 0;
  int _balconies = 0;
  int _parkingSpaces = 0;

  final Set<String> _amenities = <String>{};
  final Set<String> _features = <String>{};
  final Set<String> _rules = <String>{};
  final Set<String> _contactMethods = <String>{'Call', 'Griyo Chat'};

  static const int _maxImages = 20;

  static const _primary = AppColors.primary;
  static const _bg = AppColors.background;
  static const _text = AppColors.textDark;
  static const _muted = AppColors.textMuted;
  static const _border = AppColors.border;

  static const List<String> _propertyTypes = [
    'Apartment / Flat',
    'House',
    'Villa',
    'Duplex',
    'Studio Apartment',
    'Room',
    'Sublet',
    'Hostel / Mess',
    'Shared Apartment',
    'Paying Guest',
    'Serviced Apartment',
    'Shop',
    'Office',
    'Showroom',
    'Warehouse',
    'Land',
    'Parking Space',
    'Other',
  ];

  static const List<String> _propertyFeatures = [
    'Newly Built',
    'Newly Renovated',
    'Natural Light',
    'Good Ventilation',
    'Balcony',
    'Large Windows',
    'Road View',
    'City View',
    'Lake View',
    'Corner Unit',
    'High Floor',
    'Quiet Area',
    'Ready to Move',
  ];

  static const List<String> _ruleOptions = [
    'Family Allowed',
    'Bachelor Allowed',
    'Students Allowed',
    'Couple Allowed',
    'Pets Allowed',
    'Smoking Allowed',
    'Subletting Allowed',
    'Commercial Use Allowed',
  ];

  static const Map<String, List<String>> _amenityGroups = {
    'Utilities': [
      'Electricity',
      'Gas',
      'Water Supply',
      'Internet / Wi-Fi',
      'Generator',
      'IPS',
      'Solar',
    ],
    'Building': [
      'Lift',
      'CCTV',
      'Security Guard',
      '24/7 Security',
      'Intercom',
      'Rooftop Access',
    ],
    'Parking & Accessibility': [
      'Car Parking',
      'Motorcycle Parking',
      'Visitor Parking',
      'Wheelchair Accessible',
      'Ramp',
    ],
    'Lifestyle': [
      'Swimming Pool',
      'Gym',
      'Community Hall',
      'Garden',
      "Children's Play Area",
      'Prayer Room',
    ],
    'Appliances': [
      'AC',
      'Refrigerator',
      'Washing Machine',
      'Microwave',
      'TV',
      'Geyser / Water Heater',
      'Stove',
    ],
  };

  bool get _isLand => _propertyType == 'Land';

  bool get _isCommercial =>
      {'Shop', 'Office', 'Showroom', 'Warehouse'}.contains(_propertyType);

  bool get _isResidential =>
      !_isLand && !_isCommercial && _propertyType != 'Parking Space';

  bool get _isEditing => widget.existing != null;
  bool get _formBusy => _saving || _workingWithVideo || _previewing;

  Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};

  @override
  void initState() {
    super.initState();
    final record = widget.existing;
    if (record == null) return;

    final post = record.toPost();
    final data = record.data;
    final location = _map(data['location']);
    final details = _map(data['propertyDetails']);
    _title.text = post.title;
    _description.text = post.description ?? '';
    _location.text = post.location;
    _price.text = rentalAmount(post.price) == null ? '' : post.price;
    _phone.text = post.contactNumber ?? '';
    _area.text = post.areaSqft == null ? '' : _number(post.areaSqft!);
    _building.text = post.buildingName ?? '';
    _road.text = location['road']?.toString() ?? '';
    _roadWidth.text = location['roadWidth']?.toString() ?? '';
    _house.text = location['house']?.toString() ?? '';
    _advance.text = post.advance == null ? '' : _number(post.advance!);
    _serviceCharge.text = post.serviceCharge == null
        ? ''
        : _number(post.serviceCharge!);
    _floor.text = post.floorNumber ?? '';
    _unit.text = post.unitNumber ?? '';
    _propertyType = post.category;
    _rentPeriod = post.rentPeriod;
    _listedBy = _map(data['contact'])['listedBy']?.toString() ?? _listedBy;
    _furnishing = post.furnishing ?? _furnishing;
    _areaUnit = post.areaUnit ?? _areaUnit;
    _preferredTenant = post.audience ?? _preferredTenant;
    _negotiable = data['negotiable']?.toString() ?? _negotiable;
    _availableFrom = post.availableFrom ?? '';
    _availableNow = post.availableNow ?? _availableFrom.isEmpty;
    _images.addAll(post.imageUrls.where(isRemoteListingMedia));
    _coverFrame = _images.firstOrNull == post.imageUrls.firstOrNull
        ? post.coverFrame
        : null;
    final video = post.videoUrl;
    if (video != null && isRemoteListingMedia(video)) _video = video;
    _bedrooms = post.bedrooms ?? 0;
    _bathrooms = post.bathrooms ?? 0;
    _balconies = post.balconies ?? 0;
    _parkingSpaces = post.parkingSpaces ?? 0;
    _amenities.addAll(post.amenities);
    _features.addAll(post.features);
    _rules.addAll(post.propertyRules);
    _contactMethods
      ..clear()
      ..addAll([
        if (post.acceptsCalls) 'Call',
        if (post.acceptsChat) 'Griyo Chat',
      ]);
    if (post.hasLocation) {
      _pickedLatLng = LatLng(post.latitude!, post.longitude!);
    }
    if (_isLand && details['roadWidth'] != null && _roadWidth.text.isEmpty) {
      _roadWidth.text = details['roadWidth'].toString();
    }
  }

  String _makeDraftId() {
    if (PropertyRepositories.usesSupabase) {
      return SupabasePropertyRepository.draftId();
    }
    final random = Random.secure();
    return List.generate(
      20,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  String _number(num value) => value == value.truncateToDouble()
      ? value.toInt().toString()
      : value.toString();

  @override
  void dispose() {
    for (final controller in [
      _title,
      _description,
      _location,
      _price,
      _phone,
      _area,
      _building,
      _road,
      _roadWidth,
      _house,
      _advance,
      _serviceCharge,
      _floor,
      _unit,
    ]) {
      controller.dispose();
    }
    final video = _video;
    if (video != null && !isRemoteListingMedia(video)) {
      unawaited(ListingVideoService.removeTemporary(File(video)));
    }
    super.dispose();
  }

  Future<void> _pickImages() async {
    final remaining = _maxImages - _images.length;
    if (remaining <= 0) {
      _message('সর্বোচ্চ $_maxImages টি ছবি যোগ করা যাবে।');
      return;
    }

    try {
      final files = await _picker.pickMultiImage(
        imageQuality: 88,
        maxWidth: 2560,
        maxHeight: 2560,
        limit: remaining,
      );
      if (!mounted || files.isEmpty) return;

      setState(() {
        _images.addAll(files.take(remaining).map((file) => file.path));
      });
    } catch (_) {
      _message('ছবি নির্বাচন করা যায়নি।');
    }
  }

  Future<void> _pickVideo() async {
    if (_formBusy || !ListingVideoService.isSupported) return;
    setState(() => _workingWithVideo = true);
    _cancelVideo = false;
    try {
      final source = await _picker.pickVideo(source: ImageSource.gallery);
      if (!mounted || source == null) return;
      final file = File(source.path);
      final duration = await ListingVideoService.readDuration(file);
      if (!mounted) return;

      var start = 0;
      if (duration > const Duration(seconds: ListingVideoService.clipSeconds)) {
        final selection = await Navigator.push<int>(
          context,
          MaterialPageRoute(
            builder: (_) => ListingVideoScreen(
              source: source.path,
              trimDuration: duration,
              allowLocal: true,
            ),
          ),
        );
        if (!mounted || selection == null) return;
        start = selection;
      }

      setState(() {
        _compressing = true;
        _videoProgress = 0;
      });
      final prepared = await ListingVideoService.prepare(
        source: file,
        sourceDuration: duration,
        startSeconds: start,
        isCancelled: () => _cancelVideo || !mounted,
        onProgress: (value) {
          if (mounted && !_cancelVideo && _videoProgress != value) {
            setState(() => _videoProgress = value);
          }
        },
      );
      if (!mounted || _cancelVideo) {
        await ListingVideoService.removeTemporary(prepared);
        return;
      }
      final old = _video;
      setState(() => _video = prepared.path);
      if (old != prepared.path) _discardPreparedVideo(old);
    } on ListingVideoTooLong {
      if (mounted) {
        _message(
          context.tr(
            'Choose a video up to 30 minutes long, then select the part you want to publish.',
            '৩০ মিনিট পর্যন্ত ভিডিও বাছুন, তারপর প্রকাশ করার অংশটি নির্বাচন করুন।',
          ),
        );
      }
    } catch (_) {
      if (mounted && !_cancelVideo) {
        _message(
          context.tr(
            'Could not prepare the video. Try a different clip.',
            'ভিডিও প্রস্তুত করা যায়নি। অন্য একটি অংশ চেষ্টা করুন।',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _workingWithVideo = false;
          _compressing = false;
          _videoProgress = null;
        });
      }
    }
  }

  void _cancelCompression() {
    _cancelVideo = true;
    unawaited(ListingVideoService.cancel());
  }

  void _discardPreparedVideo(String? source) {
    if (source == null || isRemoteListingMedia(source)) return;
    _uploadedVideos.remove(source);
    unawaited(ListingVideoService.removeTemporary(File(source)));
  }

  void _removeVideo() {
    final video = _video;
    setState(() => _video = null);
    _discardPreparedVideo(video);
  }

  void _removeImage(int index) {
    setState(() {
      _images.removeAt(index);
      if (index == 0) _coverFrame = null;
    });
  }

  void _openPhotos(int index) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ListingPhotoGallery(
          images: List.of(_images),
          initialIndex: index,
          allowLocal: true,
        ),
      ),
    );
  }

  Future<void> _frameCover(int index) async {
    final source = _images[index];
    final crop = await Navigator.push<ListingCoverFrame>(
      context,
      MaterialPageRoute(
        builder: (_) => ListingCoverEditor(
          source: source,
          initialFrame: index == 0 ? _coverFrame : null,
        ),
      ),
    );
    if (!mounted || crop == null) return;
    setState(() {
      _images.removeAt(index);
      _images.insert(0, source);
      _coverFrame = crop;
    });
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.push<LocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _pickedLatLng,
          initialAddress: _location.text.trim(),
        ),
      ),
    );

    if (!mounted || result == null) return;

    setState(() {
      final changed = _pickedLatLng != result.latLng;
      _pickedLatLng = result.latLng;
      if (result.address != null) {
        _location.text = result.address!;
      } else if (changed) {
        _location.clear();
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();

    final existing = DateFormat('dd/MM/yyyy').tryParseStrict(_availableFrom);
    final futureLimit = DateTime(now.year + 3);
    final selected = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: futureLimit,
      initialDate:
          existing != null &&
              !existing.isBefore(DateUtils.dateOnly(now)) &&
              !existing.isAfter(futureLimit)
          ? existing
          : now,
    );

    if (!mounted || selected == null) return;

    setState(() {
      _availableNow = false;
      _availableFrom =
          '${selected.day.toString().padLeft(2, '0')}/'
          '${selected.month.toString().padLeft(2, '0')}/'
          '${selected.year}';
    });
  }

  bool _isValidBangladeshiPhone(String value) {
    final number = value.replaceAll(RegExp(r'\D'), '');

    return RegExp(r'^01[3-9]\d{8}$').hasMatch(number) ||
        RegExp(r'^8801[3-9]\d{8}$').hasMatch(number);
  }

  Future<void> _preview() async {
    if (_formBusy) return;
    FocusScope.of(context).unfocus();

    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      unawaited(
        Scrollable.ensureVisible(
          invalidFields.first.context,
          duration: const Duration(milliseconds: 220),
          alignment: .18,
        ),
      );
      _message(
        context.tr(
          'Complete the highlighted fields.',
          'চিহ্নিত ঘরগুলো ঠিক করুন।',
        ),
      );
      return;
    }
    if (_images.isEmpty) {
      _missing(
        _photosKey,
        'Add at least one photo.',
        'কমপক্ষে একটি ছবি যোগ করুন।',
      );
      return;
    }
    if (_pickedLatLng == null) {
      _missing(
        _locationKey,
        'Choose the property pin.',
        'ম্যাপে বাসার পিন বসান।',
      );
      return;
    }
    if (!_availableNow && _availableFrom.trim().isEmpty) {
      _missing(
        _availabilityKey,
        'Choose when renters can move in.',
        'কবে থেকে বাসা খালি হবে, তারিখ দিন।',
      );
      return;
    }
    if (_contactMethods.isEmpty) {
      _message(
        context.tr(
          'Select at least one contact method.',
          'কমপক্ষে একটি যোগাযোগ পদ্ধতি বেছে নিন।',
        ),
      );
      return;
    }
    final uid = AuthService.uid;
    if (uid == null) {
      _message(context.tr('Sign in first.', 'আগে লগইন করুন।'));
      return;
    }

    final data = _buildPost(
      ownerId: uid,
      ownerName: AuthService.displayName,
      ownerEmail: AuthService.email,
      ownerPhotoUrl: AuthService.photoUrl,
      imageUrls: List.of(_images),
      videoUrl: _video,
    );
    setState(() => _previewing = true);
    final bool? confirmed;
    try {
      confirmed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => DetailsScreen(
            post: ToLetPost.fromMap(widget.existing?.id ?? _draftId, data),
            isPreview: true,
            editingPreview: _isEditing,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
    if (mounted && confirmed == true) await _save(uid, data);
  }

  void _missing(GlobalKey key, String en, String bn) {
    final target = key.currentContext;
    if (target != null) {
      unawaited(
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 220),
          alignment: .06,
        ),
      );
    }
    _message(context.tr(en, bn));
  }

  Map<String, dynamic> _buildPost({
    required String ownerId,
    required String ownerName,
    required String? ownerEmail,
    required String? ownerPhotoUrl,
    required List<String> imageUrls,
    required String? videoUrl,
  }) {
    final saved = widget.existing?.data ?? const <String, dynamic>{};
    final originalLocation = widget.existing?.toPost();
    final position = _pickedLatLng!;
    final oldLocation = _map(saved['location']);
    if (originalLocation != null &&
        (position.latitude != originalLocation.latitude ||
            position.longitude != originalLocation.longitude ||
            _location.text.trim() != originalLocation.location)) {
      for (final stale in ['area', 'district', 'address', 'geoPoint']) {
        oldLocation.remove(stale);
      }
    }

    return {
      'status': saved['status'] ?? 'active',
      'title': _title.text.trim(),
      'description': _optional(_description),
      'rent': rentalAmount(_price.text),
      'rentPeriod': _rentPeriod,
      'advance': rentalAmount(_advance.text),
      'serviceCharge': rentalAmount(_serviceCharge.text),
      'negotiable': _negotiable,
      'availability': {
        ..._map(saved['availability']),
        'availableNow': _availableNow,
        'availableFrom': _availableNow ? null : _availableFrom,
      },
      'propertyDetails': {
        ..._map(saved['propertyDetails']),
        'propertyType': _propertyType,
        'size': rentalAmount(_area.text),
        'sizeUnit': _areaUnit,
        'bedrooms': _isResidential ? _bedrooms : null,
        'bathrooms': _isResidential ? _bathrooms : null,
        'balconies': _isResidential ? _balconies : null,
        'parkingSpaces': _parkingSpaces == 0 ? null : _parkingSpaces,
        'buildingName': _optional(_building),
        'floorNumber': _isLand ? null : _optional(_floor),
        'unitNumber': _isLand ? null : _optional(_unit),
        'furnishing': _isResidential ? _furnishing : null,
        'amenities': _amenities.toList(),
        'features': _features.toList(),
        'rules': _rules.toList(),
        'preferredTenant': _isResidential ? _preferredTenant : null,
      },
      'location': {
        ...oldLocation,
        'displayAddress': _location.text.trim(),
        'road': _optional(_road),
        'roadWidth': _optional(_roadWidth),
        'house': _optional(_house),
        'latitude': position.latitude,
        'longitude': position.longitude,
      },
      'media': {
        ..._map(saved['media']),
        'coverImageUrl': imageUrls.first,
        'imageUrls': imageUrls,
        'coverFrame': _coverFrame?.toMap(),
        'videoUrl': videoUrl,
      },
      'contact': {
        'listedBy': _listedBy,
        if (_contactMethods.contains('Call')) 'phone': _phone.text.trim(),
        'methods': _contactMethods.toList(),
      },
      'ownerId': ownerId,
      'ownerName': ownerName,
      'ownerEmail': ownerEmail?.trim(),
      'ownerPhotoUrl': ownerPhotoUrl,
    };
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<String> _uploadPhoto(String source) async {
    if (isRemoteListingMedia(source)) return source;
    final cached = _uploadedImages[source];
    if (cached != null) return cached;
    final url = await CloudinaryService.uploadImage(source);
    if (url == null) throw StateError('Photo upload failed');
    _uploadedImages[source] = url;
    return url;
  }

  Future<void> _save(String ownerId, Map<String, dynamic> draft) async {
    if (_formBusy) return;
    if (AuthService.uid != ownerId) {
      _message(
        context.tr(
          'Sign in again before saving.',
          'সেভ করার আগে আবার লগইন করুন।',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _savingStep = context.tr('Uploading photos…', 'ছবি আপলোড হচ্ছে…');
    });

    try {
      final oldMedia = _map(draft['media']);
      final sources = (oldMedia['imageUrls'] as List).cast<String>();
      final imageUrls = <String>[];
      for (var index = 0; index < sources.length; index += 3) {
        imageUrls.addAll(
          await Future.wait(sources.skip(index).take(3).map(_uploadPhoto)),
        );
      }
      if (!mounted) return;
      final sourceVideo = oldMedia['videoUrl'] as String?;
      var videoUrl = sourceVideo;
      if (sourceVideo != null && !isRemoteListingMedia(sourceVideo)) {
        setState(
          () => _savingStep = context.tr(
            'Uploading video…',
            'ভিডিও আপলোড হচ্ছে…',
          ),
        );
        videoUrl = _uploadedVideos[sourceVideo];
        if (videoUrl == null) {
          videoUrl = await CloudinaryService.uploadListingVideo(sourceVideo);
          if (videoUrl == null) throw const _VideoUploadFailed();
          _uploadedVideos[sourceVideo] = videoUrl;
        }
      }
      if (!mounted) return;
      if (AuthService.uid != ownerId) throw StateError('Account changed');
      setState(
        () => _savingStep = context.tr('Saving post…', 'পোস্ট সেভ হচ্ছে…'),
      );
      final data = {
        ...draft,
        'media': {
          ...oldMedia,
          'coverImageUrl': imageUrls.first,
          'imageUrls': imageUrls,
          'videoUrl': videoUrl,
        },
      };
      final repository = PropertyRepositories.current;
      final existing = widget.existing;
      if (existing == null) {
        await repository.create(data, draftId: _draftId);
      } else {
        await repository.updateListing(existing, data);
      }

      if (!mounted) return;
      _message(
        existing == null
            ? context.tr('Post published.', 'পোস্ট প্রকাশ হয়েছে।')
            : context.tr('Changes saved.', 'পরিবর্তন সেভ হয়েছে।'),
      );
      Navigator.pop(context, true);
    } on ListingEditConflict {
      if (mounted) {
        _message(
          context.tr(
            'This post changed while you were editing. Reopen it from your profile.',
            'সম্পাদনার সময় পোস্টটি বদলেছে। প্রোফাইল থেকে আবার খুলুন।',
          ),
        );
      }
    } on _VideoUploadFailed {
      if (mounted) {
        _message(
          context.tr(
            'Video upload failed. Retry or remove the video before publishing.',
            'ভিডিও আপলোড হয়নি। আবার চেষ্টা করুন অথবা ভিডিওটি সরিয়ে পোস্ট দিন।',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        _message(
          context.tr(
            'Could not save right now. Your draft is still here.',
            'এখন সেভ করা যায়নি। আপনার লেখা ও মিডিয়া ফর্মে আছে।',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _savingStep = null;
        });
      }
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

  void _toggle(Set<String> target, String value) {
    setState(() {
      if (target.contains(value)) {
        target.remove(value);
      } else {
        target.add(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_formBusy,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          title: Text(
            _isEditing
                ? context.tr('Edit post', 'পোস্ট সম্পাদনা')
                : context.tr('New rental post', 'নতুন ভাড়ার পোস্ট'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: _text,
          elevation: 0,
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: FilledButton(
            onPressed: _formBusy ? null : _preview,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: _primary,
              disabledBackgroundColor: _primary.withValues(alpha: .55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: _saving
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _savingStep ?? context.tr('Saving…', 'সেভ হচ্ছে…'),
                        ),
                      ),
                    ],
                  )
                : Text(context.tr('Preview post', 'পোস্ট প্রিভিউ দেখুন')),
          ),
        ),
        body: AbsorbPointer(
          absorbing: _saving || _previewing,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KeyedSubtree(
                    key: _photosKey,
                    child: _section(
                      Icons.photo_library_outlined,
                      context.tr('Photos and video', 'ছবি ও ভিডিও'),
                      context.tr(
                        'Choose the cover and add a video tour if you have one.',
                        'কভার বাছুন। চাইলে বাসার ভিডিও যোগ করুন।',
                      ),
                      _mediaSection(),
                    ),
                  ),
                  _section(
                    Icons.home_work_outlined,
                    context.tr('Property', 'সম্পত্তি'),
                    context.tr(
                      'Choose the property type and listing source.',
                      'সম্পত্তির ধরন ও পোস্টদাতা বেছে নিন।',
                    ),
                    Column(
                      children: [
                        _dropdown(
                          label: 'Property type',
                          icon: Icons.apartment_outlined,
                          value: _propertyType,
                          items: _propertyTypes,
                          onChanged: (value) =>
                              setState(() => _propertyType = value!),
                        ),
                        const SizedBox(height: 12),
                        _dropdown(
                          label: 'Listed by',
                          icon: Icons.person_outline_rounded,
                          value: _listedBy,
                          items: const [
                            'Owner',
                            'Agent',
                            'Property Manager',
                            'Developer',
                            'Company',
                          ],
                          onChanged: (value) =>
                              setState(() => _listedBy = value!),
                        ),
                      ],
                    ),
                  ),
                  _section(
                    Icons.edit_note_rounded,
                    context.tr('Basic information', 'মূল তথ্য'),
                    context.tr(
                      'Keep the first information clear and useful.',
                      'পোস্টের শিরোনাম ও বিস্তারিত লিখুন।',
                    ),
                    Column(
                      children: [
                        _field(
                          controller: _title,
                          label: 'Post title',
                          hint:
                              'e.g. Spacious 3 Bedroom Apartment in Dhanmondi',
                          icon: Icons.title_rounded,
                          maxLength: 80,
                          required: true,
                        ),
                        const SizedBox(height: 12),
                        _field(
                          controller: _description,
                          label: 'Description',
                          hint: 'Property সম্পর্কে গুরুত্বপূর্ণ তথ্য লিখুন...',
                          icon: Icons.notes_rounded,
                          maxLines: 5,
                          maxLength: 2000,
                        ),
                      ],
                    ),
                  ),
                  _section(
                    Icons.tune_rounded,
                    context.tr('Property details', 'সম্পত্তির বিস্তারিত'),
                    context.tr(
                      'Only relevant fields are shown for the selected type.',
                      'সম্পত্তির ধরন অনুযায়ী তথ্য দিন।',
                    ),
                    _propertyDetails(),
                  ),
                  if (!_isLand)
                    _section(
                      Icons.star_border_rounded,
                      context.tr('Features & amenities', 'বৈশিষ্ট্য ও সুবিধা'),
                      context.tr(
                        'Add useful features so renters can decide faster.',
                        'কী কী সুবিধা আছে তা বেছে নিন।',
                      ),
                      _amenitiesSection(),
                    ),
                  _section(
                    Icons.payments_outlined,
                    context.tr('Rent & availability', 'ভাড়া ও খালি হওয়ার সময়'),
                    context.tr(
                      'Make the total cost and move-in timing clear.',
                      'খরচ এবং কবে থেকে খালি হবে তা লিখুন।',
                    ),
                    KeyedSubtree(key: _availabilityKey, child: _rentSection()),
                  ),
                  _section(
                    Icons.location_on_outlined,
                    context.tr('Location', 'অবস্থান'),
                    context.tr(
                      'Choose the area and pin it on the map.',
                      'ঠিকানা লিখুন এবং ম্যাপে পিন বসান।',
                    ),
                    KeyedSubtree(key: _locationKey, child: _locationSection()),
                  ),
                  _section(
                    Icons.people_outline_rounded,
                    context.tr(
                      'Tenant preferences & rules',
                      'ভাড়াটিয়ার ধরন ও নিয়ম',
                    ),
                    context.tr(
                      'Let people know what is allowed.',
                      'কার জন্য এবং কী কী নিয়ম আছে জানান।',
                    ),
                    _rulesSection(),
                  ),
                  _section(
                    Icons.contact_phone_outlined,
                    context.tr('Contact preferences', 'যোগাযোগের পদ্ধতি'),
                    context.tr(
                      NativeSupabaseAuth.enabled
                          ? 'Add a number for calls.'
                          : 'Choose Call and/or Griyo Chat.',
                      NativeSupabaseAuth.enabled
                          ? 'কলের জন্য ফোন নম্বর দিন।'
                          : 'কল, Griyo Chat বা দুটোই বেছে নিন।',
                    ),
                    _contactSection(),
                  ),
                  _safetyCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mediaSection() {
    final video = _video;
    final progress = _videoProgress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_images.isNotEmpty) ...[
          Semantics(
            button: true,
            label: context.tr('Open full cover photo', 'পুরো কভার ছবি দেখুন'),
            child: GestureDetector(
              onTap: () => _openPhotos(0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: ListingCoverFrame.aspectRatio,
                  child: ListingImage(
                    source: _images.first,
                    frame: _coverFrame,
                    allowLocal: true,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _frameCover(0),
              icon: const Icon(Icons.crop_16_9),
              label: Text(
                context.tr('Adjust cover framing', 'কভারের অংশ বদলান'),
              ),
            ),
          ),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) => SizedBox.square(
                dimension: 82,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Tooltip(
                      message: context.tr(
                        'Select and frame as cover',
                        'কভার হিসেবে বাছুন',
                      ),
                      child: GestureDetector(
                        onTap: () => _frameCover(index),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ListingImage(
                            source: _images[index],
                            cacheWidth: 250,
                            allowLocal: true,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: IconButton.filled(
                        visualDensity: VisualDensity.compact,
                        iconSize: 15,
                        tooltip: context.tr('Remove photo', 'ছবি সরান'),
                        onPressed: () => _removeImage(index),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    if (index == 0)
                      const Positioned(
                        bottom: 5,
                        left: 5,
                        child: Icon(
                          Icons.star_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Tap a thumbnail to choose a cover.',
              'কভার বাছতে ছোট ছবিতে ট্যাপ করুন।',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          onPressed: _workingWithVideo || _images.length >= _maxImages
              ? null
              : _pickImages,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(
            context.tr(
              'Add photos (${_images.length}/$_maxImages)',
              'ছবি যোগ করুন (${_images.length}/$_maxImages)',
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_workingWithVideo)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  'Preparing video on your phone…',
                  'ফোনে ভিডিও প্রস্তুত হচ্ছে…',
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress),
              if (_compressing)
                TextButton(
                  onPressed: _cancelCompression,
                  child: Text(
                    context.tr(
                      'Cancel video preparation',
                      'ভিডিও প্রস্তুত করা বাতিল করুন',
                    ),
                  ),
                ),
            ],
          )
        else if (video != null)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.play_circle_outline),
                  label: Text(context.tr('Preview video', 'ভিডিও দেখুন')),
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ListingVideoScreen(source: video, allowLocal: true),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('Remove video', 'ভিডিও সরান'),
                icon: const Icon(Icons.delete_outline),
                onPressed: _removeVideo,
              ),
            ],
          )
        else if (ListingVideoService.isSupported)
          OutlinedButton.icon(
            onPressed: _pickVideo,
            icon: const Icon(Icons.videocam_outlined),
            label: Text(context.tr('Add video', 'ভিডিও যোগ করুন')),
          ),
        if (!_workingWithVideo && ListingVideoService.isSupported) ...[
          if (video != null)
            TextButton(
              onPressed: _pickVideo,
              child: Text(context.tr('Replace video', 'ভিডিও বদলান')),
            ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Up to 90 seconds. The upload is compressed to 40 MB or less.',
              '৯০ সেকেন্ড পর্যন্ত। আপলোডের জন্য ভিডিও ৪০ MB বা তার কম করা হয়।',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _propertyDetails() {
    if (_isLand) {
      return Column(
        children: [
          _numberField(
            controller: _area,
            label: 'Land area',
            suffix: _areaUnit,
            required: true,
          ),
          const SizedBox(height: 12),
          _dropdown(
            label: context.tr('Area unit', 'জমির একক'),
            icon: Icons.straighten_outlined,
            value: _areaUnit,
            items: const ['sq ft', 'sq m', 'katha', 'shotok', 'bigha'],
            onChanged: (value) => setState(() => _areaUnit = value!),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _field(
                  controller: _road,
                  label: 'Road width',
                  hint: 'e.g. 20 ft',
                  icon: Icons.add_road_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _field(
                  controller: _building,
                  label: 'Project / landmark',
                  hint: 'Optional',
                  icon: Icons.landscape_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _chips(
            label: 'Land highlights',
            options: const [
              'Residential',
              'Commercial',
              'Corner Plot',
              'Boundary Wall',
              'Electricity',
              'Water',
            ],
            selected: _features,
          ),
        ],
      );
    }

    return Column(
      children: [
        _numberField(
          controller: _area,
          label: 'Property size',
          suffix: _areaUnit,
          required: true,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth - 10) / 2;

            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (_isResidential)
                  SizedBox(
                    width: itemWidth,
                    child: _counter(
                      'Bedrooms',
                      _bedrooms,
                      Icons.bed_outlined,
                      (value) => setState(() => _bedrooms = value),
                    ),
                  ),
                if (_isResidential)
                  SizedBox(
                    width: itemWidth,
                    child: _counter(
                      'Bathrooms',
                      _bathrooms,
                      Icons.bathtub_outlined,
                      (value) => setState(() => _bathrooms = value),
                    ),
                  ),
                if (_isResidential)
                  SizedBox(
                    width: itemWidth,
                    child: _counter(
                      'Balconies',
                      _balconies,
                      Icons.balcony_outlined,
                      (value) => setState(() => _balconies = value),
                    ),
                  ),
                SizedBox(
                  width: itemWidth,
                  child: _counter(
                    'Parking spaces',
                    _parkingSpaces,
                    Icons.local_parking_outlined,
                    (value) => setState(() => _parkingSpaces = value),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _dropdown(
          label: 'Area unit',
          icon: Icons.straighten_outlined,
          value: _areaUnit,
          items: const ['sq ft', 'sq m', 'katha', 'shotok', 'bigha'],
          onChanged: (value) => setState(() => _areaUnit = value!),
        ),
        const SizedBox(height: 12),
        _field(
          controller: _building,
          label: 'Building / project name',
          hint: 'Optional',
          icon: Icons.apartment_outlined,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _field(
                controller: _floor,
                label: context.tr('Floor', 'তলা'),
                hint: context.tr('Optional', 'ঐচ্ছিক'),
                icon: Icons.stairs_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _field(
                controller: _unit,
                label: context.tr('Unit / flat', 'ইউনিট / ফ্ল্যাট'),
                hint: context.tr('Optional', 'ঐচ্ছিক'),
                icon: Icons.door_front_door_outlined,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _amenitiesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isResidential) ...[
          _dropdown(
            label: 'Furnishing',
            icon: Icons.chair_outlined,
            value: _furnishing,
            items: const ['Unfurnished', 'Semi-Furnished', 'Fully Furnished'],
            onChanged: (value) => setState(() => _furnishing = value!),
          ),
          const SizedBox(height: 16),
        ],
        _chips(
          label: 'Property features',
          options: _propertyFeatures,
          selected: _features,
        ),
        const SizedBox(height: 16),
        ..._amenityGroups.entries.map(
          (group) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _chips(
              label: group.key,
              options: group.value,
              selected: _amenities,
            ),
          ),
        ),
      ],
    );
  }

  Widget _rentSection() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _numberField(
                controller: _price,
                label: 'Rent',
                prefix: '৳',
                required: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _dropdown(
                label: 'Period',
                icon: Icons.schedule_outlined,
                value: _rentPeriod,
                items: const ['Monthly', 'Weekly', 'Daily'],
                onChanged: (value) => setState(() => _rentPeriod = value!),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _numberField(
                controller: _advance,
                label: 'Advance / deposit',
                prefix: '৳',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _numberField(
                controller: _serviceCharge,
                label: 'Service charge',
                prefix: '৳',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _dropdown(
          label: 'Rent negotiation',
          icon: Icons.handshake_outlined,
          value: _negotiable,
          items: const ['Not specified', 'Negotiable', 'Fixed'],
          onChanged: (value) => setState(() => _negotiable = value!),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _box(),
          child: Row(
            children: [
              const Icon(Icons.event_available_outlined, color: _primary),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Available now',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'People can move in immediately.',
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _availableNow,
                onChanged: (value) => setState(() => _availableNow = value),
              ),
            ],
          ),
        ),
        if (!_availableNow) ...[
          const SizedBox(height: 10),
          _tapField(
            icon: Icons.calendar_month_outlined,
            title: 'Available from',
            value: _availableFrom.isEmpty ? 'Select a date' : _availableFrom,
            onTap: _pickDate,
          ),
        ],
      ],
    );
  }

  Widget _locationSection() {
    return Column(
      children: [
        _field(
          controller: _location,
          label: 'Area / address',
          hint: 'e.g. Dhanmondi, Dhaka',
          icon: Icons.location_on_outlined,
          required: true,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _field(
                controller: _road,
                label: 'Road',
                hint: 'Optional',
                icon: Icons.add_road_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _field(
                controller: _house,
                label: 'House / unit',
                hint: 'Optional',
                icon: Icons.home_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _tapField(
          icon: Icons.map_outlined,
          title: _pickedLatLng == null ? 'Select on map' : 'Location selected',
          value: _pickedLatLng == null
              ? 'Choose the property area from the map.'
              : 'Tap to change the property location.',
          onTap: _pickLocation,
        ),
      ],
    );
  }

  Widget _rulesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isResidential) ...[
          _dropdown(
            label: 'Preferred tenant',
            icon: Icons.people_outline_rounded,
            value: _preferredTenant,
            items: const ['Family', 'Bachelor', 'Students', 'Couple', 'Any'],
            onChanged: (value) => setState(() => _preferredTenant = value!),
          ),
          const SizedBox(height: 14),
        ],
        _chips(
          label: 'Allowed / property rules',
          options: _ruleOptions,
          selected: _rules,
        ),
      ],
    );
  }

  Widget _contactSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Contact methods',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: _text,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _contactCard(
                icon: Icons.call_outlined,
                title: 'Call',
                selected: _contactMethods.contains('Call'),
                onTap: () => _toggle(_contactMethods, 'Call'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _contactCard(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Griyo Chat',
                selected: _contactMethods.contains('Griyo Chat'),
                onTap: () => _toggle(_contactMethods, 'Griyo Chat'),
              ),
            ),
          ],
        ),
        if (_contactMethods.contains('Call')) ...[
          const SizedBox(height: 12),
          _field(
            controller: _phone,
            label: 'Contact number',
            hint: '01XXXXXXXXX',
            icon: Icons.phone_android_outlined,
            keyboardType: TextInputType.phone,
            required: true,
            customValidator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'মোবাইল নম্বর দিন';
              }
              if (!_isValidBangladeshiPhone(value)) {
                return 'সঠিক বাংলাদেশি মোবাইল নম্বর দিন';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'Call চাপলে এই নম্বরটি phone-এর native dialer-এ যাবে। OTP verification এখন প্রয়োজন নেই।',
            style: TextStyle(fontSize: 12, height: 1.4, color: _muted),
          ),
        ],
      ],
    );
  }

  Widget _safetyCard() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7C968)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: Color(0xFF8A6900)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Public listing-এ প্রয়োজনের চেয়ে বেশি ব্যক্তিগত তথ্য দেবেন না। Property ও contact information প্রকাশের আগে যাচাই করে নিন।',
              style: TextStyle(fontSize: 12, height: 1.4, color: _muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(IconData icon, String title, String subtitle, Widget child) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1B1630),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: _primary, size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    IconData? icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    int? maxLength,
    bool required = false,
    String? Function(String?)? customValidator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      validator:
          customValidator ??
          (required
              ? (value) =>
                    value == null || value.trim().isEmpty ? '$label দিন' : null
              : null),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon, size: 20),
        filled: true,
        fillColor: const Color(0xFFFBFAFD),
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFD84A5A)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFD84A5A), width: 1.4),
        ),
      ),
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    String? prefix,
    String? suffix,
    bool required = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return required ? '$label দিন' : null;
        return rentalAmount(text) != null
            ? null
            : context.tr('Enter a valid amount.', 'সঠিক অঙ্ক লিখুন।');
      },
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefix == null ? null : '$prefix ',
        suffixText: suffix,
        filled: true,
        fillColor: const Color(0xFFFBFAFD),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _primary, width: 1.4),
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
      items: {...items, value}
          .map(
            (item) => DropdownMenuItem(
              value: item,
              child: Text(item, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: onChanged,
      borderRadius: BorderRadius.circular(16),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        filled: true,
        fillColor: const Color(0xFFFBFAFD),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _border),
        ),
      ),
    );
  }

  Widget _chips({
    required String label,
    required List<String> options,
    required Set<String> selected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: _text,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: options.map((option) {
            final isSelected = selected.contains(option);

            return FilterChip(
              label: Text(option),
              selected: isSelected,
              showCheckmark: false,
              avatar: Icon(
                _chipIcon(option),
                size: 14,
                color: isSelected ? _primary : const Color(0xFF777184),
              ),
              onSelected: (_) => _toggle(selected, option),
              backgroundColor: const Color(0xFFFCFBFE),
              selectedColor: _primary.withValues(alpha: .09),
              side: BorderSide(
                color: isSelected ? _primary.withValues(alpha: .30) : _border,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              labelStyle: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isSelected ? _primary : _muted,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  IconData _chipIcon(String value) {
    switch (value) {
      case 'Newly Built':
        return Icons.new_releases_outlined;
      case 'Newly Renovated':
        return Icons.auto_awesome_outlined;
      case 'Natural Light':
        return Icons.wb_sunny_outlined;
      case 'Good Ventilation':
        return Icons.air_outlined;
      case 'Balcony':
        return Icons.balcony_outlined;
      case 'Large Windows':
        return Icons.window_outlined;
      case 'Road View':
        return Icons.add_road_outlined;
      case 'City View':
        return Icons.location_city_outlined;
      case 'Lake View':
        return Icons.water_outlined;
      case 'Corner Unit':
      case 'Corner Plot':
        return Icons.crop_square_outlined;
      case 'High Floor':
        return Icons.arrow_upward_rounded;
      case 'Quiet Area':
        return Icons.volume_off_outlined;
      case 'Ready to Move':
        return Icons.key_outlined;

      case 'Electricity':
        return Icons.bolt_outlined;
      case 'Gas':
        return Icons.local_fire_department_outlined;
      case 'Water Supply':
        return Icons.water_drop_outlined;
      case 'Internet / Wi-Fi':
        return Icons.wifi_outlined;
      case 'Generator':
        return Icons.power_outlined;
      case 'IPS':
        return Icons.battery_charging_full_outlined;
      case 'Solar':
        return Icons.wb_sunny_outlined;

      case 'Lift':
        return Icons.elevator_outlined;
      case 'CCTV':
        return Icons.videocam_outlined;
      case 'Security Guard':
        return Icons.security_outlined;
      case '24/7 Security':
        return Icons.shield_outlined;
      case 'Intercom':
        return Icons.dialpad_outlined;
      case 'Rooftop Access':
        return Icons.roofing_outlined;

      case 'Car Parking':
      case 'Visitor Parking':
        return Icons.local_parking_outlined;
      case 'Motorcycle Parking':
        return Icons.two_wheeler_outlined;
      case 'Wheelchair Accessible':
        return Icons.accessible_outlined;
      case 'Ramp':
        return Icons.stairs_outlined;

      case 'Swimming Pool':
        return Icons.pool_outlined;
      case 'Gym':
        return Icons.fitness_center_outlined;
      case 'Community Hall':
        return Icons.groups_outlined;
      case 'Garden':
        return Icons.local_florist_outlined;
      case "Children's Play Area":
        return Icons.child_friendly_outlined;
      case 'Prayer Room':
        return Icons.mosque_outlined;

      case 'AC':
        return Icons.ac_unit_outlined;
      case 'Refrigerator':
        return Icons.kitchen_outlined;
      case 'Washing Machine':
        return Icons.local_laundry_service_outlined;
      case 'Microwave':
        return Icons.microwave_outlined;
      case 'TV':
        return Icons.tv_outlined;
      case 'Geyser / Water Heater':
        return Icons.hot_tub_outlined;
      case 'Stove':
        return Icons.dining_outlined;

      case 'Family Allowed':
        return Icons.family_restroom_outlined;
      case 'Bachelor Allowed':
        return Icons.person_outline_rounded;
      case 'Students Allowed':
        return Icons.school_outlined;
      case 'Couple Allowed':
        return Icons.favorite_border_rounded;
      case 'Pets Allowed':
        return Icons.pets_outlined;
      case 'Smoking Allowed':
        return Icons.smoking_rooms_outlined;
      case 'Subletting Allowed':
        return Icons.swap_horiz_rounded;
      case 'Commercial Use Allowed':
        return Icons.business_center_outlined;

      case 'Residential':
        return Icons.home_work_outlined;
      case 'Commercial':
        return Icons.business_outlined;
      case 'Boundary Wall':
        return Icons.fence_outlined;

      default:
        return Icons.check_circle_outline_rounded;
    }
  }

  Widget _counter(
    String label,
    int value,
    IconData icon,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: _box(),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: _primary, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
          ),
          const SizedBox(width: 5),
          _miniButton(
            Icons.remove_rounded,
            value > 0 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 22,
            child: Center(
              child: Text(
                '$value',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: _text,
                ),
              ),
            ),
          ),
          _miniButton(Icons.add_rounded, () => onChanged(value + 1)),
        ],
      ),
    );
  }

  Widget _miniButton(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 25,
        height: 25,
        decoration: BoxDecoration(
          color: onTap == null ? const Color(0xFFF0EEF5) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Icon(
          icon,
          size: 16,
          color: onTap == null ? _muted.withValues(alpha: .4) : _text,
        ),
      ),
    );
  }

  Widget _tapField({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _box(),
        child: Row(
          children: [
            Icon(icon, size: 20, color: _primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _text,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _muted),
          ],
        ),
      ),
    );
  }

  Widget _contactCard({
    required IconData icon,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? _primary.withValues(alpha: .08)
              : const Color(0xFFFBFAFD),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? _primary.withValues(alpha: .35) : _border,
            width: selected ? 1.3 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? _primary : Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.white : _primary,
                size: 19,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: _text,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? _primary : _muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _box() {
    return BoxDecoration(
      color: const Color(0xFFFBFAFD),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    );
  }
}

class _VideoUploadFailed implements Exception {
  const _VideoUploadFailed();
}
