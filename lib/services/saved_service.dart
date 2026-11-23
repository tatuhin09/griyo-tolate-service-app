import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/backend/backend_bootstrap.dart';
import '../core/property/firebase_property_mapper.dart';
import '../core/property/property_record.dart';
import '../core/property/property_repositories.dart';
import '../core/property/supabase_property_mapper.dart';
import '../core/property/supabase_property_repository.dart';
import 'auth_service.dart';

class SavedService {
  SavedService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> _savedCollection(
    String uid,
  ) {
    return _firestore.collection('users').doc(uid).collection('saved');
  }

  static Future<String?> _getUid() async {
    return AuthService.uid;
  }

  static SupabaseQueryBuilder get _supabaseSaved =>
      BackendBootstrap.client.from('saved_properties');

  static String? _listProfile;
  static SupabaseStreamBuilder? _listStream;

  static SupabaseStreamBuilder _savedRows(String profile) {
    if (_listProfile != profile || _listStream == null) {
      _listProfile = profile;
      _listStream = _supabaseSaved
          .stream(primaryKey: ['profile_id', 'property_id'])
          .eq('profile_id', profile)
          .order('created_at', ascending: false);
    }
    return _listStream!;
  }

  static Stream<bool> isSavedStream(String postId) async* {
    final uid = await _getUid();

    if (uid == null) {
      yield false;
      return;
    }

    if (PropertyRepositories.usesSupabase) {
      final profile = await SupabasePropertyRepository.profileId();
      yield* _savedRows(profile)
          .map((rows) => rows.any((row) => row['property_id'] == postId))
          .distinct();
      return;
    }

    yield* _savedCollection(
      uid,
    ).doc(postId).snapshots().map((snapshot) => snapshot.exists);
  }

  static Future<bool> isSaved(String postId) async {
    final uid = await _getUid();

    if (uid == null) return false;
    if (PropertyRepositories.usesSupabase) {
      final profile = await SupabasePropertyRepository.profileId();
      return await _supabaseSaved
              .select('property_id')
              .eq('profile_id', profile)
              .eq('property_id', postId)
              .maybeSingle() !=
          null;
    }

    final snapshot = await _savedCollection(uid).doc(postId).get();

    return snapshot.exists;
  }

  static Future<bool> toggleSaved({
    required String postId,
    required Map<String, dynamic> postData,
  }) async {
    final uid = await _getUid();

    if (uid == null) {
      throw Exception('USER_NOT_AUTHENTICATED');
    }

    if (PropertyRepositories.usesSupabase) {
      final profile = await SupabasePropertyRepository.profileId();
      final removed = await _supabaseSaved
          .delete()
          .eq('profile_id', profile)
          .eq('property_id', postId)
          .select('property_id');
      if (removed.isNotEmpty) return false;
      await _supabaseSaved.upsert({
        'profile_id': profile,
        'property_id': postId,
      }, ignoreDuplicates: true);
      return true;
    }

    final ref = _savedCollection(uid).doc(postId);

    final existing = await ref.get();

    if (existing.exists) {
      await ref.delete();
      return false;
    }

    await ref.set({
      'postId': postId,
      'title': postData['title'],
      'location': postData['location'],
      'price': postData['price'],
      'category': postData['category'],
      'imageUrls': postData['imageUrls'] ?? [],
      'ownerId': postData['ownerId'],
      'ownerName': postData['ownerName'],
      'savedAt': FieldValue.serverTimestamp(),
    });

    return true;
  }

  static Stream<List<PropertyRecord>> savedStream() async* {
    final uid = await _getUid();
    if (uid == null) {
      yield [];
      return;
    }
    if (PropertyRepositories.usesSupabase) {
      final profile = await SupabasePropertyRepository.profileId();
      yield* _savedRows(profile).asyncMap(_loadSavedListings);
      return;
    }

    yield* _savedCollection(uid)
        .orderBy('savedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => PropertyRecord(
                  id: doc.id,
                  data: FirebasePropertyMapper.normalizeDocument(doc.data()),
                ),
              )
              .toList(growable: false),
        );
  }

  static Future<List<PropertyRecord>> _loadSavedListings(
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = rows
        .map((row) => row['property_id'])
        .whereType<String>()
        .toList();
    final listings = BackendBootstrap.client.from(
      SupabasePropertyRepository.table,
    );
    final records = <String, PropertyRecord>{};
    for (var start = 0; start < ids.length; start += 100) {
      final batch = ids.skip(start).take(100).toList();
      final properties = await listings.select().inFilter('id', batch);
      for (final row in properties) {
        final record = SupabasePropertyMapper.fromRow(row);
        if (record.data['status'] == 'active') records[record.id] = record;
      }
    }
    return [for (final id in ids) ?records[id]];
  }

  static Future<void> removeSaved(String postId) async {
    final uid = await _getUid();

    if (uid == null) return;

    if (PropertyRepositories.usesSupabase) {
      final profile = await SupabasePropertyRepository.profileId();
      await _supabaseSaved
          .delete()
          .eq('profile_id', profile)
          .eq('property_id', postId);
      return;
    }
    await _savedCollection(uid).doc(postId).delete();
  }
}
