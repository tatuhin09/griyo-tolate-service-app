import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/backend_bootstrap.dart';
import '../core/property/supabase_property_repository.dart';

typedef RentalRow = Map<String, dynamic>;

class GriyoInbox {
  const GriyoInbox(this.rows, this.counts);
  final List<RentalRow> rows;
  final Map<String, dynamic> counts;

  int get total => counts['notifications'] as int;
  int get unread => counts['unread_notifications'] as int;
  int get messages => counts['messages'] as int;
  int get unreadMessages => counts['unread_messages'] as int;
}

class SupabaseRentalRequests {
  static SupabaseQueryBuilder get _requests =>
      BackendBootstrap.client.from('looking_for_requests');

  static SupabaseQueryBuilder get _alerts =>
      BackendBootstrap.client.from('rental_match_alerts');

  static Stream<List<RentalRow>> watch({String? owner}) {
    final stream = _requests.stream(primaryKey: ['id']);
    return (owner != null
            ? stream.eq('owner_profile_id', owner)
            : stream.eq('status', 'active'))
        .order('created_at', ascending: false);
  }

  static Future<RentalRow?> fetch(String id) async {
    final row = await _requests.select().eq('id', id).maybeSingle();
    if (row == null) return null;
    final profile = await BackendBootstrap.client
        .from('profiles')
        .select('display_name,photo_url')
        .eq('id', row['owner_profile_id'] as String)
        .maybeSingle();
    return {
      ...toDetails(row),
      if (profile != null) 'userName': profile['display_name'],
      if (profile != null) 'userPhotoUrl': profile['photo_url'],
    };
  }

  static RentalRow toDetails(RentalRow row) => {
    'postId': row['id'],
    'postType': 'looking_for',
    'userId': row['owner_profile_id'],
    'title': row['title'],
    'description': row['description'],
    'propertyType': row['property_type'],
    'location': row['preferred_area'],
    'minBudget': row['min_budget'],
    'maxBudget': row['max_budget'],
    'bedrooms': row['bedrooms'],
    'furnishing': row['furnishing'],
    'preferredTenant': row['preferred_tenant'],
    'moveIn': row['move_in'],
    'features': row['features'],
    'contact': {
      'phone': row['contact_phone'],
      'methods': [
        if (row['contact_phone'] != null) 'Call',
        if (row['chat_enabled'] == true) 'Griyo Chat',
      ],
    },
    'status': row['status'],
    'createdAt': row['created_at'],
  };

  static Future<void> create(String id, RentalRow data) async {
    final owner = await SupabasePropertyRepository.profileId();
    final area = data['matchLocation'] as Map?;
    final contact = data['contact'] as Map;
    try {
      await _requests.insert({
        'id': id,
        'owner_profile_id': owner,
        'title': data['title'],
        'description': data['description'],
        'property_type': data['propertyType'],
        'preferred_area': data['location'],
        'match_lat_e2': area?['latE2'],
        'match_lng_e2': area?['lngE2'],
        'min_budget': data['minBudget'],
        'max_budget': data['maxBudget'],
        'bedrooms': data['bedrooms'],
        'furnishing': data['furnishing'],
        'preferred_tenant': data['preferredTenant'],
        'move_in': data['moveIn'],
        'features': data['features'],
        'contact_phone': (contact['phone'] as String?)?.isNotEmpty == true
            ? contact['phone']
            : null,
        'chat_enabled': (contact['methods'] as List).contains('Griyo Chat'),
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      final prior = await _requests
          .select('id')
          .eq('id', id)
          .eq('owner_profile_id', owner)
          .maybeSingle();
      if (prior == null) rethrow;
    }
  }

  static Future<void> setOpen(String id, {required bool open}) async {
    final owner = await SupabasePropertyRepository.profileId();
    final row = await _requests
        .update({'status': open ? 'active' : 'closed'})
        .eq('id', id)
        .eq('owner_profile_id', owner)
        .select('id')
        .maybeSingle();
    if (row == null) throw StateError('Request unavailable');
  }

  static Stream<GriyoInbox> alerts(String recipient) {
    final client = BackendBootstrap.client;
    final sources = [
      _alerts
          .stream(primaryKey: ['id'])
          .eq('recipient_profile_id', recipient)
          .order('created_at', ascending: false),
      client
          .from('service_alerts')
          .stream(primaryKey: ['id'])
          .eq('recipient_profile_id', recipient)
          .order('created_at', ascending: false),
      client
          .from('chat_messages')
          .stream(primaryKey: ['id'])
          .eq('recipient_id', recipient)
          .order('created_at', ascending: false),
    ];
    return Stream.multi((controller) {
      final snapshots = <int, List<RentalRow>>{};
      var revision = 0;
      var cancelled = false;

      Future<void> publish() async {
        if (snapshots.length != sources.length) return;
        final current = ++revision;
        try {
          final counts = await client.rpc<Map<String, dynamic>>(
            'griyo_inbox_counts',
          );
          if (cancelled || current != revision) return;
          final rows =
              [
                ...snapshots[0]!.where((row) => row['retired_at'] == null),
                ...snapshots[1]!,
                for (final row in snapshots[2]!)
                  {
                    'id': row['id'],
                    'kind': 'chat_message',
                    'thread_id': row['thread_id'],
                    'created_at': row['created_at'],
                    'read_at': row['read_at'],
                  },
              ]..sort(
                (a, b) => DateTime.parse(
                  b['created_at'] as String,
                ).compareTo(DateTime.parse(a['created_at'] as String)),
              );
          controller.add(GriyoInbox(rows, counts));
        } catch (error, stack) {
          if (!cancelled && current == revision) {
            controller.addError(error, stack);
          }
        }
      }

      final subscriptions = [
        for (final (index, source) in sources.indexed)
          source.listen((rows) {
            snapshots[index] = rows;
            publish();
          }, onError: controller.addError),
      ];
      controller.onCancel = () async {
        cancelled = true;
        await Future.wait(subscriptions.map((sub) => sub.cancel()));
      };
    });
  }

  static Future<RentalRow?> pushAlert({
    required String source,
    required String id,
    required String recipient,
  }) async {
    if (source == 'announcement') {
      final row = await BackendBootstrap.client
          .from('griyo_announcements')
          .select()
          .eq('id', id)
          .maybeSingle();
      return row == null ? null : {...row, 'kind': 'announcement'};
    }
    final client = BackendBootstrap.client;
    return switch (source) {
      'chat' =>
        client
            .from('chat_messages')
            .select('id,thread_id')
            .eq('id', id)
            .eq('recipient_id', recipient)
            .maybeSingle(),
      'service' =>
        client
            .from('service_alerts')
            .select()
            .eq('id', id)
            .eq('recipient_profile_id', recipient)
            .maybeSingle(),
      'rental' =>
        _alerts
            .select()
            .eq('id', id)
            .eq('recipient_profile_id', recipient)
            .isFilter('retired_at', null)
            .maybeSingle(),
      _ => null,
    };
  }

  static Future<void> markRead(String id, {bool service = false}) async {
    final recipient = await SupabasePropertyRepository.profileId();
    final table = service
        ? BackendBootstrap.client.from('service_alerts')
        : _alerts;
    await table
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('recipient_profile_id', recipient)
        .isFilter('read_at', null);
  }
}
