import 'dart:convert';

class MessagePolicy {
  MessagePolicy._();

  static const int maxMessageLength = 2000;
  static const int maxContextLength = 320;
  static const int maxTypeLength = 48;

  static String conversationDocumentId({
    required String firstUserId,
    required String secondUserId,
    String? postId,
    String type = 'property',
  }) {
    final first = _requiredId(firstUserId, label: 'first user');
    final second = _requiredId(secondUserId, label: 'second user');

    if (first == second) {
      throw ArgumentError('Conversation participants must be different.');
    }

    final users = <String>[first, second]..sort();
    final context = _bounded(postId?.trim() ?? '', maxContextLength);
    final cleanType = normalizedType(type);
    final payload = jsonEncode(<String>[
      users[0],
      users[1],
      context,
      cleanType,
    ]);
    final encoded = base64Url.encode(utf8.encode(payload)).replaceAll('=', '');

    // Firestore document IDs may be up to 1500 bytes. With the input limits
    // above this remains comfortably below that boundary.
    return 'c_$encoded';
  }

  static String normalizedType(String value) {
    final clean = value.trim().toLowerCase();
    final result = clean.isEmpty ? 'property' : clean;
    return _bounded(result, maxTypeLength);
  }

  static String cleanMessageText(String value) {
    final clean = value.trim();
    if (clean.length > maxMessageLength) {
      throw ArgumentError(
        'Message cannot be longer than $maxMessageLength characters.',
      );
    }
    return clean;
  }

  static bool isParticipant(Map<String, dynamic> data, String uid) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) return false;

    final participants = data['participants'];
    return participants is Iterable &&
        participants.any((value) => value.toString() == cleanUid);
  }

  static String? counterpartId(Map<String, dynamic> data, String uid) {
    final cleanUid = uid.trim();
    if (!isParticipant(data, cleanUid)) return null;

    final participants = data['participants'];
    if (participants is! Iterable) return null;

    for (final value in participants) {
      final id = value.toString().trim();
      if (id.isNotEmpty && id != cleanUid) return id;
    }
    return null;
  }

  static bool isHiddenFor(Map<String, dynamic> data, String uid) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) return false;

    final hidden = data['hiddenFor'];
    return hidden is Map && hidden[cleanUid] == true;
  }

  static int unreadCount(Map<String, dynamic> chat, String? uid) {
    final counts = chat['unreadCount'];
    if (uid == null || counts is! Map) return 0;
    final value = counts[uid];
    if (value is num && value.isFinite) return value.toInt().clamp(0, 999);
    return (int.tryParse(value?.toString() ?? '') ?? 0).clamp(0, 999);
  }

  static String _requiredId(String value, {required String label}) {
    final clean = value.trim();
    if (clean.isEmpty) {
      throw ArgumentError('$label is required.');
    }
    return _bounded(clean, 200);
  }

  static String _bounded(String value, int maxLength) {
    if (value.length > maxLength) {
      throw ArgumentError('Conversation metadata is too long.');
    }
    return value;
  }
}
