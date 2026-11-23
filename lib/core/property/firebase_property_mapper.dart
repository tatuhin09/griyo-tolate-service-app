import 'package:cloud_firestore/cloud_firestore.dart';

class FirebasePropertyMapper {
  FirebasePropertyMapper._();

  static Map<String, dynamic> normalizeDocument(
    Map<String, dynamic> source,
  ) {
    return source.map(
      (key, value) => MapEntry(key, _normalizeValue(value)),
    );
  }

  static dynamic _normalizeValue(dynamic value) {
    if (value is Timestamp) {
      final DateTime date = value.toDate();
      return date;
    }
    if (value is GeoPoint) {
      return <String, dynamic>{
        'latitude': value.latitude,
        'longitude': value.longitude,
      };
    }
    if (value is Map<String, dynamic>) {
      return normalizeDocument(value);
    }
    if (value is Map) {
      return value.map(
        (key, item) => MapEntry(key.toString(), _normalizeValue(item)),
      );
    }
    if (value is Iterable) {
      return value.map(_normalizeValue).toList(growable: false);
    }
    return value;
  }
}
