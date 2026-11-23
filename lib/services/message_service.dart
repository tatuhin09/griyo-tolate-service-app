import 'package:cloud_firestore/cloud_firestore.dart';

import 'auth_service.dart';
import 'message_policy.dart';

class MessageService {
  MessageService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const String _conversationsCollection = 'conversations';
  static const String _messagesSubCollection = 'messages';

  static String? get _uid {
    final value = AuthService.uid?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection(_conversationsCollection);

  // ============================================================
  // CREATE OR GET CONVERSATION
  // ============================================================

  static Future<String> createOrGetConversation({
    required String otherUserId,
    String? postId,
    String? postTitle,
    String? postImage,
    String? postLocation,
    String? postPrice,
    String type = 'property',
  }) async {
    final uid = _uid;

    if (uid == null) {
      throw Exception('User is not signed in.');
    }

    final recipient = otherUserId.trim();
    if (recipient.isEmpty) {
      throw Exception('Invalid recipient.');
    }
    if (uid == recipient) {
      throw Exception('You cannot message yourself.');
    }

    final cleanPostId = _boundedNullable(postId, 320);
    final cleanType = MessagePolicy.normalizedType(type);
    final conversationId = MessagePolicy.conversationDocumentId(
      firstUserId: uid,
      secondUserId: recipient,
      postId: cleanPostId,
      type: cleanType,
    );
    final conversationRef = _conversations.doc(conversationId);

    // New Step 3A conversations use a deterministic id. This closes the
    // duplicate-conversation race when two clients create the same thread at
    // nearly the same time.
    final deterministic = await conversationRef.get();
    if (deterministic.exists) {
      final data = deterministic.data() ?? const <String, dynamic>{};
      if (!MessagePolicy.isParticipant(data, uid) ||
          !MessagePolicy.isParticipant(data, recipient)) {
        throw Exception('Conversation identity conflict.');
      }
      await _restoreForUser(conversationRef, uid);
      return conversationRef.id;
    }

    // Backward compatibility: reuse older auto-id conversations created
    // before deterministic ids were introduced.
    final existing = await _conversations
        .where('participants', arrayContains: uid)
        .get();

    for (final doc in existing.docs) {
      final data = doc.data();
      if (!MessagePolicy.isParticipant(data, recipient)) continue;

      final existingPostId = data['postId']?.toString().trim();
      if (existingPostId != null && existingPostId.length > 320) {
        continue;
      }
      final rawExistingType = (data['type'] ?? 'property')
          .toString()
          .trim()
          .toLowerCase();
      if (rawExistingType.length > MessagePolicy.maxTypeLength) {
        continue;
      }
      final existingType = rawExistingType.isEmpty
          ? 'property'
          : rawExistingType;
      final sameContext =
          existingType == cleanType &&
          (existingPostId?.isNotEmpty == true ? existingPostId : null) ==
              cleanPostId;

      if (!sameContext) continue;

      await doc.reference.update({'hiddenFor.$uid': FieldValue.delete()});
      return doc.id;
    }

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(conversationRef);

      if (snapshot.exists) {
        final data = snapshot.data() ?? const <String, dynamic>{};
        if (!MessagePolicy.isParticipant(data, uid) ||
            !MessagePolicy.isParticipant(data, recipient)) {
          throw Exception('Conversation identity conflict.');
        }
        transaction.update(conversationRef, {
          'hiddenFor.$uid': FieldValue.delete(),
        });
        return;
      }

      transaction.set(conversationRef, {
        'conversationKey': conversationId,
        'participants': <String>[uid, recipient],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageType': 'text',
        'lastMessageSenderId': '',
        'postId': cleanPostId,
        'postTitle': _boundedNullable(postTitle, 180),
        'postImage': _boundedNullable(postImage, 2000),
        'postLocation': _boundedNullable(postLocation, 240),
        'postPrice': _boundedNullable(postPrice, 80),
        'type': cleanType,
        'unreadCount': <String, dynamic>{uid: 0, recipient: 0},
        'blockedBy': <String, dynamic>{},
        'hiddenFor': <String, dynamic>{},
      });
    });

    return conversationRef.id;
  }

  // ============================================================
  // BACKWARD COMPATIBILITY
  // ============================================================

  static Future<String> createConversation({
    required String otherUserId,
    String? postId,
    String? postTitle,
    String? postImage,
    String? postLocation,
    String? postPrice,
    String type = 'property',
  }) {
    return createOrGetConversation(
      otherUserId: otherUserId,
      postId: postId,
      postTitle: postTitle,
      postImage: postImage,
      postLocation: postLocation,
      postPrice: postPrice,
      type: type,
    );
  }

  // ============================================================
  // CONVERSATIONS STREAM
  // ============================================================

  static Stream<QuerySnapshot<Map<String, dynamic>>> conversationsStream() {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _conversations.where('participants', arrayContains: uid).snapshots();
  }

  static Stream<int> unreadConversations() {
    final uid = _uid;
    return conversationsStream()
        .map(
          (snapshot) => snapshot.docs.where((doc) {
            final data = doc.data();
            return uid != null &&
                !MessagePolicy.isHiddenFor(data, uid) &&
                MessagePolicy.unreadCount(data, uid) > 0;
          }).length,
        )
        .distinct();
  }

  static bool isHiddenForCurrentUser(Map<String, dynamic> data) {
    final uid = _uid;
    return uid != null && MessagePolicy.isHiddenFor(data, uid);
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> conversationStream(
    String conversationId,
  ) => _conversations.doc(conversationId).snapshots();

  static Future<Map<String, dynamic>?> openConversation(
    String conversationId,
  ) async {
    final uid = _uid;
    if (uid == null || conversationId.isEmpty || conversationId.contains('/')) {
      return null;
    }
    final data = (await _conversations.doc(conversationId).get()).data();
    return data != null && _uid == uid && MessagePolicy.isParticipant(data, uid)
        ? data
        : null;
  }

  static DocumentReference<Map<String, dynamic>> _block(
    String owner,
    String peer,
  ) => _firestore
      .collection('users')
      .doc(owner)
      .collection('chat_blocks')
      .doc(peer);

  static Stream<bool> blockStream(String owner, String peer) => _block(
    owner,
    peer,
  ).snapshots().map((snapshot) => snapshot.exists).distinct();

  // ============================================================
  // MESSAGES STREAM
  // ============================================================

  static Stream<QuerySnapshot<Map<String, dynamic>>> messagesStream(
    String conversationId,
  ) {
    return _conversations
        .doc(conversationId)
        .collection(_messagesSubCollection)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // ============================================================
  // SEND TEXT MESSAGE
  // ============================================================

  static Future<void> sendMessage({
    required String conversationId,
    required String text,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('User is not signed in.');

    final cleanConversationId = conversationId.trim();
    if (cleanConversationId.isEmpty) {
      throw Exception('Conversation not found.');
    }

    final cleanText = MessagePolicy.cleanMessageText(text);
    if (cleanText.isEmpty) return;

    final conversationRef = _conversations.doc(cleanConversationId);
    final conversation = await conversationRef.get();
    if (!conversation.exists) throw Exception('Conversation not found.');

    final data = conversation.data() ?? const <String, dynamic>{};
    if (!MessagePolicy.isParticipant(data, uid)) {
      throw Exception('You are not part of this conversation.');
    }

    final otherUserId = MessagePolicy.counterpartId(data, uid);
    if (otherUserId == null || otherUserId.isEmpty) {
      throw Exception('Conversation participant is unavailable.');
    }

    final blockedBy = data['blockedBy'];
    if (blockedBy is Map && blockedBy[uid] == true) {
      throw Exception('You blocked this conversation.');
    }
    if (blockedBy is Map && blockedBy[otherUserId] == true) {
      throw Exception('Messaging is unavailable for this conversation.');
    }

    final batch = _firestore.batch();
    final messageRef = conversationRef.collection(_messagesSubCollection).doc();

    batch.set(messageRef, {
      'senderId': uid,
      'text': cleanText,
      'type': 'text',
      'createdAt': FieldValue.serverTimestamp(),
      'isRead': false,
    });

    batch.update(conversationRef, {
      'lastMessageId': messageRef.id,
      'lastMessage': cleanText,
      'lastMessageType': 'text',
      'lastMessageSenderId': uid,
      'updatedAt': FieldValue.serverTimestamp(),
      'unreadCount.$otherUserId': FieldValue.increment(1),
      // A new message makes a previously hidden thread visible again to both
      // participants, matching common messaging-app behavior.
      'hiddenFor.$uid': FieldValue.delete(),
      'hiddenFor.$otherUserId': FieldValue.delete(),
    });

    await batch.commit();
  }

  // ============================================================
  // MARK AS READ
  // ============================================================

  static Future<void> markConversationAsRead(
    String conversationId, {
    required String throughMessageId,
    required Timestamp throughDate,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    final ref = _conversations.doc(conversationId);
    final other = await _firestore.runTransaction<String?>((transaction) async {
      final data = (await transaction.get(ref)).data();
      if (data == null || _uid != uid) return null;
      final peer = MessagePolicy.counterpartId(data, uid);
      final lastId = data['lastMessageId'];
      if (peer == null || (lastId is String && lastId != throughMessageId)) {
        return null;
      }
      if (MessagePolicy.unreadCount(data, uid) == 0) return null;
      transaction.update(ref, {'unreadCount.$uid': 0});
      return peer;
    });
    if (other == null || _uid != uid) return;

    final unread = await ref
        .collection(_messagesSubCollection)
        .where('isRead', isEqualTo: false)
        .where('senderId', isEqualTo: other)
        .get();
    final viewed = unread.docs.where((doc) {
      final date = doc.data()['createdAt'];
      return date is Timestamp && date.compareTo(throughDate) <= 0;
    }).toList();
    for (var start = 0; start < viewed.length && _uid == uid; start += 400) {
      final batch = _firestore.batch();
      for (final doc in viewed.skip(start).take(400)) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
    }
  }

  // ============================================================
  // DELETE MESSAGE
  // ============================================================

  static Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('User is not signed in.');

    final ref = _conversations
        .doc(conversationId.trim())
        .collection(_messagesSubCollection)
        .doc(messageId.trim());
    final snapshot = await ref.get();
    if (!snapshot.exists) return;

    final data = snapshot.data() ?? const <String, dynamic>{};
    if (data['senderId'] != uid) {
      throw Exception('You can only delete your own messages.');
    }
    await ref.delete();
  }

  // ============================================================
  // HIDE CONVERSATION FOR CURRENT USER
  // ============================================================

  static Future<void> deleteConversation(String conversationId) async {
    final uid = _uid;
    if (uid == null) throw Exception('User is not signed in.');

    final conversationRef = _conversations.doc(conversationId.trim());
    await _firestore.runTransaction((transaction) async {
      final conversation = await transaction.get(conversationRef);
      final data = conversation.data();
      if (data == null) return;

      if (!MessagePolicy.isParticipant(data, uid)) {
        throw Exception('You cannot delete this conversation.');
      }

      // Never delete the shared conversation document here: that would remove
      // it for the other participant and leave messages as orphaned docs.
      transaction.update(conversationRef, {
        'hiddenFor.$uid': true,
        'hiddenAt.$uid': FieldValue.serverTimestamp(),
        'unreadCount.$uid': 0,
      });
    });
  }

  // ============================================================
  // BLOCK USER
  // ============================================================

  static Future<void> blockUser({
    required String conversationId,
    required String userId,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('User is not signed in.');

    final target = userId.trim();
    if (target.isEmpty || target == uid) throw Exception('Invalid user.');

    final ref = _conversations.doc(conversationId.trim());
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null) throw Exception('Conversation not found.');

      final counterpart = MessagePolicy.counterpartId(data, uid);
      if (counterpart == null || counterpart != target) {
        throw Exception('You cannot block this user from this conversation.');
      }

      transaction.set(_block(uid, target), {
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ============================================================
  // UNBLOCK USER
  // ============================================================

  static Future<void> unblockUser({required String conversationId}) async {
    final uid = _uid;
    if (uid == null) return;

    final ref = _conversations.doc(conversationId.trim());
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (data == null || !MessagePolicy.isParticipant(data, uid)) {
        throw Exception('You cannot update this conversation.');
      }

      final peer = MessagePolicy.counterpartId(data, uid);
      if (peer == null) return;
      transaction.delete(_block(uid, peer));
      if (isBlocked(data)) {
        transaction.update(ref, {
          'blockedBy.$uid': FieldValue.delete(),
          'blockedAt.$uid': FieldValue.delete(),
        });
      }
    });
  }

  // ============================================================
  // CHECK BLOCK
  // ============================================================

  static bool isBlocked(Map<String, dynamic> data) {
    final uid = _uid;
    if (uid == null) return false;

    final blockedBy = data['blockedBy'];
    return blockedBy is Map && blockedBy[uid] == true;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  static Future<void> _restoreForUser(
    DocumentReference<Map<String, dynamic>> ref,
    String uid,
  ) {
    return ref.update({'hiddenFor.$uid': FieldValue.delete()});
  }

  static String? _boundedNullable(String? value, int maxLength) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (clean.length > maxLength) {
      throw ArgumentError('Conversation metadata is too long.');
    }
    return clean;
  }
}
