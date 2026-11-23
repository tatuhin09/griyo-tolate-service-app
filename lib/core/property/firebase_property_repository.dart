import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/auth_service.dart';
import 'firebase_property_mapper.dart';
import 'property_record.dart';
import 'property_repository.dart';

class FirebasePropertyRepository implements PropertyRepository {
  FirebasePropertyRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _posts =>
      _firestore.collection('posts');

  @override
  Stream<List<PropertyRecord>> watchAll({
    int? limit,
    bool newestFirst = false,
  }) {
    Query<Map<String, dynamic>> query = _posts;
    if (newestFirst) {
      query = query.orderBy('createdAt', descending: true);
    }
    if (limit != null) {
      query = query.limit(limit);
    }
    return query.snapshots().map(_recordsFromSnapshot);
  }

  @override
  Stream<List<PropertyRecord>> watchByOwner(String firebaseOwnerUid) {
    final ownerId = firebaseOwnerUid.trim();
    if (ownerId.isEmpty) return Stream.value(const <PropertyRecord>[]);
    return _posts
        .where('ownerId', isEqualTo: ownerId)
        .snapshots()
        .map(_recordsFromSnapshot);
  }

  @override
  Future<List<PropertyRecord>> fetchAll({int? limit}) async {
    Query<Map<String, dynamic>> query = _posts;
    if (limit != null) query = query.limit(limit);
    return _recordsFromSnapshot(await query.get());
  }

  @override
  Future<PropertyRecord?> fetchById(String documentId) async {
    final snapshot = await _posts.doc(documentId).get();
    final data = snapshot.data();
    return data == null
        ? null
        : PropertyRecord(
            id: snapshot.id,
            data: FirebasePropertyMapper.normalizeDocument(data),
          );
  }

  @override
  Future<String> create(Map<String, dynamic> data, {String? draftId}) async {
    final uid = AuthService.uid?.trim() ?? '';
    if (uid.isEmpty) throw StateError('User is not signed in.');
    if (data['ownerId']?.toString().trim() != uid) {
      throw StateError('Property owner does not match the signed-in user.');
    }

    final ref = _posts.doc(draftId);
    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(ref);
      if (existing.exists) {
        if (existing.data()?['ownerId'] != uid) {
          throw StateError('Listing id belongs to another user.');
        }
        // A retry after publication must not publish a duplicate.
        return;
      }
      transaction.set(ref, {
        ...data,
        'postId': ref.id,
        'listingType': 'property_rent',
        'status': 'active',
        'isFeatured': false,
        'isVerified': false,
        'saveCount': 0,
        'viewCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    return ref.id;
  }

  @override
  Future<void> updateListing(
    PropertyRecord original,
    Map<String, dynamic> changes,
  ) async {
    final uid = AuthService.uid?.trim() ?? '';
    if (uid.isEmpty) throw StateError('User is not signed in.');
    const allowed = {
      'title',
      'description',
      'rent',
      'rentPeriod',
      'advance',
      'serviceCharge',
      'negotiable',
      'availability',
      'propertyDetails',
      'location',
      'media',
      'contact',
    };
    final ref = _posts.doc(original.id);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null || data['ownerId'] != uid) {
        throw StateError('Only the owner can edit this listing.');
      }
      final current = FirebasePropertyMapper.normalizeDocument(data);
      if (current['updatedAt'] != original.data['updatedAt']) {
        throw const ListingEditConflict();
      }
      transaction.update(ref, {
        for (final entry in changes.entries)
          if (allowed.contains(entry.key)) entry.key: entry.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> updateStatus({
    required String documentId,
    required String status,
  }) async {
    const allowed = {'active', 'paused', 'rented', 'archived'};
    final uid = AuthService.uid?.trim() ?? '';
    final id = documentId.trim();
    if (uid.isEmpty) throw StateError('User is not signed in.');
    if (id.isEmpty || !allowed.contains(status)) {
      throw ArgumentError('Unsupported status change.');
    }

    final ref = _posts.doc(id);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null) throw StateError('Post was not found.');
      if (data['ownerId']?.toString() != uid) {
        throw StateError('Only the post owner can update this status.');
      }
      final current = (data['status'] ?? 'active').toString().toLowerCase();
      final terminal = current == 'rented' || current == 'archived';
      if (terminal && status == 'active') {
        throw StateError('Terminal listings must be relisted as a new post.');
      }
      transaction.update(ref, {
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<String> relist(String documentId) async {
    final uid = AuthService.uid?.trim() ?? '';
    final id = documentId.trim();
    if (uid.isEmpty) throw StateError('User is not signed in.');
    if (id.isEmpty) throw ArgumentError('Invalid property post.');

    final sourceRef = _posts.doc(id);
    final newRef = _posts.doc();
    await _firestore.runTransaction((transaction) async {
      final source = await transaction.get(sourceRef);
      final data = source.data();
      if (!source.exists || data == null) {
        throw StateError('Original post was not found.');
      }
      if (data['ownerId']?.toString() != uid) {
        throw StateError('Only the post owner can relist it.');
      }
      final current = (data['status'] ?? 'active').toString().toLowerCase();
      if (current != 'rented' && current != 'archived') {
        throw StateError('Only rented or archived properties can be relisted.');
      }

      final copy = <String, dynamic>{
        ...data,
        'postId': newRef.id,
        'listingType': 'property_rent',
        'status': 'active',
        'isAvailable': true,
        'saveCount': 0,
        'viewCount': 0,
        'isFeatured': false,
        'isVerified': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'relistedFrom': source.id,
      };

      final availability = data['availability'];
      if (availability is Map) {
        copy['availability'] = <String, dynamic>{
          ...Map<String, dynamic>.from(availability),
          'isUnavailable': false,
        };
      }
      transaction.set(newRef, copy);
    });
    return newRef.id;
  }

  List<PropertyRecord> _recordsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    return snapshot.docs
        .map(
          (doc) => PropertyRecord(
            id: doc.id,
            data: FirebasePropertyMapper.normalizeDocument(doc.data()),
          ),
        )
        .toList(growable: false);
  }
}
