import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class BarikoiConfig {
  BarikoiConfig._();

  static const _key = String.fromEnvironment('BARIKOI_API_KEY');
  static const _style = 'osm_barikoi_v1';

  static bool get isConfigured =>
      _key.trim().isNotEmpty && _key != 'YOUR_BARIKOI_API_KEY';

  static Uri? get styleUri => isConfigured
      ? Uri.https('map.barikoi.com', '/styles/$_style/style.json', {
          'key': _key.trim(),
        })
      : null;

  /// Resolves a display address only. Coordinates returned by the service are
  /// never used to replace the coordinates chosen by the owner.
  static Future<String?> addressFor(LatLng point) async {
    if (!isConfigured) return null;
    final url = Uri.https('barikoi.xyz', '/v2/api/search/reverse/geocode', {
      'api_key': _key.trim(),
      'latitude': point.latitude.toString(),
      'longitude': point.longitude.toString(),
    });

    try {
      final response = await http.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map || data['place'] is! Map) return null;
      final address = (data['place'] as Map)['address'];
      if (address is String && address.trim().isNotEmpty) return address.trim();
    } catch (_) {
      // The owner can enter the address even if the lookup fails.
    }
    return null;
  }
}
