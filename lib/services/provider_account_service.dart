import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/validation/numeric_policy.dart';
import '../models/service_request.dart';
import '../models/provider_mode_state.dart';
import 'auth_service.dart';

class ProviderPerformanceSummary {
  const ProviderPerformanceSummary({
    required this.pending,
    required this.active,
    required this.completed,
    required this.cancelledOrRejected,
    required this.totalJobs,
    required this.rating,
    required this.reviewCount,
    required this.verified,
  });

  final int pending;
  final int active;
  final int completed;
  final int cancelledOrRejected;
  final int totalJobs;

  final double rating;
  final int reviewCount;
  final bool verified;

  double get completionRate {
    final closed = completed + cancelledOrRejected;

    if (closed <= 0) return 0;

    return completed / closed;
  }

  String get tier {
    if (completed >= 100 && rating >= 4.8 && completionRate >= .95) {
      return 'Elite Pro';
    }

    if (completed >= 30 && rating >= 4.7 && completionRate >= .92) {
      return 'Top Pro';
    }

    if (completed >= 10 && rating >= 4.5 && completionRate >= .85) {
      return 'Rising Pro';
    }

    if (verified) {
      return 'Verified Provider';
    }

    return 'New Provider';
  }
}

class ProviderAccountService {
  ProviderAccountService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static String? get _uid => AuthService.uid?.trim();

  static DocumentReference<Map<String, dynamic>>? get _userRef {
    final uid = _uid;

    if (uid == null || uid.isEmpty) {
      return null;
    }

    return _firestore.collection('users').doc(uid);
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>>
  providerProfileStream() {
    final ref = _userRef;

    if (ref == null) {
      return const Stream.empty();
    }

    return ref.snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> incomingRequestsStream() {
    final uid = _uid;

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return _firestore
        .collection('service_requests')
        .where('providerId', isEqualTo: uid)
        .snapshots();
  }

  static bool providerModeEnabledFrom(Map<String, dynamic> data) {
    return ProviderModeState.fromMap(data).enabled;
  }

  static bool hasProviderAccountFrom(Map<String, dynamic> data) {
    return ProviderModeState.fromMap(data).hasAccount;
  }

  static Future<bool> isProviderModeEnabled() async {
    final ref = _userRef;
    if (ref == null) return false;

    final snapshot = await ref.get(const GetOptions(source: Source.server));
    return providerModeEnabledFrom(snapshot.data() ?? const {});
  }

  static Future<void> enableProviderMode() async {
    final uid = _uid;
    final ref = _userRef;

    if (uid == null || uid.isEmpty || ref == null) {
      throw Exception('Please sign in to enable Provider Mode.');
    }

    final providerRef = _firestore.collection('provider_profiles').doc(uid);
    await _firestore.runTransaction((transaction) async {
      final account = await transaction.get(ref);
      final providerProfile = await transaction.get(providerRef);
      if (!account.exists) {
        throw Exception(
          'Your account could not be loaded. Please sign in again.',
        );
      }

      transaction.update(ref, {
        'roles': FieldValue.arrayUnion(['customer', 'service_provider']),
        'providerModeEnabled': true,
        'activeMode': 'service_provider',
        'serviceProvider.enabled': true,
        'serviceProvider.updatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (providerProfile.exists &&
          providerProfile.data()?['profileStatus'] != 'draft') {
        transaction.update(providerRef, {
          'enabled': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  static Future<void> pauseProviderMode() async {
    final uid = _uid;
    final ref = _userRef;

    if (uid == null || uid.isEmpty || ref == null) {
      throw Exception('Please sign in to continue.');
    }

    final requestSnapshot = await _firestore
        .collection('service_requests')
        .where('providerId', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));

    final hasOpenWork = requestSnapshot.docs.any((document) {
      return ServiceRequestStatusX.fromValue(
        document.data()['status'],
      ).isActive;
    });

    if (hasOpenWork) {
      throw Exception(
        'Finish or cancel your active service requests before pausing Provider Mode.',
      );
    }

    final offerSnapshot = await _firestore
        .collection('service_need_offers')
        .where('providerId', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
    final activeOffers = offerSnapshot.docs.where(
      (document) => document.data()['status'] == 'active',
    );
    final offeredNeeds = await Future.wait(
      activeOffers.map(
        (offer) => _firestore
            .collection('service_need_posts')
            .doc(offer.data()['serviceNeedId'] as String)
            .get(const GetOptions(source: Source.server)),
      ),
    );
    final hasOpenOffer = offeredNeeds.any(
      (need) => const {
        'open',
        'offer_limit_reached',
      }.contains(need.data()?['status']),
    );

    if (hasOpenOffer) {
      throw Exception(
        'Withdraw your active service offers before pausing Provider Mode.',
      );
    }

    final serviceSnapshot = await _firestore
        .collection('service_posts')
        .where('providerId', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));
    final activeServices = serviceSnapshot.docs.where((document) {
      final status =
          document.data()['status']?.toString().trim().toLowerCase() ?? '';
      return const {'', 'active', 'published', 'available'}.contains(status);
    }).toList();

    final providerRef = _firestore.collection('provider_profiles').doc(uid);
    final providerProfile = await providerRef.get(
      const GetOptions(source: Source.server),
    );

    // Keep the customer-facing hide operation atomic. A production backend
    // should own this transition if providers can exceed this listing cap.
    if (activeServices.length > 450) {
      throw Exception(
        'Provider Mode could not be paused automatically. Please archive some active services and try again.',
      );
    }

    final batch = _firestore.batch();
    for (final service in activeServices) {
      batch.update(service.reference, {
        'status': 'paused',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    if (providerProfile.exists) {
      batch.update(providerRef, {
        'enabled': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    batch.update(ref, {
      'providerModeEnabled': false,
      'activeMode': 'customer',
      'serviceProvider.enabled': false,
      'serviceProvider.updatedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  static Future<void> switchToCustomerMode() async {
    final ref = _userRef;

    if (ref == null) {
      throw Exception('Please sign in to continue.');
    }

    await ref.set({
      'activeMode': 'customer',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static ProviderPerformanceSummary performanceFrom({
    required List<ServiceRequestRecord> requests,
    required Map<String, dynamic> profile,
  }) {
    var pending = 0;
    var active = 0;
    var completed = 0;
    var cancelledOrRejected = 0;

    for (final request in requests) {
      switch (request.status) {
        case ServiceRequestStatus.pending:
          pending++;
          break;

        case ServiceRequestStatus.accepted:
        case ServiceRequestStatus.scheduled:
        case ServiceRequestStatus.inProgress:
        case ServiceRequestStatus.completionPending:
          active++;
          break;

        case ServiceRequestStatus.completed:
          completed++;
          break;

        case ServiceRequestStatus.cancelled:
        case ServiceRequestStatus.rejected:
          cancelledOrRejected++;
          break;
      }
    }

    double number(dynamic value) => NumericPolicy.finiteOrZero(value);

    final rating = number(profile['rating'] ?? profile['averageRating']);

    final reviewCount = number(
      profile['reviewCount'] ?? profile['reviewsCount'],
    ).toInt();

    final verified =
        profile['verified'] == true ||
        profile['providerVerified'] == true ||
        profile['identityVerified'] == true;

    return ProviderPerformanceSummary(
      pending: pending,
      active: active,
      completed: completed,
      cancelledOrRejected: cancelledOrRejected,
      totalJobs: requests.length,
      rating: rating,
      reviewCount: reviewCount,
      verified: verified,
    );
  }
}
