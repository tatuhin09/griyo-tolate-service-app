import '../core/backend/backend_bootstrap.dart';

typedef ManagedRow = Map<String, dynamic>;

class GriyoManagedContent {
  static List<ManagedRow>? categories;
  static List<ManagedRow> areas = const [];

  static Future<ManagedRow> settings() => BackendBootstrap.client
      .from('griyo_app_settings')
      .select()
      .eq('id', 1)
      .single();

  static Future<bool> accountAllowed() =>
      BackendBootstrap.client.rpc<bool>('griyo_account_allowed');

  static Future<List<ManagedRow>> banners() =>
      BackendBootstrap.client.from('griyo_banners').select().order('position');

  static String bannerUrl(String path) =>
      BackendBootstrap.client.storage.from('griyo-banners').getPublicUrl(path);

  static Future<void> loadCatalogue() async {
    try {
      final client = BackendBootstrap.client;
      final values = await Future.wait([
        client.from('griyo_service_categories').select().order('position'),
        client
            .from('griyo_service_areas')
            .select()
            .order('city_en')
            .order('area_en'),
      ]);
      categories = values[0];
      areas = values[1];
    } catch (_) {
      // Keep the cached catalogue usable if the connection is interrupted.
    }
  }
}
