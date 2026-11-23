import 'package:cloud_firestore/cloud_firestore.dart';

import 'auth_service.dart';

class UserActivityService {
  UserActivityService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static Future<void> recordSearch(String query, {String? postType}) async {
    final user = AuthService.currentUser;
    final value = query.trim();

    if (user == null || value.isEmpty) return;

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('activity')
          .add({
            'type': 'search',
            'query': value.toLowerCase(),
            'postType': postType,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } catch (_) {
      // Recommendation logging যেন app use block না করে.
    }
  }

  static Future<void> recordPostView({
    required String postId,
    required String postType,
    String? title,
    String? category,
    String? location,
  }) async {
    final user = AuthService.currentUser;

    if (user == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('activity')
          .add({
            'type': 'view',
            'postId': postId,
            'postType': postType,
            'title': title?.trim(),
            'category': category?.trim(),
            'location': location?.trim(),
            'createdAt': FieldValue.serverTimestamp(),
          });
    } catch (_) {}
  }

  static Future<void> recordCategoryTap({
    required String category,
    String? postType,
  }) async {
    final user = AuthService.currentUser;

    if (user == null || category.trim().isEmpty) {
      return;
    }

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('activity')
          .add({
            'type': 'category',
            'category': category.trim(),
            'postType': postType,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } catch (_) {}
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> recentActivityStream({
    int limit = 50,
  }) {
    final user = AuthService.currentUser;

    if (user == null) {
      return const Stream.empty();
    }

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('activity')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots();
  }

  static Future<List<Map<String, dynamic>>> getRecentActivity({
    int limit = 50,
  }) async {
    final user = AuthService.currentUser;

    if (user == null) return [];

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('activity')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs.map((doc) => {'id': doc.id, ...doc.data()}).toList();
    } catch (_) {
      return [];
    }
  }
}
