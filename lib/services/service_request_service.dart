import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/validation/numeric_policy.dart';
import '../models/service_request.dart';
import 'auth_service.dart';
import 'message_service.dart';
import 'service_booking_backend_service.dart';

class ServiceRequestCreationResult {
  const ServiceRequestCreationResult({
    required this.requestId,
    this.conversationId,
  });

  final String requestId;
  final String? conversationId;
}

class ServiceRequestService {
  ServiceRequestService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('service_requests');

  static String get _uid {
    final value = AuthService.uid;

    if (value == null || value.trim().isEmpty) {
      throw Exception('Please sign in to continue.');
    }

    return value.trim();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> customerRequestsStream() {
    final uid = AuthService.uid;

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    // Intentionally no orderBy here so this works without
    // requiring a composite Firestore index.
    return _requests.where('requesterId', isEqualTo: uid).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> providerRequestsStream() {
    final uid = AuthService.uid;

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return _requests.where('providerId', isEqualTo: uid).snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> requestStream(
    String requestId,
  ) {
    return _requests.doc(requestId).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> timelineStream(
    String requestId,
  ) {
    return _requests
        .doc(requestId)
        .collection('timeline')
        .orderBy('createdAt', descending: false)
        .snapshots();
  }

  static Future<ServiceRequestCreationResult> createRequest({
    required String providerId,
    required String providerName,
    String? providerPhotoUrl,
    String providerPhone = '',
    String? servicePostId,
    required String serviceTitle,
    String serviceCategory = '',
    String? serviceImage,
    required String location,
    required String details,
    DateTime? preferredDate,
  }) async {
    final requesterId = _uid;
    final cleanProviderId = providerId.trim();
    final cleanLocation = location.trim();
    final cleanDetails = details.trim();

    if (cleanProviderId.isEmpty) {
      throw Exception('Service provider is unavailable.');
    }

    if (cleanProviderId == requesterId) {
      throw Exception('You cannot request your own service.');
    }

    if (cleanLocation.isEmpty) {
      throw Exception('Please add the service location.');
    }

    if (cleanDetails.isEmpty) {
      throw Exception('Please describe the service you need.');
    }

    final requestRef = _requests.doc();
    final timelineRef = requestRef.collection('timeline').doc();

    final requesterName = AuthService.displayName.trim().isEmpty
        ? 'Griyo User'
        : AuthService.displayName.trim();

    final requesterPhotoUrl = AuthService.photoUrl?.trim();
    final cleanServiceTitle = serviceTitle.trim().isEmpty
        ? 'Service Request'
        : serviceTitle.trim();

    final data = <String, dynamic>{
      'requestId': requestRef.id,
      'requesterId': requesterId,
      'requesterName': requesterName,
      'requesterPhotoUrl': requesterPhotoUrl?.isEmpty == true
          ? null
          : requesterPhotoUrl,
      'requesterPhone': '',
      'providerId': cleanProviderId,
      'providerName': providerName.trim().isEmpty
          ? 'Service Provider'
          : providerName.trim(),
      'providerPhotoUrl': providerPhotoUrl?.trim().isEmpty == true
          ? null
          : providerPhotoUrl?.trim(),
      'providerPhone': providerPhone.trim(),
      'servicePostId': servicePostId,
      'serviceTitle': cleanServiceTitle,
      'serviceCategory': serviceCategory.trim(),
      'serviceImage': serviceImage?.trim().isEmpty == true
          ? null
          : serviceImage?.trim(),
      'location': cleanLocation,
      'details': cleanDetails,
      'budget': '',
      'preferredDate': preferredDate == null
          ? null
          : Timestamp.fromDate(preferredDate),
      'status': ServiceRequestStatus.pending.value,
      'statusUpdatedAt': FieldValue.serverTimestamp(),
      'quotation': <String, dynamic>{
        'amount': null,
        'note': '',
        'status': 'not_sent',
        'createdAt': null,
        'updatedAt': null,
        'by': null,
      },
      'financial': <String, dynamic>{
        'acceptedJobAmount': null,
        'commissionRate': null,
        'commissionAmount': null,
        'commissionStatus': 'none',
        'updatedAt': null,
      },
      'schedule': <String, dynamic>{
        'scheduledAt': null,
        'note': '',
        'updatedAt': null,
        'by': null,
      },
      'conversationId': null,
      'payment': <String, dynamic>{
        'status': 'not_required',
        'amount': null,
        'providerReference': null,
        'updatedAt': null,
      },
      'review': <String, dynamic>{
        'submitted': false,
        'reviewId': null,
        'submittedAt': null,
      },
      'cancellation': <String, dynamic>{'reason': '', 'by': '', 'at': null},
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    // The request and its first timeline event are one logical write. Keeping
    // them in the same batch prevents a visible request without creation
    // history when the second write fails.
    final batch = _firestore.batch();
    batch.set(requestRef, data);
    batch.set(timelineRef, {
      'eventType': 'created',
      'actorId': requesterId,
      'fromStatus': null,
      'toStatus': ServiceRequestStatus.pending.value,
      'note': 'Service request created',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    // Chat is secondary to the service request. A temporary messaging failure
    // must never prevent the request itself from being recorded.
    String? conversationId;

    try {
      conversationId = await MessageService.createConversation(
        otherUserId: cleanProviderId,
        postId: requestRef.id,
        postTitle: cleanServiceTitle,
        postImage: serviceImage,
        postLocation: cleanLocation,
        postPrice: '',
        type: 'service_request',
      );

      await requestRef.update({
        'conversationId': conversationId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Step 3A-1 conversations use a deterministic key, so ensureConversation
      // can safely recover and link the same chat later without creating a
      // duplicate thread.
    }

    if (conversationId != null) {
      final lines = <String>[
        'Service request: $cleanServiceTitle',
        'Location: $cleanLocation',
        if (preferredDate != null)
          'Preferred date: ${_formatDate(preferredDate)}',
        'Details: $cleanDetails',
      ];

      try {
        await MessageService.sendMessage(
          conversationId: conversationId,
          text: lines.join('\n'),
        );
      } catch (_) {
        // The request and its timeline are already safely stored.
      }
    }

    return ServiceRequestCreationResult(
      requestId: requestRef.id,
      conversationId: conversationId,
    );
  }

  static Future<String> ensureConversation(ServiceRequestRecord request) async {
    final uid = _uid;
    final requestRef = _requests.doc(request.id);
    final latestSnapshot = await requestRef.get();
    final latestData = latestSnapshot.data();

    if (latestData == null) {
      throw Exception('Service request not found.');
    }

    final latest = ServiceRequestRecord.fromDocument(latestSnapshot);

    if (!latest.isRequester(uid) && !latest.isProvider(uid)) {
      throw Exception('You do not have access to this service request.');
    }

    final existing = latest.conversationId?.trim();

    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final otherUserId = latest.counterpartId(uid).trim();

    if (otherUserId.isEmpty) {
      throw Exception('The other user is unavailable.');
    }

    final conversationId = await MessageService.createConversation(
      otherUserId: otherUserId,
      postId: latest.id,
      postTitle: latest.serviceTitle,
      postImage: latest.serviceImage,
      postLocation: latest.location,
      postPrice: '',
      type: 'service_request',
    );

    return _firestore.runTransaction<String>((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();

      if (data == null) {
        throw Exception('Service request not found.');
      }

      final current = ServiceRequestRecord.fromDocument(snapshot);

      if (!current.isRequester(uid) && !current.isProvider(uid)) {
        throw Exception('You do not have access to this service request.');
      }

      final linkedConversation = current.conversationId?.trim();

      if (linkedConversation != null && linkedConversation.isNotEmpty) {
        return linkedConversation;
      }

      transaction.update(requestRef, {
        'conversationId': conversationId,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return conversationId;
    });
  }

  static Future<void> acceptRequest(String requestId) async {
    await _transition(
      requestId: requestId,
      allowedFrom: const {ServiceRequestStatus.pending},
      to: ServiceRequestStatus.accepted,
      providerOnly: true,
      eventType: 'accepted',
      note: 'Provider accepted the request',
    );
  }

  static Future<void> rejectRequest(
    String requestId, {
    String reason = '',
  }) async {
    await _transition(
      requestId: requestId,
      allowedFrom: const {ServiceRequestStatus.pending},
      to: ServiceRequestStatus.rejected,
      providerOnly: true,
      eventType: 'rejected',
      note: reason.trim().isEmpty
          ? 'Provider rejected the request'
          : reason.trim(),
      extraUpdate: {
        'cancellation': {
          'reason': reason.trim(),
          'by': _uid,
          'at': FieldValue.serverTimestamp(),
        },
      },
    );
  }

  static Future<void> scheduleRequest({
    required String requestId,
    required DateTime scheduledAt,
    String note = '',
  }) => ServiceBookingBackendService.update(
    requestId: requestId,
    action: 'schedule',
    details: {
      'scheduledAt': scheduledAt.millisecondsSinceEpoch,
      'note': note.trim(),
    },
  );

  static Future<void> startJob(String requestId) async {
    await _transition(
      requestId: requestId,
      allowedFrom: const {ServiceRequestStatus.scheduled},
      to: ServiceRequestStatus.inProgress,
      providerOnly: true,
      eventType: 'started',
      note: 'Service work started',
    );
  }

  static Future<void> finishJob(String requestId) =>
      ServiceBookingBackendService.update(
        requestId: requestId,
        action: 'finish',
      );

  static Future<void> confirmCompletion(String requestId) =>
      ServiceBookingBackendService.update(
        requestId: requestId,
        action: 'complete',
      );

  static Future<void> cancelRequest({
    required String requestId,
    required String reason,
  }) => ServiceBookingBackendService.update(
    requestId: requestId,
    action: 'cancel',
    details: {'reason': reason.trim()},
  );

  static Future<String> submitReview({
    required ServiceRequestRecord request,
    required double rating,
    required String comment,
  }) async {
    final uid = _uid;

    if (!request.isRequester(uid)) {
      throw Exception('Only the customer can review this service.');
    }

    if (request.status != ServiceRequestStatus.completed ||
        !request.reviewEligible) {
      throw Exception('You can review after the customer confirms completion.');
    }

    if (request.reviewSubmitted) {
      throw Exception('You already reviewed this service.');
    }

    if (!NumericPolicy.isInRange(rating, min: 1, max: 5)) {
      throw Exception('Rating must be between 1 and 5.');
    }

    final reviewRef = _firestore.collection('reviews').doc();

    final requestRef = _requests.doc(request.id);

    await _firestore.runTransaction((transaction) async {
      final latest = await transaction.get(requestRef);

      final data = latest.data();

      if (data == null) {
        throw Exception('Service request not found.');
      }

      final latestRequest = ServiceRequestRecord.fromMap(request.id, data);

      if (!latestRequest.isRequester(uid)) {
        throw Exception('Only the customer can review this service.');
      }

      if (latestRequest.status != ServiceRequestStatus.completed ||
          !latestRequest.reviewEligible) {
        throw Exception(
          'You can review after the customer confirms completion.',
        );
      }

      if (latestRequest.reviewSubmitted) {
        throw Exception('This service has already been reviewed.');
      }

      if (latestRequest.providerId.trim().isEmpty) {
        throw Exception('Service provider information is unavailable.');
      }

      transaction.set(reviewRef, {
        'reviewId': reviewRef.id,
        'requestId': latestRequest.id,
        'providerId': latestRequest.providerId,
        'servicePostId': latestRequest.servicePostId,
        'serviceTitle': latestRequest.serviceTitle,
        'reviewerId': latestRequest.requesterId,
        'reviewerName': latestRequest.requesterName,
        'reviewerPhotoUrl': latestRequest.requesterPhotoUrl,
        'rating': rating,
        'comment': comment.trim(),
        'verifiedService': true,
        'status': 'published',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(requestRef, {
        'review': {
          'submitted': true,
          'reviewId': reviewRef.id,
          'submittedAt': FieldValue.serverTimestamp(),
        },
        'reviewSubmitted': true,
        'reviewId': reviewRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.set(requestRef.collection('timeline').doc(), {
        'eventType': 'reviewed',
        'actorId': uid,
        'fromStatus': ServiceRequestStatus.completed.value,
        'toStatus': ServiceRequestStatus.completed.value,
        'note': comment.trim(),
        'rating': rating,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    return reviewRef.id;
  }

  static Future<void> _transition({
    required String requestId,
    required Set<ServiceRequestStatus> allowedFrom,
    required ServiceRequestStatus to,
    required bool providerOnly,
    required String eventType,
    required String note,
    Map<String, dynamic> extraUpdate = const {},
  }) async {
    final uid = _uid;
    final ref = _requests.doc(requestId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      final data = snapshot.data();

      if (data == null) {
        throw Exception('Service request not found.');
      }

      final providerId = (data['providerId'] ?? '').toString();

      if (providerOnly && providerId != uid) {
        throw Exception('Only the service provider can do this.');
      }

      final current = ServiceRequestStatusX.fromValue(data['status']);

      if (current == to) return;

      if (!allowedFrom.contains(current)) {
        throw Exception(
          'This action is not available for the current request status.',
        );
      }

      transaction.update(ref, {
        'status': to.value,
        'statusUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        ...extraUpdate,
      });

      transaction.set(ref.collection('timeline').doc(), {
        'eventType': eventType,
        'actorId': uid,
        'fromStatus': current.value,
        'toStatus': to.value,
        'note': note,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');

    final month = value.month.toString().padLeft(2, '0');

    return '$day/$month/${value.year}';
  }
}
