import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/property/property_repositories.dart';
import 'auth_service.dart';

class UserProfileService {
  UserProfileService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _publicProfileRef(
    String userId,
  ) {
    return _firestore.collection('public_profiles').doc(userId);
  }

  static String? get _uid => AuthService.uid;

  static Stream<DocumentSnapshot<Map<String, dynamic>>> publicProfileStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _publicProfileRef(userId.trim()).snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>>
  providerPublicProfileStream(String userId) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('provider_profiles')
        .doc(userId.trim())
        .snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> accountStream() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return const Stream.empty();
    return _firestore.collection('users').doc(uid).snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> homeRequestsStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('looking_for_posts')
        .where('userId', isEqualTo: userId.trim())
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> servicesStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('service_posts')
        .where('providerId', isEqualTo: userId.trim())
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> followersStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('profile_follows')
        .where('followingId', isEqualTo: userId.trim())
        .snapshots();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> followingStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('profile_follows')
        .where('followerId', isEqualTo: userId.trim())
        .snapshots();
  }

  static Stream<bool> isFollowingStream(String userId) {
    final uid = _uid;
    final target = userId.trim();

    if (uid == null || uid.isEmpty || target.isEmpty || uid == target) {
      return Stream<bool>.value(false);
    }

    return _firestore
        .collection('profile_follows')
        .doc(_followId(uid, target))
        .snapshots()
        .map((snapshot) => snapshot.exists);
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> profileViewsStream(
    String userId,
  ) {
    if (userId.trim().isEmpty) return const Stream.empty();
    return _firestore
        .collection('profile_views')
        .doc(userId.trim())
        .collection('viewers')
        .snapshots();
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> preferencesStream() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return const Stream.empty();
    return _firestore.collection('user_preferences').doc(uid).snapshots();
  }

  static Future<void> ensureCurrentProfile() async {
    final user = AuthService.currentUser;
    if (user == null) return;

    final account = await _firestore.collection('users').doc(user.uid).get();
    final accountData = account.data() ?? const <String, dynamic>{};
    var displayName = _firstText([
      accountData['displayName'],
      user.displayName,
      AuthService.displayName,
    ], fallback: 'Griyo User');
    if (displayName.length < 2) displayName = 'Griyo User';
    final photoUrl = _firstText([accountData['photoUrl'], user.photoURL]);
    final ref = _publicProfileRef(user.uid);
    final existing = await ref.get();
    if (existing.exists) {
      final existingIdentity =
          existing.data()?['professionalIdentity']?.toString().trim() ?? '';

      // v1 temporarily wrote Service Provider into the general profile.
      // Provider identity now lives only in provider_profiles/{uid}.
      if (existingIdentity == 'Service Provider') {
        await ref.update({
          'professionalIdentity': '',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      return;
    }

    await ref.set({
      'uid': user.uid,
      'displayName': _limit(displayName, 80),
      'photoUrl': _limit(photoUrl, 2000),
      'coverPhotoUrl': '',
      'bio': '',
      'location': '',
      'professionalIdentity': '',
      'isProfilePublic': true,
      'showActiveListings': true,
      'showLookingForPosts': true,
      'showServicePosts': true,
      'allowMessages': true,
      'showFollowerCounts': true,
      'phoneVerified': (user.phoneNumber ?? '').trim().isNotEmpty,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> saveProfile({
    required String displayName,
    required String bio,
    required String location,
    required String professionalIdentity,
    required String photoUrl,
    required String coverPhotoUrl,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) throw StateError('User is not signed in.');

    final cleanName = displayName.trim();
    if (cleanName.length < 2 || cleanName.length > 80) {
      throw ArgumentError('Display name must be between 2 and 80 characters.');
    }

    await user.updateDisplayName(cleanName);

    final cleanPhoto = photoUrl.trim();
    if (cleanPhoto != (user.photoURL ?? '').trim()) {
      await user.updatePhotoURL(cleanPhoto.isEmpty ? null : cleanPhoto);
    }

    final accountRef = _firestore.collection('users').doc(user.uid);
    final profileRef = _publicProfileRef(user.uid);

    await _firestore.runTransaction((transaction) async {
      final account = await transaction.get(accountRef);
      final profile = await transaction.get(profileRef);

      if (account.exists) {
        transaction.update(accountRef, {
          'displayName': cleanName,
          'photoUrl': cleanPhoto,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.set(profileRef, {
        'uid': user.uid,
        'displayName': cleanName,
        'photoUrl': _limit(cleanPhoto, 2000),
        'coverPhotoUrl': _limit(coverPhotoUrl.trim(), 2000),
        'bio': _limit(bio.trim(), 400),
        'location': _limit(location.trim(), 100),
        'professionalIdentity': _limit(professionalIdentity.trim(), 60),
        'phoneVerified': (user.phoneNumber ?? '').trim().isNotEmpty,
        if (!profile.exists) ...{
          'isProfilePublic': true,
          'showActiveListings': true,
          'showLookingForPosts': true,
          'showServicePosts': true,
          'allowMessages': true,
          'showFollowerCounts': true,
          'createdAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });

    // Keep the provider profile avatar/name in sync when provider mode exists.
    // A disabled provider profile must never prevent the main profile save.
    try {
      final providerRef = _firestore
          .collection('provider_profiles')
          .doc(user.uid);
      final provider = await providerRef.get();
      if (provider.exists) {
        await providerRef.update({
          'providerName': cleanName,
          'providerPhotoUrl': _limit(cleanPhoto, 2000),
          'phoneVerified': (user.phoneNumber ?? '').trim().isNotEmpty,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {
      // Public user profile has already been saved successfully.
    }
  }

  static Future<void> updatePrivacy({
    required bool isProfilePublic,
    required bool showActiveListings,
    required bool showLookingForPosts,
    required bool showServicePosts,
    required bool allowMessages,
    required bool showFollowerCounts,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');

    await ensureCurrentProfile();
    await _publicProfileRef(uid).update({
      'isProfilePublic': isProfilePublic,
      'showActiveListings': showActiveListings,
      'showLookingForPosts': showLookingForPosts,
      'showServicePosts': showServicePosts,
      'allowMessages': allowMessages,
      'showFollowerCounts': showFollowerCounts,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> updatePrivacySetting({
    required String key,
    required bool value,
  }) async {
    const allowed = {
      'isProfilePublic',
      'showActiveListings',
      'showLookingForPosts',
      'showServicePosts',
      'allowMessages',
      'showFollowerCounts',
    };

    final uid = _uid;
    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');
    if (!allowed.contains(key)) throw ArgumentError('Unsupported setting.');

    await ensureCurrentProfile();
    await _publicProfileRef(
      uid,
    ).update({key: value, 'updatedAt': FieldValue.serverTimestamp()});
  }

  static Future<void> updateNotificationPreferences({
    required bool messageNotifications,
    required bool serviceUpdates,
    required bool recommendations,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');

    final ref = _firestore.collection('user_preferences').doc(uid);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(ref);
      transaction.set(ref, {
        'uid': uid,
        'messageNotifications': messageNotifications,
        'serviceUpdates': serviceUpdates,
        'recommendations': recommendations,
        if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  static Future<void> updateNotificationSetting({
    required String key,
    required bool value,
  }) async {
    const allowed = {
      'messageNotifications',
      'serviceUpdates',
      'recommendations',
    };

    final uid = _uid;
    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');
    if (!allowed.contains(key)) throw ArgumentError('Unsupported setting.');

    final ref = _firestore.collection('user_preferences').doc(uid);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(ref);

      if (existing.exists) {
        transaction.update(ref, {
          key: value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      transaction.set(ref, {
        'uid': uid,
        'messageNotifications': key == 'messageNotifications' ? value : true,
        'serviceUpdates': key == 'serviceUpdates' ? value : true,
        'recommendations': key == 'recommendations' ? value : true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Future<bool> toggleFollow(String userId) async {
    final uid = _uid;
    final target = userId.trim();

    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');
    if (target.isEmpty || target == uid) {
      throw ArgumentError('Invalid profile.');
    }

    final followRef = _firestore
        .collection('profile_follows')
        .doc(_followId(uid, target));
    final targetRef = _publicProfileRef(target);

    return _firestore.runTransaction<bool>((transaction) async {
      final targetProfile = await transaction.get(targetRef);
      final existing = await transaction.get(followRef);

      if (!targetProfile.exists) {
        throw StateError('Profile was not found.');
      }

      if (existing.exists) {
        transaction.delete(followRef);
        return false;
      }

      transaction.set(followRef, {
        'followerId': uid,
        'followingId': target,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    });
  }

  static Future<void> recordProfileView(String userId) async {
    final uid = _uid;
    final target = userId.trim();

    if (uid == null || uid.isEmpty || target.isEmpty || target == uid) return;

    final ref = _firestore
        .collection('profile_views')
        .doc(target)
        .collection('viewers')
        .doc(uid);

    try {
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(ref);

        if (existing.exists) {
          transaction.update(ref, {
            'lastViewedAt': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.set(ref, {
            'profileId': target,
            'viewerId': uid,
            'firstViewedAt': FieldValue.serverTimestamp(),
            'lastViewedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (_) {
      // Analytics must never block a public profile.
    }
  }

  static Future<void> updateContentStatus({
    required String collection,
    required String documentId,
    required String status,
  }) async {
    const allowed = {
      'posts': {'active', 'paused', 'rented', 'archived'},
      'looking_for_posts': {'active', 'paused', 'fulfilled', 'archived'},
      'service_posts': {'active', 'paused', 'archived'},
    };
    const ownerFields = {
      'posts': 'ownerId',
      'looking_for_posts': 'userId',
      'service_posts': 'providerId',
    };

    final uid = _uid;
    final cleanDocumentId = documentId.trim();
    final ownerField = ownerFields[collection];

    if (collection == 'posts') {
      await PropertyRepositories.current.updateStatus(
        documentId: cleanDocumentId,
        status: status,
      );
      return;
    }

    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');
    if (!allowed.containsKey(collection) ||
        !allowed[collection]!.contains(status) ||
        ownerField == null ||
        cleanDocumentId.isEmpty) {
      throw ArgumentError('Unsupported status change.');
    }

    final ref = _firestore.collection(collection).doc(cleanDocumentId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();

      if (data == null) {
        throw StateError('Post was not found.');
      }

      if (data[ownerField]?.toString() != uid) {
        throw StateError('Only the post owner can update this status.');
      }

      transaction.update(ref, {
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Future<String> relistContent({
    required String collection,
    required String documentId,
  }) async {
    const ownerFields = {
      'posts': 'ownerId',
      'looking_for_posts': 'userId',
      'service_posts': 'providerId',
    };

    final uid = _uid;
    final ownerField = ownerFields[collection];

    if (collection == 'posts') {
      return PropertyRepositories.current.relist(documentId);
    }

    if (uid == null || uid.isEmpty) throw StateError('User is not signed in.');
    if (ownerField == null || documentId.trim().isEmpty) {
      throw ArgumentError('Unsupported post type.');
    }

    final sourceRef = _firestore.collection(collection).doc(documentId.trim());
    final newRef = _firestore.collection(collection).doc();

    await _firestore.runTransaction((transaction) async {
      final source = await transaction.get(sourceRef);
      final data = source.data();

      if (!source.exists || data == null) {
        throw StateError('Original post was not found.');
      }

      if (data[ownerField]?.toString() != uid) {
        throw StateError('Only the post owner can relist it.');
      }

      final copy = <String, dynamic>{
        ...data,
        'postId': newRef.id,
        'status': 'active',
        'saveCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'relistedFrom': source.id,
      };

      if (collection == 'posts') {
        copy
          ..['listingType'] = 'property_rent'
          ..['isAvailable'] = true
          ..['viewCount'] = 0
          ..['isFeatured'] = false
          ..['isVerified'] = false;

        final availability = data['availability'];
        if (availability is Map) {
          copy['availability'] = <String, dynamic>{
            ...Map<String, dynamic>.from(availability),
            'isUnavailable': false,
          };
        }
      } else if (collection == 'looking_for_posts') {
        copy
          ..['postType'] = 'looking_for'
          ..['views'] = 0;
      } else {
        copy
          ..remove('price')
          ..remove('priceType')
          ..['providerEmail'] = null
          ..['pricing'] = {'type': 'Free', 'price': null}
          ..['postType'] = 'service'
          ..['viewCount'] = 0
          ..['rating'] = 0
          ..['reviewCount'] = 0
          ..['verified'] = false
          ..['providerVerified'] = false
          ..['identityVerified'] = false
          ..['phoneVerified'] = false
          ..['backgroundChecked'] = false
          ..['businessVerified'] = false
          ..['licensed'] = false
          ..['topRated'] = false
          ..['completedJobs'] = 0
          ..['jobsCompleted'] = 0;
      }

      transaction.set(newRef, copy);
    });

    return newRef.id;
  }

  static String _followId(String followerId, String followingId) {
    return '$followerId--$followingId';
  }

  static String _firstText(Iterable<dynamic> values, {String fallback = ''}) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  static String _limit(String value, int maximum) {
    return value.length <= maximum ? value : value.substring(0, maximum);
  }
}
