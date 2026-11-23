import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/provider_mode_state.dart';
import '../models/service_need_offer.dart';
import '../models/service_need_post.dart';
import 'auth_service.dart';

class ServiceNeedOfferService {
  ServiceNeedOfferService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get _offers =>
      _firestore.collection('service_need_offers');

  static CollectionReference<Map<String, dynamic>> get _needs =>
      _firestore.collection('service_need_posts');

  static String get _uid {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      throw Exception('Please sign in to continue.');
    }

    return uid;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> myOffersStream() {
    final uid = AuthService.uid?.trim();

    if (uid == null || uid.isEmpty) {
      return const Stream.empty();
    }

    return _offers.where('providerId', isEqualTo: uid).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> offersForNeedStream(
    String serviceNeedId,
  ) {
    final cleanNeedId = serviceNeedId.trim();

    if (cleanNeedId.isEmpty) {
      return const Stream.empty();
    }

    return _offers
        .where('serviceNeedId', isEqualTo: cleanNeedId)
        .where('customerId', isEqualTo: _uid)
        .snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> myOfferForNeedStream(
    String serviceNeedId,
  ) {
    final uid = AuthService.uid?.trim();
    final cleanNeedId = serviceNeedId.trim();

    if (uid == null || uid.isEmpty || cleanNeedId.isEmpty) {
      return const Stream.empty();
    }

    return _offers.doc(_offerDocumentId(cleanNeedId, uid)).snapshots();
  }

  static Future<String> sendOrUpdateOffer({
    required String serviceNeedId,
    required String message,
    required String estimatedDuration,
    DateTime? availableDate,
    required String availableTime,
  }) async {
    final providerId = _uid;
    final cleanNeedId = serviceNeedId.trim();
    final cleanMessage = message.trim();
    final cleanDuration = estimatedDuration.trim();
    final cleanAvailableTime = availableTime.trim();

    if (cleanNeedId.isEmpty) {
      throw Exception('Service need is unavailable.');
    }

    if (cleanMessage.length < 10 || cleanMessage.length > 1000) {
      throw Exception('Please explain what your offer includes.');
    }

    if (cleanDuration.length < 2 || cleanDuration.length > 80) {
      throw Exception('Please add an estimated work duration.');
    }

    final offerId = _offerDocumentId(cleanNeedId, providerId);

    final needRef = _needs.doc(cleanNeedId);
    final offerRef = _offers.doc(offerId);
    final providerRef = _firestore.collection('users').doc(providerId);

    await _firestore.runTransaction((transaction) async {
      final needSnapshot = await transaction.get(needRef);
      final offerSnapshot = await transaction.get(offerRef);
      final providerSnapshot = await transaction.get(providerRef);

      final needData = needSnapshot.data();

      if (needData == null) {
        throw Exception('This service need is no longer available.');
      }

      final providerData = providerSnapshot.data() ?? const <String, dynamic>{};

      if (!_providerModeEnabled(providerData)) {
        throw Exception('Enable Provider Mode before sending an offer.');
      }

      if (_text(needData['requestMode']) != 'marketplace' ||
          _text(needData['visibility']) != 'matched_providers') {
        throw Exception('This job does not accept marketplace offers.');
      }

      final customerId = _text(needData['customerId']);

      if (customerId.isEmpty) {
        throw Exception('The customer account is unavailable.');
      }

      if (customerId == providerId) {
        throw Exception('You cannot send an offer to your own request.');
      }

      final matchedProviderIds = needData['matchedProviderIds'];

      final isMatched =
          matchedProviderIds is Iterable &&
          matchedProviderIds.any((value) => value.toString() == providerId);

      if (!isMatched) {
        throw Exception('This job is not matched to your provider account.');
      }

      final needStatus = ServiceNeedStatusX.fromValue(needData['status']);

      final existingOfferData = offerSnapshot.data();

      final isExistingActiveOffer =
          existingOfferData != null &&
          ServiceNeedOfferStatusX.fromValue(existingOfferData['status']) ==
              ServiceNeedOfferStatus.active;

      if (existingOfferData != null && !isExistingActiveOffer) {
        throw Exception('This offer can no longer be edited.');
      }

      final canEditExisting =
          isExistingActiveOffer &&
          (needStatus == ServiceNeedStatus.open ||
              needStatus == ServiceNeedStatus.offerLimitReached);

      final canCreateNew =
          existingOfferData == null && needStatus == ServiceNeedStatus.open;

      if (!canEditExisting && !canCreateNew) {
        throw Exception('This job is no longer accepting offers.');
      }

      final offerCount = _int(needData['offerCount']);

      final maxOffers = _int(needData['maxOffers'], fallback: 5);

      if (canCreateNew && offerCount >= maxOffers) {
        throw Exception('This job has already received enough offers.');
      }

      final providerName = _text(
        providerData['displayName'] ?? providerData['providerName'],
        fallback: AuthService.displayName.trim().isEmpty
            ? 'Griyo Provider'
            : AuthService.displayName.trim(),
      );

      final providerPhotoUrl = _nullableText(
        providerData['photoUrl'] ??
            providerData['providerPhotoUrl'] ??
            AuthService.photoUrl,
      );

      final offerData = <String, dynamic>{
        'offerId': offerId,
        'offerType': 'marketplace_service_need',
        'serviceNeedId': cleanNeedId,
        'customerId': customerId,
        'providerId': providerId,
        'providerName': providerName,
        'providerPhotoUrl': providerPhotoUrl,
        'job': {
          'title': _text(needData['title'], fallback: 'Service Needed'),
          'categoryId': _text(needData['categoryId']),
          'categoryTitle': _text(
            needData['categoryTitle'],
            fallback: 'Home Service',
          ),
          'area': _text(needData['area']),
          'urgent': needData['urgent'] == true,
        },
        'amount': 0,
        'currency': 'BDT',
        'message': cleanMessage,
        'estimatedDuration': cleanDuration,
        'availability': {
          'date': availableDate == null
              ? null
              : Timestamp.fromDate(availableDate),
          'time': cleanAvailableTime.isEmpty ? 'Flexible' : cleanAvailableTime,
        },
        'status': ServiceNeedOfferStatus.active.value,
        'serviceRequestId': null,
        if (existingOfferData == null)
          'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      transaction.set(offerRef, offerData, SetOptions(merge: true));

      if (canCreateNew) {
        final nextOfferCount = offerCount + 1;

        transaction.update(needRef, {
          'offerCount': nextOfferCount,
          'status': nextOfferCount >= maxOffers
              ? ServiceNeedStatus.offerLimitReached.value
              : ServiceNeedStatus.open.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });

    return offerId;
  }

  static Future<void> withdrawOffer(String serviceNeedId) async {
    final providerId = _uid;
    final cleanNeedId = serviceNeedId.trim();

    if (cleanNeedId.isEmpty) {
      throw Exception('Service need is unavailable.');
    }

    final offerId = _offerDocumentId(cleanNeedId, providerId);

    final needRef = _needs.doc(cleanNeedId);
    final offerRef = _offers.doc(offerId);

    await _firestore.runTransaction((transaction) async {
      final needSnapshot = await transaction.get(needRef);
      final offerSnapshot = await transaction.get(offerRef);

      final needData = needSnapshot.data();
      final offerData = offerSnapshot.data();

      if (needData == null || offerData == null) {
        throw Exception('Offer not found.');
      }

      if (_text(offerData['providerId']) != providerId) {
        throw Exception('You cannot withdraw this offer.');
      }

      final offerStatus = ServiceNeedOfferStatusX.fromValue(
        offerData['status'],
      );

      if (offerStatus != ServiceNeedOfferStatus.active) {
        throw Exception('This offer can no longer be withdrawn.');
      }

      final needStatus = ServiceNeedStatusX.fromValue(needData['status']);

      if (needStatus != ServiceNeedStatus.open &&
          needStatus != ServiceNeedStatus.offerLimitReached) {
        throw Exception('This job is already closed for changes.');
      }

      final offerCount = _int(needData['offerCount']);

      final nextOfferCount = offerCount > 0 ? offerCount - 1 : 0;

      final maxOffers = _int(needData['maxOffers'], fallback: 5);

      transaction.update(offerRef, {
        'status': ServiceNeedOfferStatus.withdrawn.value,
        'withdrawnAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(needRef, {
        'offerCount': nextOfferCount,
        if (needStatus == ServiceNeedStatus.offerLimitReached &&
            nextOfferCount < maxOffers)
          'status': ServiceNeedStatus.open.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static String _offerDocumentId(String serviceNeedId, String providerId) {
    return '$serviceNeedId--$providerId';
  }
}

bool _providerModeEnabled(Map<String, dynamic> data) {
  return ProviderModeState.fromMap(data).enabled;
}

String _text(dynamic value, {String fallback = ''}) {
  final result = value?.toString().trim() ?? '';
  return result.isEmpty ? fallback : result;
}

String? _nullableText(dynamic value) {
  final result = value?.toString().trim();

  if (result == null || result.isEmpty) {
    return null;
  }

  return result;
}

int _int(dynamic value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }

  if (value is num) {
    return value.toInt();
  }

  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
