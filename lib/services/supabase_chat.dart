import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../core/backend/backend_bootstrap.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/property/supabase_property_repository.dart';

typedef ChatRow = Map<String, dynamic>;
typedef ChatAccess = ({bool canSend, bool blockedByMe});

class SupabaseChat {
  static String get me => NativeSupabaseAuth.profileId!;
  static SupabaseClient get _client => BackendBootstrap.client;
  static const pageSize = 60;

  static bool bookingAllowsChat(Object? status) => const {
    'accepted',
    'scheduled',
    'in_progress',
    'completion_pending',
    'completed',
  }.contains(status);

  static Future<String> open(String kind, String source) => _client.rpc<String>(
    'open_griyo_chat',
    params: {'chat_kind': kind, 'source': source},
  );

  static Future<ChatAccess> access(String thread) async {
    final info = await _client.rpc<ChatRow>(
      'griyo_chat_access',
      params: {'thread': thread},
    );
    return (
      canSend: info['can_send'] == true,
      blockedByMe: info['blocked_by_me'] == true,
    );
  }

  static Future<void> block(String thread) async {
    await _client.rpc('block_griyo_chat_contact', params: {'thread': thread});
  }

  static Future<void> unblock(String profile) async {
    await _client.rpc(
      'unblock_griyo_chat_contact',
      params: {'profile_key': profile},
    );
  }

  static Future<List<ChatRow>> blockedContacts() async {
    final contacts = <ChatRow>[];
    while (true) {
      final page = await _client.rpc<List<dynamic>>(
        'griyo_blocked_chat_contacts',
        params: {'page_offset': contacts.length},
      );
      contacts.addAll(page.cast<ChatRow>());
      if (page.length < 40) return contacts;
    }
  }

  static Stream<List<ChatRow>> threads() => _client
      .from('chat_threads')
      .stream(primaryKey: ['id'])
      .order('updated_at', ascending: false);

  static Future<ChatRow?> thread(String id) =>
      _client.from('chat_threads').select().eq('id', id).maybeSingle();

  static Stream<List<ChatRow>> messages(String thread) => _client
      .from('chat_messages')
      .stream(primaryKey: ['id'])
      .eq('thread_id', thread)
      .order('sequence', ascending: false)
      .limit(pageSize);

  static Future<List<ChatRow>> olderMessages(String thread, int before) =>
      _client
          .from('chat_messages')
          .select()
          .eq('thread_id', thread)
          .lt('sequence', before)
          .order('sequence', ascending: false)
          .limit(pageSize);

  static String draftId() => SupabasePropertyRepository.draftId();

  static Future<void> send(String thread, String id, String body) async {
    await _client.rpc(
      'send_griyo_message',
      params: {'thread': thread, 'message_id': id, 'message_text': body},
    );
  }

  static Future<void> readThrough(String thread, String message) async {
    await _client.rpc(
      'read_griyo_messages',
      params: {'thread': thread, 'through_message': message},
    );
  }
}
