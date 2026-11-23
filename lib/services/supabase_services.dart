import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/backend_bootstrap.dart';
import '../core/backend/native_supabase_auth.dart';
import '../core/property/supabase_property_repository.dart';
import '../data/service_data.dart';
import 'griyo_managed_content.dart';

typedef ServiceRow = Map<String, dynamic>;

class SupabaseServices {
  static SupabaseClient get _client => BackendBootstrap.client;
  static String get me => NativeSupabaseAuth.profileId!;
  static List<String> get categories =>
      GriyoManagedContent.categories
          ?.where((row) => row['enabled'] == true)
          .map((row) => row['id'] as String)
          .toList(growable: false) ??
      ServiceData.allServices
          .where((service) => service.id != 'more')
          .map((service) => service.id)
          .toSet()
          .toList(growable: false);

  static String? managedCategoryLabel(String id, String language) =>
      GriyoManagedContent.categories
              ?.where((row) => row['id'] == id)
              .firstOrNull?[language == 'bn' ? 'label_bn' : 'label_en']
          as String?;

  static Future<void> submitProviderDocument(
    Uint8List bytes,
    String mime,
  ) async {
    final extension = switch (mime) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => throw ArgumentError('Unsupported file type.'),
    };
    if (bytes.isEmpty || bytes.length > 8388608) {
      throw ArgumentError('Document exceeds size limit.');
    }
    final path = '$me/${SupabasePropertyRepository.draftId()}.$extension';
    await _client.storage
        .from('griyo-provider-documents')
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    await _client.rpc(
      'submit_griyo_provider_document',
      params: {'document_path': path},
    );
  }

  static String categoryLabel(String id) =>
      ServiceData.allServices
          .where((service) => service.id == id)
          .firstOrNull
          ?.title ??
      id;

  static Map<String, int?> pointParams(LatLng? point) => {
    'near_lat': point == null ? null : (point.latitude * 100).round(),
    'near_lng': point == null ? null : (point.longitude * 100).round(),
  };

  static Future<List<ServiceRow>> providers({
    LatLng? nearby,
    String? category,
  }) => _client
      .rpc<List<dynamic>>(
        'find_service_providers',
        params: {...pointParams(nearby), 'category_filter': category},
      )
      .then(_rows);

  static Future<List<ServiceRow>> leaderboard({
    required String scope,
    String? city,
    String? area,
    LatLng? nearby,
  }) => _client
      .rpc<List<dynamic>>(
        'service_leaderboard',
        params: {
          'rank_scope': scope,
          'scope_city': city,
          'scope_area': area,
          ...pointParams(nearby),
        },
      )
      .then(_rows);

  static Stream<List<ServiceRow>> watchOwnProvider() => _client
      .from('service_provider_profiles')
      .stream(primaryKey: ['id'])
      .eq('id', me);

  static Future<ServiceRow?> ownProvider() => _client
      .from('service_provider_profiles')
      .select()
      .eq('id', me)
      .maybeSingle();

  static Future<ServiceRow?> provider(String id, {LatLng? nearby}) async {
    final info = await _client
        .from('service_provider_profiles')
        .select(
          'id,headline,bio,service_area,city,published,lat_e2,lng_e2,document_verified',
        )
        .eq('id', id)
        .maybeSingle();
    if (info == null) return null;
    final providerPoint = info['lat_e2'] is num && info['lng_e2'] is num
        ? LatLng((info['lat_e2'] as num) / 100, (info['lng_e2'] as num) / 100)
        : null;
    final data = await Future.wait([
      _client
          .from('profiles')
          .select('display_name,photo_url')
          .eq('id', id)
          .maybeSingle(),
      _client
          .from('service_provider_scores')
          .select('completed_jobs,review_count,average_rating')
          .eq('provider_id', id)
          .maybeSingle(),
      _client.rpc<ServiceRow>(
        'service_provider_rank',
        params: {'p_id': id, ...pointParams(nearby ?? providerPoint)},
      ),
    ]);
    return {
      ...info,
      ...?data[0],
      ...?data[1],
      'ranks': data[2],
      'nearby_from_viewer': nearby != null,
    };
  }

  static Future<void> saveProvider({
    required bool existing,
    required String headline,
    required String bio,
    required String area,
    required String city,
    LatLng? point,
  }) async {
    // Unchanged pins are omitted on edit.
    final fields = {
      'headline': headline,
      'bio': bio,
      'service_area': area,
      'city': city,
      if (point != null) ...{
        'lat_e2': (point.latitude * 100).round(),
        'lng_e2': (point.longitude * 100).round(),
      },
    };
    final table = _client.from('service_provider_profiles');
    if (existing) {
      await table.update(fields).eq('id', me).select('id').single();
    } else {
      await table.insert({...fields, 'id': me});
    }
  }

  static Future<void> publishProvider(bool published) async {
    await _client
        .from('service_provider_profiles')
        .update({'published': published})
        .eq('id', me)
        .select('id')
        .single();
  }

  static Future<List<ServiceRow>> listings(
    String providerId, {
    bool includePaused = false,
  }) {
    var query = _client
        .from('service_listings')
        .select()
        .eq('provider_id', providerId);
    if (!includePaused) query = query.eq('active', true);
    return query.order('created_at', ascending: false);
  }

  static Future<void> saveListing({
    String? id,
    required String title,
    required String category,
    required String description,
  }) async {
    final values = {
      'title': title,
      'category': category,
      'description': description,
    };
    final table = _client.from('service_listings');
    if (id == null) {
      await table.insert({...values, 'provider_id': me});
    } else {
      await table
          .update(values)
          .eq('id', id)
          .eq('provider_id', me)
          .select('id')
          .single();
    }
  }

  static Future<void> setListingActive(String id, bool active) async {
    await _client
        .from('service_listings')
        .update({'active': active})
        .eq('id', id)
        .eq('provider_id', me)
        .select('id')
        .single();
  }

  static Future<List<ServiceRow>> reviews(String provider) => _client
      .from('service_reviews')
      .select('rating,comment,created_at')
      .eq('provider_id', provider)
      .order('created_at', ascending: false)
      .limit(40);

  static Future<String> requestBooking({
    required String id,
    required String listing,
    required String area,
    required String details,
  }) => _client.rpc<String>(
    'create_service_booking',
    params: {
      'booking_id': id,
      'service_id': listing,
      'service_area': area,
      'job_details': details,
    },
  );

  static String bookingDraftId() => SupabasePropertyRepository.draftId();

  static Stream<List<ServiceRow>> bookings({
    required bool provider,
    int limit = 30,
  }) => _client
      .from('service_bookings')
      .stream(primaryKey: ['id'])
      .eq(provider ? 'provider_id' : 'customer_id', me)
      .order('updated_at', ascending: false)
      .limit(limit);

  static Stream<List<ServiceRow>> booking(String id) =>
      _client.from('service_bookings').stream(primaryKey: ['id']).eq('id', id);

  static Future<String?> displayName(String id) async {
    final data = await _client
        .from('profiles')
        .select('display_name')
        .eq('id', id)
        .maybeSingle();
    return data?['display_name'] as String?;
  }

  static Future<void> advance(
    String id,
    String action, {
    DateTime? appointment,
    String? note,
  }) async {
    await _client.rpc<String>(
      'advance_service_booking',
      params: {
        'booking_id': id,
        'action': action,
        'appointment': appointment?.toUtc().toIso8601String(),
        'note': note,
      },
    );
  }

  static Future<ServiceRow?> bookingReview(String id) => _client
      .from('service_reviews')
      .select('rating,comment')
      .eq('booking_id', id)
      .maybeSingle();

  static Future<void> review(String id, int stars, String text) async {
    await _client.rpc(
      'review_service_booking',
      params: {'booking_id': id, 'stars': stars, 'review_text': text},
    );
  }

  static Future<List<ServiceRow>> needs({required bool mine}) {
    final query = _client.from('service_needs').select();
    return (mine
            ? query.eq('customer_id', me)
            : query.eq('status', 'open').neq('customer_id', me))
        .order('created_at', ascending: false)
        .limit(100);
  }

  static Future<void> postNeed({
    required String title,
    required String category,
    required String area,
    required String city,
    required String description,
  }) async {
    await _client.from('service_needs').insert({
      'customer_id': me,
      'title': title,
      'category': category,
      'area': area,
      'city': city,
      'description': description,
    });
  }

  static Future<ServiceRow?> need(String id) =>
      _client.from('service_needs').select().eq('id', id).maybeSingle();

  static Future<ServiceRow?> needBooking(String id) => _client
      .from('service_bookings')
      .select('id')
      .eq('need_id', id)
      .maybeSingle();

  static Stream<List<ServiceRow>> offers(String id) => _client
      .from('service_offers')
      .stream(primaryKey: ['id'])
      .eq('need_id', id)
      .order('created_at');

  static Future<void> reply(
    String needId,
    String listing,
    String message,
  ) async {
    await _client.rpc<String>(
      'reply_to_service_need',
      params: {'need_id': needId, 'service_id': listing, 'reply': message},
    );
  }

  static Future<String> chooseOffer(String id) =>
      _client.rpc<String>('book_service_offer', params: {'offer_id': id});

  static Future<void> closeNeed(String id) async {
    await _client.rpc('close_service_need', params: {'need_id': id});
  }

  static List<ServiceRow> _rows(List<dynamic> values) =>
      values.cast<ServiceRow>().toList(growable: false);
}
