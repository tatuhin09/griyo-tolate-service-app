import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_service.dart';
import '../backend/backend_bootstrap.dart';
import '../backend/native_supabase_auth.dart';
import '../backend/supabase_profile_bridge.dart';
import 'property_record.dart';
import 'property_repository.dart';
import 'supabase_property_mapper.dart';

class SupabasePropertyRepository implements PropertyRepository {
  static const table = 'property_listings';

  static String draftId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  static Future<String> profileId() async {
    if (NativeSupabaseAuth.enabled) {
      return (await NativeSupabaseAuth.loadProfile())['id'] as String;
    }
    final user = AuthService.currentUser;
    if (user == null) throw StateError('Sign in to continue.');
    final result = await SupabaseProfileBridge.ensureForFirebaseUser(user);
    if (AuthService.uid != user.uid || result.profileId == null) {
      throw StateError(
        'Could not connect your Griyo profile. Please try again.',
      );
    }
    return result.profileId!;
  }

  static SupabaseQueryBuilder get _rows => BackendBootstrap.client.from(table);

  @override
  Stream<List<PropertyRecord>> watchAll({
    int? limit,
    bool newestFirst = false,
  }) async* {
    await profileId();
    var stream = _rows
        .stream(primaryKey: ['id'])
        .eq('status', 'active')
        .order('created_at', ascending: !newestFirst);
    if (limit != null) stream = stream.limit(limit);
    yield* stream.map(_records);
  }

  @override
  Stream<List<PropertyRecord>> watchByOwner(String firebaseOwnerUid) async* {
    final uid = firebaseOwnerUid.trim();
    if (uid.isEmpty) {
      yield [];
      return;
    }
    await profileId();
    yield* _rows
        .stream(primaryKey: ['id'])
        .eq(
          NativeSupabaseAuth.enabled
              ? 'owner_profile_id'
              : 'firebase_owner_uid',
          uid,
        )
        .order('created_at', ascending: false)
        .map(_records);
  }

  @override
  Future<List<PropertyRecord>> fetchAll({int? limit}) async {
    await profileId();
    final query = _rows
        .select()
        .eq('status', 'active')
        .order('created_at', ascending: false);
    if (limit != null) return _records(await query.limit(limit));
    final all = <PropertyRecord>[];
    const pageSize = 500;
    int start = 0;
    while (true) {
      final page = await query.range(start, start + pageSize - 1);
      all.addAll(_records(page));
      if (page.length < pageSize) return all;
      start += pageSize;
    }
  }

  @override
  Future<PropertyRecord?> fetchById(String documentId) async {
    await profileId();
    final id = documentId.trim();
    if (id.isEmpty) return null;
    Map<String, dynamic>? row;
    if (_isUuid(id)) {
      row = await _rows.select().eq('id', id).maybeSingle();
    }
    row ??= await _rows.select().eq('firebase_document_id', id).maybeSingle();
    return row == null ? null : SupabasePropertyMapper.fromRow(row);
  }

  @override
  Future<String> create(Map<String, dynamic> data, {String? draftId}) async {
    final uid = AuthService.uid;
    final owner = await profileId();
    if (uid == null || data['ownerId'] != uid) {
      throw StateError('Only the owner can publish this listing.');
    }
    final id = draftId ?? SupabasePropertyRepository.draftId();
    if (!_isUuid(id)) throw ArgumentError('Invalid listing draft.');
    try {
      await _rows.insert({
        ...SupabasePropertyMapper.editableColumns(data),
        'id': id,
        'owner_profile_id': owner,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      final existing = await _rows
          .select('owner_profile_id')
          .eq('id', id)
          .maybeSingle();
      if (existing?['owner_profile_id'] != owner) rethrow;
    }
    return id;
  }

  @override
  Future<void> updateListing(
    PropertyRecord original,
    Map<String, dynamic> changes,
  ) async {
    final owner = await profileId();
    final updated = await _rows
        .update(SupabasePropertyMapper.editableColumns(changes))
        .eq('id', original.id)
        .eq('owner_profile_id', owner)
        .eq('updated_at', original.data['updatedAt'] as String)
        .select('id')
        .maybeSingle();
    if (updated == null) throw const ListingEditConflict();
  }

  @override
  Future<void> updateStatus({
    required String documentId,
    required String status,
  }) async {
    if (!const {'active', 'paused', 'rented', 'archived'}.contains(status)) {
      throw ArgumentError('Unsupported status change.');
    }
    final owner = await profileId();
    final result = await _rows
        .update({'status': status})
        .eq('id', documentId)
        .eq('owner_profile_id', owner)
        .select('id')
        .maybeSingle();
    if (result == null) throw StateError('Listing is unavailable.');
  }

  Future<void> confirmAvailability(String documentId) async {
    final owner = await profileId();
    final result = await _rows
        .update({'status': 'active'})
        .eq('id', documentId)
        .eq('owner_profile_id', owner)
        .eq('status', 'active')
        .select('id')
        .maybeSingle();
    if (result == null) throw StateError('Listing is no longer active.');
  }

  @override
  Future<String> relist(String documentId) async {
    await profileId();
    return await BackendBootstrap.client.rpc<String>(
      'relist_property',
      params: {'source_property_id': documentId},
    );
  }

  static List<PropertyRecord> _records(List<Map<String, dynamic>> rows) =>
      rows.map(SupabasePropertyMapper.fromRow).toList(growable: false);
}
