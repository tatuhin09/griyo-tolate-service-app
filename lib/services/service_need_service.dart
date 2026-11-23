import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/service_need_post.dart';
import 'auth_service.dart';

class ServiceNeedService {
  ServiceNeedService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get _posts =>
      _firestore.collection('service_need_posts');

  static String get _uid {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      throw Exception('Please sign in to continue.');
    }

    return uid;
  }

  static Future<String> createMarketplaceNeed({
    required String categoryId,
    required String categoryTitle,
    required String title,
    required String description,
    required List<String> imageUrls,
    required String area,
    DateTime? preferredDate,
    required String preferredTime,
    required bool urgent,
    required bool atHomeService,
  }) async {
    final uid = _uid;

    final cleanTitle = title.trim();
    final cleanDescription = description.trim();
    final cleanArea = area.trim();

    if (categoryId.trim().isEmpty || categoryTitle.trim().isEmpty) {
      throw Exception('Please select a service category.');
    }

    if (cleanTitle.length < 5) {
      throw Exception('Please add a clear job title.');
    }

    if (cleanDescription.length < 10) {
      throw Exception('Please describe what service you need.');
    }

    if (cleanArea.isEmpty) {
      throw Exception('Please add your area or location.');
    }

    final ref = _posts.doc();

    final customerName = AuthService.displayName.trim().isEmpty
        ? 'Griyo Customer'
        : AuthService.displayName.trim();

    final customerPhoto = AuthService.photoUrl?.trim();

    await ref.set({
      'postId': ref.id,
      'postType': 'service_need',
      'requestMode': 'marketplace',

      // Customer needs are not ordinary public-feed posts.
      'visibility': 'matched_providers',
      'matchedProviderIds': <String>[],

      'status': ServiceNeedStatus.open.value,

      'customerId': uid,
      'customerName': customerName,
      'customerPhotoUrl': customerPhoto?.isEmpty == true ? null : customerPhoto,

      'categoryId': categoryId.trim(),
      'categoryTitle': categoryTitle.trim(),

      'title': cleanTitle,
      'description': cleanDescription,
      'imageUrls': imageUrls,

      // Area only. Never save a phone number or exact home address here.
      'area': cleanArea,

      'budget': {'type': 'free', 'min': null, 'max': null},

      'schedule': {
        'preferredDate': preferredDate == null
            ? null
            : Timestamp.fromDate(preferredDate),
        'preferredTime': preferredTime.trim().isEmpty
            ? 'Flexible'
            : preferredTime.trim(),
      },

      'urgent': urgent,
      'atHomeService': atHomeService,

      // Keep provider competition controlled.
      'offerCount': 0,
      'maxOffers': 5,
      'selectedProviderId': null,
      'selectedOfferId': null,

      // Filled later only when a direct request is explicitly
      // expanded by the customer to get offers from other providers.
      'sourceDirectRequestId': null,

      // A trusted matcher/notification backend can process this later.
      'matching': {
        'status': 'pending',
        'batchSize': 10,
        'notifiedProviderCount': 0,
        'lastMatchedAt': null,
      },

      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return ref.id;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myNeedsStream() {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return _posts.where('customerId', isEqualTo: uid).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>>
  matchedNeedsForProviderStream() {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return _posts.where('matchedProviderIds', arrayContains: uid).snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> needStream(
    String postId,
  ) {
    return _posts.doc(postId).snapshots();
  }

  static Future<void> cancelNeed(String postId, {String reason = ''}) async {
    final uid = _uid;
    final ref = _posts.doc(postId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      final data = snapshot.data();

      if (data == null) {
        throw Exception('Service need post not found.');
      }

      if ((data['customerId'] ?? '').toString() != uid) {
        throw Exception('You cannot cancel this request.');
      }

      final status = ServiceNeedStatusX.fromValue(data['status']);

      if (status == ServiceNeedStatus.cancelled ||
          status == ServiceNeedStatus.closed ||
          status == ServiceNeedStatus.booking) {
        throw Exception('This request can no longer be cancelled here.');
      }

      transaction.update(ref, {
        'status': ServiceNeedStatus.cancelled.value,
        'cancellation': {
          'reason': reason.trim(),
          'by': uid,
          'at': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
