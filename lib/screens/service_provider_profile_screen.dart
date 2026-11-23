import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/localization/app_language.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../widgets/content_report.dart';
import '../services/message_service.dart';
import '../services/service_request_service.dart';
import '../theme/app_colors.dart';
import 'message_screen.dart';
import 'provider_profile_edit_screen.dart';
import 'service_details_screen.dart';

class ServiceProviderProfileScreen extends StatefulWidget {
  final String providerId;
  final Map<String, dynamic>? seedData;
  final bool openRequestOnStart;
  final String? initialServiceId;

  const ServiceProviderProfileScreen({
    super.key,
    required this.providerId,
    this.seedData,
    this.openRequestOnStart = false,
    this.initialServiceId,
  });

  @override
  State<ServiceProviderProfileScreen> createState() =>
      _ServiceProviderProfileScreenState();
}

class _ServiceProviderProfileScreenState
    extends State<ServiceProviderProfileScreen> {
  bool _startingChat = false;
  bool _submittingRequest = false;
  bool _autoRequestOpened = false;

  String get _providerId => widget.providerId.trim();

  Stream<DocumentSnapshot<Map<String, dynamic>>> get _profileStream =>
      FirebaseFirestore.instance
          .collection('provider_profiles')
          .doc(_providerId)
          .snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> get _servicesStream =>
      FirebaseFirestore.instance
          .collection('service_posts')
          .where('providerId', isEqualTo: _providerId)
          .snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> get _reviewsStream =>
      FirebaseFirestore.instance
          .collection('reviews')
          .where('providerId', isEqualTo: _providerId)
          .snapshots();

  Map<String, dynamic> _mergeProfile(Map<String, dynamic>? live) {
    final merged = <String, dynamic>{...?widget.seedData};

    // Listing authors cannot grant themselves Griyo verification. Only trust
    // flags from the protected public profile document are rendered.
    for (final key in [
      'verified',
      'identityVerified',
      'providerVerified',
      'phoneVerified',
      'backgroundChecked',
      'businessVerified',
      'licensed',
      'licenseNumber',
    ]) {
      merged.remove(key);
    }

    if (live != null) {
      merged.addAll(live);
    }

    return merged;
  }

  Map<String, dynamic> _providerMeta(Map<String, dynamic> profile) {
    final value = profile['serviceProvider'];

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return const <String, dynamic>{};
  }

  dynamic _firstValue(Map<String, dynamic> profile, List<String> keys) {
    final meta = _providerMeta(profile);

    for (final key in keys) {
      final direct = profile[key];
      if (direct != null && direct.toString().trim().isNotEmpty) {
        return direct;
      }

      final nested = meta[key];
      if (nested != null && nested.toString().trim().isNotEmpty) {
        return nested;
      }
    }

    return null;
  }

  String _profileText(
    Map<String, dynamic> profile,
    List<String> keys, {
    String fallback = '',
  }) {
    final value = _firstValue(profile, keys);

    if (value == null) return fallback;

    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  bool _profileBool(Map<String, dynamic> profile, List<String> keys) {
    final meta = _providerMeta(profile);

    for (final key in keys) {
      final direct = profile[key];
      if (direct is bool) return direct;

      final nested = meta[key];
      if (nested is bool) return nested;
    }

    return false;
  }

  num? _profileNumber(Map<String, dynamic> profile, List<String> keys) {
    final value = _firstValue(profile, keys);

    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }

  List<String> _profileList(Map<String, dynamic> profile, List<String> keys) {
    final meta = _providerMeta(profile);

    for (final key in keys) {
      final direct = profile[key];

      if (direct is Iterable) {
        return direct
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }

      final nested = meta[key];

      if (nested is Iterable) {
        return nested
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }
    }

    return const [];
  }

  Map<String, dynamic> _profileMap(
    Map<String, dynamic> profile,
    List<String> keys,
  ) {
    final meta = _providerMeta(profile);

    for (final key in keys) {
      final direct = profile[key];

      if (direct is Map) {
        return Map<String, dynamic>.from(direct);
      }

      final nested = meta[key];

      if (nested is Map) {
        return Map<String, dynamic>.from(nested);
      }
    }

    return const <String, dynamic>{};
  }

  bool get _isOwnProfile {
    final uid = AuthService.uid;

    return uid != null &&
        uid.isNotEmpty &&
        _providerId.isNotEmpty &&
        uid == _providerId;
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _activeServices(
    QuerySnapshot<Map<String, dynamic>>? snapshot,
  ) {
    final docs = snapshot?.docs.toList() ?? [];

    final active = docs.where((doc) {
      final status = (doc.data()['status'] ?? 'active')
          .toString()
          .toLowerCase();

      return status == 'active' ||
          status == 'published' ||
          status == 'available';
    }).toList();

    active.sort(
      (a, b) => _dateFrom(
        b.data()['createdAt'],
      ).compareTo(_dateFrom(a.data()['createdAt'])),
    );

    return active;
  }

  Map<String, dynamic> _withServiceFallbacks(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    if (services.isEmpty) return profile;

    final result = Map<String, dynamic>.from(profile);
    final meta = Map<String, dynamic>.from(_providerMeta(profile));

    bool isBlank(dynamic value) =>
        value == null || value.toString().trim().isEmpty;

    void putText(String key, dynamic value) {
      if (!isBlank(result[key]) || !isBlank(meta[key]) || isBlank(value)) {
        return;
      }

      meta[key] = value.toString().trim();
    }

    final first = services.first.data();
    final availability = first['availability'] is Map
        ? Map<String, dynamic>.from(first['availability'] as Map)
        : const <String, dynamic>{};

    putText(
      'providerName',
      first['providerName'] ?? first['displayName'] ?? first['userName'],
    );
    putText(
      'providerPhotoUrl',
      first['providerPhotoUrl'] ?? first['photoUrl'] ?? first['userPhotoUrl'],
    );
    putText(
      'professionalTitle',
      first['title'] ?? first['category'] ?? first['serviceTitle'],
    );
    putText('bio', first['description']);
    putText(
      'serviceArea',
      first['serviceArea'] ?? first['location'] ?? first['area'],
    );
    putText('experience', first['experience']);
    putText(
      'availabilityStatus',
      availability['time'] ?? first['availabilityText'],
    );

    final areas = <String>[];
    var emergency = meta['emergencyService'] == true;
    var availableNow = meta['availableNow'] == true;

    for (final service in services) {
      final data = service.data();
      final area = (data['serviceArea'] ?? data['location'] ?? data['area'])
          ?.toString()
          .trim();

      if (area?.isNotEmpty == true && !areas.contains(area)) {
        areas.add(area!);
      }

      final serviceAvailability = data['availability'] is Map
          ? Map<String, dynamic>.from(data['availability'] as Map)
          : const <String, dynamic>{};

      emergency =
          emergency ||
          data['emergencyService'] == true ||
          serviceAvailability['emergencyService'] == true;

      final label = (serviceAvailability['time'] ?? '')
          .toString()
          .toLowerCase();
      availableNow =
          availableNow ||
          data['availableNow'] == true ||
          data['isAvailable'] == true ||
          label == 'now' ||
          label.contains('available now');
    }

    if ((meta['serviceAreas'] is! Iterable ||
            (meta['serviceAreas'] as Iterable).isEmpty) &&
        areas.isNotEmpty) {
      meta['serviceAreas'] = areas;
    }

    meta.putIfAbsent('emergencyService', () => emergency);
    meta.putIfAbsent('availableNow', () => availableNow);
    result['serviceProvider'] = meta;

    return result;
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _sortedReviews(
    QuerySnapshot<Map<String, dynamic>>? snapshot,
  ) {
    final docs = snapshot?.docs.toList() ?? [];

    docs.sort(
      (a, b) => _dateFrom(
        b.data()['createdAt'],
      ).compareTo(_dateFrom(a.data()['createdAt'])),
    );

    return docs;
  }

  DateTime _dateFrom(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;

    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _memberSince(Map<String, dynamic> profile) {
    final value = profile['createdAt'] ?? profile['memberSince'];

    final date = _dateFrom(value);

    if (date.millisecondsSinceEpoch == 0) {
      return 'Not specified';
    }

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${months[date.month - 1]} ${date.year}';
  }

  String _providerName(Map<String, dynamic> profile) {
    return _profileText(profile, [
      'businessName',
      'providerName',
      'displayName',
      'name',
    ], fallback: 'Griyo Service Provider');
  }

  String _professionalTitle(Map<String, dynamic> profile) {
    return _profileText(profile, [
      'professionalTitle',
      'serviceTitle',
      'profession',
      'primaryCategory',
      'category',
    ], fallback: 'Home Service Professional');
  }

  String _location(Map<String, dynamic> profile) {
    return _profileText(profile, [
      'serviceArea',
      'location',
      'area',
    ], fallback: 'Service area not specified');
  }

  String _publicPhone(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    for (final service in services) {
      final number = _phoneForService(service.data());
      if (number.isNotEmpty) return number;
    }

    return '';
  }

  String _phoneForService(Map<String, dynamic>? service) {
    final contact = service?['contact'];
    if (contact is! Map) return '';

    final methods = contact['methods'];
    final callEnabled =
        methods is Iterable &&
        methods.any(
          (method) => method.toString().trim().toLowerCase() == 'call',
        );

    if (!callEnabled) return '';
    return contact['phone']?.toString().trim() ?? '';
  }

  String? _photo(Map<String, dynamic> profile) {
    final value = _profileText(profile, [
      'providerPhotoUrl',
      'photoUrl',
      'userPhotoUrl',
    ]);

    return value.isEmpty ? null : value;
  }

  String? _cover(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    final direct = _profileText(profile, [
      'coverPhotoUrl',
      'coverImageUrl',
      'bannerUrl',
    ]);

    if (direct.isNotEmpty) {
      return direct;
    }

    final portfolio = _profileList(profile, [
      'portfolioUrls',
      'portfolioImages',
    ]);

    if (portfolio.isNotEmpty) {
      return portfolio.first;
    }

    for (final service in services) {
      final image = _firstServiceImage(service.data());

      if (image != null) return image;
    }

    return null;
  }

  String? _firstServiceImage(Map<String, dynamic> data) {
    for (final key in ['imageUrls', 'images', 'photos']) {
      final value = data[key];

      if (value is Iterable) {
        for (final item in value) {
          final text = item.toString().trim();

          if (text.isNotEmpty) {
            return text;
          }
        }
      }
    }

    final single = (data['imageUrl'] ?? data['photoUrl'] ?? '')
        .toString()
        .trim();

    return single.isEmpty ? null : single;
  }

  List<String> _portfolioImages(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    final result = <String>[];

    void add(String? value) {
      final item = value?.trim() ?? '';

      if (item.isNotEmpty && !result.contains(item)) {
        result.add(item);
      }
    }

    for (final item in _profileList(profile, [
      'portfolioUrls',
      'portfolioImages',
    ])) {
      add(item);
    }

    for (final service in services) {
      final data = service.data();

      for (final key in ['imageUrls', 'images', 'photos']) {
        final value = data[key];

        if (value is Iterable) {
          for (final item in value) {
            add(item.toString());
          }
        }
      }

      add(data['imageUrl']?.toString());
    }

    return result.take(12).toList();
  }

  double _averageRating(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> reviews,
  ) {
    if (reviews.isNotEmpty) {
      double total = 0;
      int count = 0;

      for (final doc in reviews) {
        final value = doc.data()['rating'];

        final rating = value is num
            ? value.toDouble()
            : double.tryParse(value?.toString() ?? '');

        if (rating != null && rating > 0) {
          total += rating;
          count++;
        }
      }

      if (count > 0) {
        return total / count;
      }
    }

    return _profileNumber(profile, ['rating', 'averageRating'])?.toDouble() ??
        0;
  }

  int _reviewCount(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> reviews,
  ) {
    if (reviews.isNotEmpty) {
      return reviews.length;
    }

    return _profileNumber(profile, ['reviewCount', 'reviewsCount'])?.toInt() ??
        0;
  }

  int _completedJobs(Map<String, dynamic> profile) {
    return _profileNumber(profile, [
          'completedJobs',
          'jobsCompleted',
          'completedServices',
        ])?.toInt() ??
        0;
  }

  String _experience(Map<String, dynamic> profile) {
    final years = _profileNumber(profile, [
      'experienceYears',
      'yearsExperience',
    ]);

    if (years != null && years > 0) {
      final value = years.toInt();
      return '$value ${value == 1 ? 'Year' : 'Years'}';
    }

    final text = _profileText(profile, ['experience', 'experienceText']);

    if (text.isNotEmpty) return text;

    return 'Not specified';
  }

  String _availabilityText(Map<String, dynamic> profile) {
    final availableNow = _profileBool(profile, ['availableNow', 'isAvailable']);

    if (availableNow) {
      return 'Available Now';
    }

    final direct = _profileText(profile, [
      'availabilityStatus',
      'availabilityText',
    ]);

    if (direct.isNotEmpty) return direct;

    final availability = _profileMap(profile, ['availability']);

    final nested = (availability['time'] ?? availability['status'])
        ?.toString()
        .trim();

    return nested?.isNotEmpty == true ? nested! : 'Availability varies';
  }

  bool _emergencyAvailable(Map<String, dynamic> profile) {
    if (_profileBool(profile, ['emergencyService', 'emergencyAvailable'])) {
      return true;
    }

    final availability = _profileMap(profile, ['availability']);

    return availability['emergencyService'] == true;
  }

  String _serviceRadius(Map<String, dynamic> profile) {
    final radius = _profileNumber(profile, [
      'serviceRadiusKm',
      'radiusKm',
      'serviceRadius',
    ]);

    if (radius == null) {
      return '';
    }

    final value = radius.toDouble();
    if (value <= 0) return '';

    if (value == value.roundToDouble()) {
      return '${value.toInt()} km';
    }

    return '${value.toStringAsFixed(1)} km';
  }

  Future<void> _call(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) async {
    final number = _publicPhone(services);

    if (_isOwnProfile || number.isEmpty) return;

    final uri = Uri(scheme: 'tel', path: number);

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

  Future<void> _chat(Map<String, dynamic> profile) async {
    if (_isOwnProfile || _providerId.isEmpty || _startingChat) {
      return;
    }

    setState(() {
      _startingChat = true;
    });

    try {
      final conversationId = await MessageService.createConversation(
        otherUserId: _providerId,
        postTitle: _providerName(profile),
        postLocation: _location(profile),
        type: 'service_provider',
      );

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: _providerName(profile),
            otherUserId: _providerId,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Griyo Chat শুরু করা যায়নি।')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _startingChat = false;
        });
      }
    }
  }

  Future<void> _copyProfileId() async {
    await Clipboard.setData(ClipboardData(text: _providerId));

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Provider ID copied.')));
  }

  Future<void> _reportProvider() => showContentReport(
    context,
    target: ReportTarget.provider,
    targetId: _providerId,
  );

  Future<void> _requestService(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) async {
    if (_isOwnProfile || _providerId.isEmpty || _submittingRequest) {
      return;
    }

    String? selectedServiceId =
        services.any((service) => service.id == widget.initialServiceId)
        ? widget.initialServiceId
        : (services.isEmpty ? null : services.first.id);

    final locationController = TextEditingController();
    final detailsController = TextEditingController();

    DateTime? preferredDate;

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SafeArea(
                top: false,
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .88,
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0xFFD9DDE5),
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Request ${_providerName(profile)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Booking is free. Tell the provider what you need and continue in Griyo Chat.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: AppColors.textMuted,
                          ),
                        ),
                        if (services.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: selectedServiceId,
                            isExpanded: true,
                            decoration: _requestInput(
                              label: 'Choose service',
                              icon: Icons.home_repair_service_outlined,
                            ),
                            items: services
                                .map(
                                  (doc) => DropdownMenuItem(
                                    value: doc.id,
                                    child: Text(
                                      (doc.data()['title'] ??
                                              doc.data()['category'] ??
                                              'Service')
                                          .toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              setSheetState(() {
                                selectedServiceId = value;
                              });
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          controller: locationController,
                          textInputAction: TextInputAction.next,
                          decoration: _requestInput(
                            label: 'Service location',
                            icon: Icons.location_on_outlined,
                          ),
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(
                                const Duration(days: 180),
                              ),
                            );

                            if (picked == null) {
                              return;
                            }

                            setSheetState(() {
                              preferredDate = picked;
                            });
                          },
                          child: InputDecorator(
                            decoration: _requestInput(
                              label: 'Preferred date',
                              icon: Icons.event_available_outlined,
                            ),
                            child: Text(
                              preferredDate == null
                                  ? 'Flexible'
                                  : '${preferredDate!.day}/${preferredDate!.month}/${preferredDate!.year}',
                              style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: detailsController,
                          minLines: 3,
                          maxLines: 6,
                          decoration: _requestInput(
                            label: 'What do you need?',
                            icon: Icons.notes_rounded,
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton.icon(
                            onPressed: () {
                              final location = locationController.text.trim();

                              final details = detailsController.text.trim();

                              if (location.isEmpty || details.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Location এবং request details দিন।',
                                    ),
                                  ),
                                );
                                return;
                              }

                              Navigator.pop(sheetContext, {
                                'servicePostId': selectedServiceId,
                                'location': location,
                                'details': details,
                                'preferredDate': preferredDate,
                              });
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            icon: const Icon(Icons.send_rounded),
                            label: const Text(
                              'Send Request',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    locationController.dispose();
    detailsController.dispose();

    if (result == null) return;

    setState(() {
      _submittingRequest = true;
    });

    try {
      final selectedId = result['servicePostId']?.toString();

      QueryDocumentSnapshot<Map<String, dynamic>>? selectedService;

      if (selectedId != null) {
        for (final doc in services) {
          if (doc.id == selectedId) {
            selectedService = doc;
            break;
          }
        }
      }

      final selectedData = selectedService?.data();

      final serviceTitle =
          (selectedData?['title'] ??
                  selectedData?['category'] ??
                  'Service Request')
              .toString();

      final creation = await ServiceRequestService.createRequest(
        providerId: _providerId,
        providerName: _providerName(profile),
        providerPhotoUrl: _photo(profile),
        providerPhone: _phoneForService(selectedData),
        servicePostId: selectedId,
        serviceTitle: serviceTitle,
        serviceCategory: (selectedData?['category'] ?? '').toString(),
        serviceImage: selectedData == null
            ? null
            : _firstServiceImage(selectedData),
        location: result['location']?.toString() ?? '',
        details: result['details']?.toString() ?? '',
        preferredDate: result['preferredDate'] is DateTime
            ? result['preferredDate'] as DateTime
            : null,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Service request sent.')));

      final conversationId = creation.conversationId;

      if (conversationId != null && conversationId.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              conversationId: conversationId,
              title: _providerName(profile),
              otherUserId: _providerId,
              otherUserName: _providerName(profile),
              serviceRequestId: creation.requestId,
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Service request পাঠানো যায়নি।')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _submittingRequest = false;
        });
      }
    }
  }

  InputDecoration _requestInput({
    required String label,
    required IconData icon,
    String? prefixText,
    bool alignLabelWithHint = false,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      prefixText: prefixText,
      alignLabelWithHint: alignLabelWithHint,
      filled: true,
      fillColor: AppColors.background,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_providerId.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textDark,
          title: const Text('Provider Profile'),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(30),
            child: Text(
              'Provider information is unavailable for this service.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, profileSnapshot) {
        // Do not reconstruct a paused/unavailable profile from an old listing
        // seed when the live profile read is denied.
        if (profileSnapshot.hasError ||
            (!_isOwnProfile &&
                profileSnapshot.hasData &&
                profileSnapshot.data?.data()?['enabled'] != true)) {
          return Scaffold(
            appBar: AppBar(title: const Text('Service Provider')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'This provider profile is currently unavailable. Please go back and choose another provider.',
                ),
              ),
            ),
          );
        }
        if (!profileSnapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Service Provider')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final live = profileSnapshot.data?.data();

        final profile = _mergeProfile(live);

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _servicesStream,
          builder: (context, serviceSnapshot) {
            final services = _activeServices(serviceSnapshot.data);

            final displayProfile = _withServiceFallbacks(profile, services);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _reviewsStream,
              builder: (context, reviewSnapshot) {
                final reviews = _sortedReviews(reviewSnapshot.data);

                return _buildPage(
                  profile: displayProfile,
                  services: services,
                  reviews: reviews,
                  loadingProfile:
                      profileSnapshot.connectionState ==
                          ConnectionState.waiting &&
                      live == null &&
                      widget.seedData == null,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildPage({
    required Map<String, dynamic> profile,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> reviews,
    required bool loadingProfile,
  }) {
    if (!loadingProfile &&
        services.isNotEmpty &&
        widget.openRequestOnStart &&
        !_autoRequestOpened &&
        !_isOwnProfile) {
      _autoRequestOpened = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        if (widget.initialServiceId != null &&
            services.every(
              (service) => service.id != widget.initialServiceId,
            )) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This service is no longer available for booking.'),
            ),
          );
          return;
        }
        _requestService(profile, services);
      });
    }

    if (loadingProfile) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    final name = _providerName(profile);

    final rating = _averageRating(profile, reviews);

    final reviewCount = _reviewCount(profile, reviews);

    final portfolio = _portfolioImages(profile, services);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildCoverAppBar(
            profile: profile,
            services: services,
            providerName: name,
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
              child: Column(
                children: [
                  _buildIdentityCard(
                    profile: profile,
                    rating: rating,
                    reviewCount: reviewCount,
                  ),
                  const SizedBox(height: 12),
                  if (_hasTrustSignals(profile)) _buildTrustStrip(profile),
                  if (_hasTrustSignals(profile)) const SizedBox(height: 12),
                  _buildAboutCard(profile),
                  const SizedBox(height: 12),
                  _buildServicesCard(services),
                  if (portfolio.isNotEmpty) const SizedBox(height: 12),
                  if (portfolio.isNotEmpty) _buildPortfolioCard(portfolio),
                  const SizedBox(height: 12),
                  _buildReviewsCard(
                    profile: profile,
                    rating: rating,
                    reviews: reviews,
                  ),
                  const SizedBox(height: 12),
                  _buildServiceAreaCard(profile),
                  const SizedBox(height: 12),
                  _buildAvailabilityCard(profile),
                  if (_hasBusinessInfo(profile)) const SizedBox(height: 12),
                  if (_hasBusinessInfo(profile)) _buildBusinessCard(profile),
                  if (_hasPolicies(profile)) const SizedBox(height: 12),
                  if (_hasPolicies(profile)) _buildPoliciesCard(profile),
                  const SizedBox(height: 12),
                  _buildSafetyNote(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomActions(profile, services),
    );
  }

  SliverAppBar _buildCoverAppBar({
    required Map<String, dynamic> profile,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
    required String providerName,
  }) {
    final cover = _cover(profile, services);

    return SliverAppBar(
      expandedHeight: 225,
      pinned: true,
      stretch: true,
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      actions: [
        PopupMenuButton<String>(
          icon: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .92),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.more_horiz_rounded,
              color: AppColors.textDark,
            ),
          ),
          onSelected: (value) {
            if (value == 'copy') {
              _copyProfileId();
            }

            if (value == 'report') {
              _reportProvider();
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'copy',
              child: Row(
                children: [
                  Icon(Icons.content_copy_rounded, size: 19),
                  SizedBox(width: 10),
                  Text('Copy Provider ID'),
                ],
              ),
            ),
            if (!_isOwnProfile)
              PopupMenuItem(
                value: 'report',
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined, size: 19),
                    const SizedBox(width: 10),
                    Text(
                      context.tr('Report provider', 'প্রোভাইডার রিপোর্ট করুন'),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (cover != null)
              Image.network(
                cover,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _coverFallback();
                },
              )
            else
              _coverFallback(),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: .18),
                    Colors.black.withValues(alpha: .08),
                    Colors.black.withValues(alpha: .42),
                  ],
                ),
              ),
            ),
            if (_profileBool(profile, ['topRated']))
              Positioned(
                right: 16,
                bottom: 22,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .94),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 17,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Top Rated Provider',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _coverFallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4535C9), Color(0xFF6A5CFF), Color(0xFF8B7BFF)],
        ),
      ),
      child: const Center(
        child: Icon(
          Icons.home_repair_service_rounded,
          color: Colors.white54,
          size: 88,
        ),
      ),
    );
  }

  Widget _buildIdentityCard({
    required Map<String, dynamic> profile,
    required double rating,
    required int reviewCount,
  }) {
    final name = _providerName(profile);
    final photo = _photo(profile);

    final available = _availabilityText(profile);

    final verified = _profileBool(profile, [
      'verified',
      'providerVerified',
      'identityVerified',
    ]);

    final radius = _serviceRadius(profile);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .055),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 92,
                height: 92,
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: photo == null
                      ? const Icon(
                          Icons.person_rounded,
                          size: 47,
                          color: AppColors.primary,
                        )
                      : Image.network(
                          photo,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.person_rounded,
                                size: 47,
                                color: AppColors.primary,
                              ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textDark,
                                letterSpacing: -.35,
                              ),
                            ),
                          ),
                          if (verified) ...[
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.verified_rounded,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _professionalTitle(profile),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (rating > 0) ...[
                    const Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      rating.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textDark,
                      ),
                    ),
                    if (reviewCount > 0)
                      Text(
                        ' ($reviewCount)',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    const SizedBox(width: 10),
                    const Text(
                      '•',
                      style: TextStyle(color: AppColors.textLight),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: available.toLowerCase().contains('available now')
                          ? AppColors.success
                          : AppColors.textLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      available,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: available.toLowerCase().contains('available now')
                            ? AppColors.success
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 17,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _location(profile),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (radius.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      'Within $radius',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _identityChip(
                    icon: Icons.workspace_premium_outlined,
                    text: _experience(profile),
                  ),
                  if (_emergencyAvailable(profile))
                    _identityChip(
                      icon: Icons.bolt_rounded,
                      text: 'Emergency Service',
                      accent: const Color(0xFFF97316),
                      background: const Color(0xFFFFF7ED),
                    ),
                  if (_completedJobs(profile) > 0)
                    _identityChip(
                      icon: Icons.task_alt_rounded,
                      text: '${_completedJobs(profile)} Jobs',
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _identityChip({
    required IconData icon,
    required String text,
    Color accent = AppColors.primary,
    Color background = AppColors.primaryLight,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: accent),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 10,
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  bool _hasTrustSignals(Map<String, dynamic> profile) {
    return _profileBool(profile, [
          'identityVerified',
          'verified',
          'providerVerified',
        ]) ||
        _profileBool(profile, ['backgroundChecked']) ||
        _profileBool(profile, ['businessVerified']) ||
        _profileBool(profile, ['licensed']) ||
        _profileBool(profile, ['phoneVerified']);
  }

  Widget _buildTrustStrip(Map<String, dynamic> profile) {
    final items = <_TrustItem>[];

    if (_profileBool(profile, [
      'identityVerified',
      'verified',
      'providerVerified',
    ])) {
      items.add(
        const _TrustItem(
          icon: Icons.verified_user_outlined,
          title: 'Identity',
          subtitle: 'Verified',
        ),
      );
    }

    if (_profileBool(profile, ['phoneVerified'])) {
      items.add(
        const _TrustItem(
          icon: Icons.phone_android_outlined,
          title: 'Phone',
          subtitle: 'Verified',
        ),
      );
    }

    if (_profileBool(profile, ['backgroundChecked'])) {
      items.add(
        const _TrustItem(
          icon: Icons.security_outlined,
          title: 'Background',
          subtitle: 'Checked',
        ),
      );
    }

    if (_profileBool(profile, ['businessVerified'])) {
      items.add(
        const _TrustItem(
          icon: Icons.storefront_outlined,
          title: 'Business',
          subtitle: 'Verified',
        ),
      );
    }

    if (_profileBool(profile, ['licensed'])) {
      items.add(
        const _TrustItem(
          icon: Icons.badge_outlined,
          title: 'License',
          subtitle: 'Verified',
        ),
      );
    }

    return _section(
      title: 'Trust & Verification',
      icon: Icons.shield_outlined,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: items.map((item) => _trustBadge(item)).toList(),
      ),
    );
  }

  Widget _trustBadge(_TrustItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE8E2FF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, size: 16, color: AppColors.primary),
          ),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: const TextStyle(
                  fontSize: 9.5,
                  color: AppColors.textMuted,
                ),
              ),
              Text(
                item.subtitle,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(Map<String, dynamic> profile) {
    final about = _profileText(profile, [
      'bio',
      'about',
      'description',
    ], fallback: 'This provider has not added an about section yet.');

    final languages = _profileList(profile, ['languages']);

    final responseTime = _profileText(profile, [
      'responseTime',
      'averageResponseTime',
    ], fallback: 'Not specified');

    return _section(
      title: 'About ${_providerName(profile).split(' ').first}',
      icon: Icons.person_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            about,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 15),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 8) / 2;

              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _infoTile(
                    width: width,
                    icon: Icons.workspace_premium_outlined,
                    label: 'Experience',
                    value: _experience(profile),
                  ),
                  _infoTile(
                    width: width,
                    icon: Icons.language_rounded,
                    label: 'Languages',
                    value: languages.isEmpty
                        ? 'Not specified'
                        : languages.join(', '),
                  ),
                  _infoTile(
                    width: width,
                    icon: Icons.schedule_outlined,
                    label: 'Response',
                    value: responseTime,
                  ),
                  _infoTile(
                    width: width,
                    icon: Icons.calendar_month_outlined,
                    label: 'Member Since',
                    value: _memberSince(profile),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _infoTile({
    required double width,
    required IconData icon,
    required String label,
    required String value,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 17, color: AppColors.primary),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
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
  }

  Widget _buildServicesCard(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    return _section(
      title: 'Services',
      icon: Icons.home_repair_service_outlined,
      trailing: Text(
        '${services.length} Active',
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: services.isEmpty
          ? const _EmptySection(
              icon: Icons.home_repair_service_outlined,
              text: 'No active services right now.',
            )
          : SizedBox(
              height: 151,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: services.length,
                separatorBuilder: (context, index) => const SizedBox(width: 9),
                itemBuilder: (context, index) {
                  final doc = services[index];

                  return _serviceMiniCard(doc);
                },
              ),
            ),
    );
  }

  Widget _serviceMiniCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();

    final title = (data['title'] ?? data['category'] ?? 'Service').toString();

    final category = (data['category'] ?? '').toString();

    final image = _firstServiceImage(data);

    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ServiceDetailsScreen(postId: doc.id, data: data),
          ),
        );
      },
      child: Container(
        width: 146,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFC),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 60,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(11),
              ),
              clipBehavior: Clip.antiAlias,
              child: image == null
                  ? const Icon(
                      Icons.home_repair_service_outlined,
                      color: AppColors.primary,
                      size: 28,
                    )
                  : Image.network(
                      image,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.home_repair_service_outlined,
                        color: AppColors.primary,
                        size: 28,
                      ),
                    ),
            ),
            const SizedBox(height: 7),
            if (category.isNotEmpty)
              Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const Spacer(),
            Text(
              'Free booking',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPortfolioCard(List<String> images) {
    return _section(
      title: 'Work / Portfolio',
      icon: Icons.photo_library_outlined,
      trailing: Text(
        '${images.length} Photos',
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: SizedBox(
        height: 116,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: images.length,
          separatorBuilder: (context, index) => const SizedBox(width: 9),
          itemBuilder: (context, index) {
            return GestureDetector(
              onTap: () => _openGallery(images, index),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Image.network(
                  images[index],
                  width: 148,
                  height: 116,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 148,
                    color: AppColors.primaryLight,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.image_not_supported_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openGallery(List<String> images, int initialIndex) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) {
        final controller = PageController(initialPage: initialIndex);

        return Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              PageView.builder(
                controller: controller,
                itemCount: images.length,
                itemBuilder: (context, index) => InteractiveViewer(
                  child: Center(
                    child: Image.network(images[index], fit: BoxFit.contain),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white24,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReviewsCard({
    required Map<String, dynamic> profile,
    required double rating,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> reviews,
  }) {
    final distribution = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};

    for (final review in reviews) {
      final value = review.data()['rating'];

      final parsed = value is num
          ? value.round()
          : int.tryParse(value?.toString() ?? '') ?? 0;

      if (distribution.containsKey(parsed)) {
        distribution[parsed] = distribution[parsed]! + 1;
      }
    }

    final reviewCount = _reviewCount(profile, reviews);

    return _section(
      title: 'Reviews & Ratings',
      icon: Icons.reviews_outlined,
      trailing: reviewCount > 0
          ? Text(
              '$reviewCount Reviews',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            )
          : null,
      child: reviewCount == 0
          ? const _EmptySection(
              icon: Icons.star_outline_rounded,
              text: 'No reviews yet.',
            )
          : Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 84,
                      child: Column(
                        children: [
                          Text(
                            rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textDark,
                            ),
                          ),
                          _stars(rating, size: 16),
                          const SizedBox(height: 4),
                          Text(
                            '$reviewCount reviews',
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        children: List.generate(5, (index) {
                          final star = 5 - index;

                          final count = distribution[star]!;

                          final ratio = reviews.isEmpty
                              ? 0.0
                              : count / reviews.length;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  child: Text(
                                    '$star',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.star_rounded,
                                  size: 11,
                                  color: AppColors.warning,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: LinearProgressIndicator(
                                      minHeight: 5,
                                      value: ratio,
                                      backgroundColor: const Color(0xFFEEF0F4),
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                            AppColors.primary,
                                          ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '${(ratio * 100).round()}%',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 8.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
                if (reviews.isNotEmpty) ...[
                  const SizedBox(height: 15),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 13),
                  ...reviews
                      .take(3)
                      .map((review) => _reviewTile(review.data())),
                ],
              ],
            ),
    );
  }

  Widget _reviewTile(Map<String, dynamic> data) {
    final name = (data['reviewerName'] ?? data['userName'] ?? 'Griyo User')
        .toString();

    final comment = (data['comment'] ?? data['review'] ?? '').toString();

    final rating = (data['rating'] is num)
        ? (data['rating'] as num).toDouble()
        : double.tryParse(data['rating']?.toString() ?? '') ?? 0;

    final photo = (data['reviewerPhotoUrl'] ?? data['userPhotoUrl'] ?? '')
        .toString()
        .trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: photo.isEmpty
                ? const Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.primary,
                    size: 20,
                  )
                : Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.person_outline_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                    if (data['verifiedService'] == true)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.successSoft,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Text(
                          'Verified Service',
                          style: TextStyle(
                            fontSize: 7.5,
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                _stars(rating, size: 13),
                if (comment.trim().isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    comment,
                    style: const TextStyle(
                      fontSize: 10.5,
                      height: 1.45,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stars(double rating, {double size = 15}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (index) => Icon(
          index < rating.round()
              ? Icons.star_rounded
              : Icons.star_border_rounded,
          size: size,
          color: AppColors.warning,
        ),
      ),
    );
  }

  Widget _buildServiceAreaCard(Map<String, dynamic> profile) {
    final areas = _profileList(profile, [
      'serviceAreas',
      'coverageAreas',
      'areas',
    ]);

    final primary = _location(profile);

    final displayAreas = <String>[
      if (primary.isNotEmpty && primary != 'Service area not specified')
        primary,
      ...areas,
    ];

    final unique = <String>[];

    for (final area in displayAreas) {
      if (!unique.contains(area)) {
        unique.add(area);
      }
    }

    final radius = _serviceRadius(profile);

    return _section(
      title: 'Service Area',
      icon: Icons.map_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (radius.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 11),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.near_me_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Serves within approximately $radius of the provider base area.',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (unique.isEmpty)
            const _EmptySection(
              icon: Icons.location_off_outlined,
              text: 'Service areas not specified.',
            )
          else
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: unique
                  .take(16)
                  .map(
                    (area) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        area,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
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

  Widget _buildAvailabilityCard(Map<String, dynamic> profile) {
    final weekly = _profileMap(profile, ['weeklyAvailability', 'schedule']);

    final emergency = _emergencyAvailable(profile);

    return _section(
      title: 'Availability',
      icon: Icons.event_available_outlined,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: AppColors.successSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  size: 19,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Current status',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _availabilityText(profile),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              if (emergency)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bolt_rounded,
                        size: 14,
                        color: Color(0xFFF97316),
                      ),
                      SizedBox(width: 3),
                      Text(
                        'Emergency',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF97316),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (weekly.isNotEmpty) ...[
            const SizedBox(height: 13),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 12),
            ...weekly.entries
                .take(7)
                .map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 54,
                          child: Text(
                            entry.key,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            entry.value.toString(),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  bool _hasBusinessInfo(Map<String, dynamic> profile) {
    const keys = [
      'businessName',
      'establishedYear',
      'teamSize',
      'businessType',
      'licenseNumber',
    ];

    return keys.any((key) => _profileText(profile, [key]).isNotEmpty);
  }

  Widget _buildBusinessCard(Map<String, dynamic> profile) {
    final entries = <_BusinessInfo>[];

    void add(IconData icon, String label, String value) {
      if (value.trim().isEmpty) return;

      entries.add(_BusinessInfo(icon: icon, label: label, value: value));
    }

    add(
      Icons.storefront_outlined,
      'Business Name',
      _profileText(profile, ['businessName']),
    );

    add(
      Icons.calendar_month_outlined,
      'Established',
      _profileText(profile, ['establishedYear']),
    );

    add(
      Icons.groups_outlined,
      'Team Size',
      _profileText(profile, ['teamSize']),
    );

    add(
      Icons.business_center_outlined,
      'Business Type',
      _profileText(profile, ['businessType']),
    );

    add(
      Icons.badge_outlined,
      'License',
      _profileText(profile, ['licenseNumber']),
    );

    return _section(
      title: 'Business Information',
      icon: Icons.business_outlined,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 8) / 2;

          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: entries
                .map(
                  (entry) => _infoTile(
                    width: width,
                    icon: entry.icon,
                    label: entry.label,
                    value: entry.value,
                  ),
                )
                .toList(),
          );
        },
      ),
    );
  }

  bool _hasPolicies(Map<String, dynamic> profile) {
    const keys = ['serviceGuarantee', 'cancellationPolicy'];

    return keys.any((key) => _profileText(profile, [key]).isNotEmpty) ||
        (_profileNumber(profile, ['warrantyDays']) ?? 0) > 0;
  }

  Widget _buildPoliciesCard(Map<String, dynamic> profile) {
    final rows = <Widget>[];

    void add(IconData icon, String label, String value) {
      if (value.trim().isEmpty) {
        return;
      }

      if (rows.isNotEmpty) {
        rows.add(const Divider(height: 19, color: AppColors.border));
      }

      rows.add(_policyRow(icon: icon, label: label, value: value));
    }

    add(
      Icons.shield_outlined,
      'Service Guarantee',
      _profileText(profile, ['serviceGuarantee']),
    );

    final warranty = _profileNumber(profile, ['warrantyDays'])?.toInt();

    add(
      Icons.verified_outlined,
      'Warranty',
      warranty == null || warranty <= 0
          ? ''
          : '$warranty ${warranty == 1 ? 'day' : 'days'}',
    );

    add(
      Icons.event_busy_outlined,
      'Cancellation',
      _profileText(profile, ['cancellationPolicy']),
    );

    return _section(
      title: 'Service Policies',
      icon: Icons.policy_outlined,
      child: Column(children: rows),
    );
  }

  Widget _policyRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: AppColors.primary),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSafetyNote() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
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
              'Verification badges only describe checks that Griyo has actually completed for this provider. Always review service details and availability before booking.',
              style: TextStyle(
                fontSize: 9.5,
                height: 1.4,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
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
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: AppColors.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 13),
          child,
        ],
      ),
    );
  }

  Widget _buildBottomActions(
    Map<String, dynamic> profile,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> services,
  ) {
    if (_isOwnProfile) {
      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ProviderProfileEditScreen(initialProfile: profile),
                  ),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: const Icon(Icons.edit_outlined, size: 19),
              label: const Text(
                'Edit Public Profile',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ),
      );
    }

    final hasPhone = _publicPhone(services).isNotEmpty;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              height: 50,
              child: OutlinedButton(
                onPressed: hasPhone ? () => _call(services) : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: hasPhone ? AppColors.primary : AppColors.border,
                  ),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.call_outlined, size: 18),
                    SizedBox(height: 2),
                    Text(
                      'Call',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 82,
              height: 50,
              child: OutlinedButton(
                onPressed: _startingChat ? null : () => _chat(profile),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _startingChat
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded, size: 18),
                          SizedBox(height: 2),
                          Text(
                            'Chat',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _submittingRequest
                      ? null
                      : () => _requestService(profile, services),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _submittingRequest
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Request Service',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptySection({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppColors.textLight),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrustItem {
  final IconData icon;
  final String title;
  final String subtitle;

  const _TrustItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}

class _BusinessInfo {
  final IconData icon;
  final String label;
  final String value;

  const _BusinessInfo({
    required this.icon,
    required this.label,
    required this.value,
  });
}
