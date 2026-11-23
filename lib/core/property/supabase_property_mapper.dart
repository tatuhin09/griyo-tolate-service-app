import 'package:intl/intl.dart';

import '../backend/native_supabase_auth.dart';
import 'property_record.dart';

class SupabasePropertyMapper {
  static PropertyRecord fromRow(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final unit = row['area_unit']?.toString();
    return PropertyRecord(
      id: id,
      data: {
        'postId': id,
        'ownerId': NativeSupabaseAuth.enabled
            ? row['owner_profile_id']
            : row['firebase_owner_uid'],
        'listingType': 'property_rent',
        'title': row['title'],
        'description': row['description'],
        'status': row['status'],
        'moderationStatus': row['moderation_status'],
        'moderationNote': row['moderation_note'],
        'rent': row['rent_amount'],
        'rentPeriod': switch (row['rent_period']) {
          'weekly' => 'Weekly',
          'daily' => 'Daily',
          _ => 'Monthly',
        },
        'advance': row['advance_amount'],
        'serviceCharge': row['service_charge'],
        'negotiable': switch (row['negotiation_mode']) {
          'negotiable' => 'Negotiable',
          'fixed' => 'Fixed',
          _ => 'Not specified',
        },
        'isAvailable': row['status'] == 'active',
        'availability': {
          'availableNow': row['available_now'],
          'availableFrom': _displayDate(row['available_from']),
        },
        'propertyDetails': {
          'propertyType': row['property_type'],
          'size': row['area_value'],
          'sizeUnit': switch (unit) {
            'sq_ft' => 'sq ft',
            'sq_m' => 'sq m',
            _ => unit,
          },
          'bedrooms': row['bedrooms'],
          'bathrooms': row['bathrooms'],
          'balconies': row['balconies'],
          'parkingSpaces': row['parking_spaces'],
          'furnishing': row['furnishing'],
          'preferredTenant': row['preferred_tenant'],
          'amenities': row['amenities'],
          'features': row['features'],
          'rules': row['house_rules'],
          'buildingId': row['building_id'],
          'buildingName': row['building_name'],
          'floorNumber': row['floor_number'],
          'unitNumber': row['unit_number'],
        },
        'location': {
          'displayAddress': row['display_address'],
          'road': row['road'],
          'roadWidth': row['road_width'],
          'house': row['house'],
          'latitude': row['latitude'],
          'longitude': row['longitude'],
        },
        'media': row['media'],
        'contact': row['contact'],
        'isFeatured': row['is_featured'],
        'isVerified': row['is_verified'],
        'saveCount': row['save_count'],
        'viewCount': row['view_count'],
        'relistedFrom': row['relisted_from'],
        'createdAt': row['created_at'],
        'updatedAt': row['updated_at'],
      },
    );
  }

  static Map<String, dynamic> editableColumns(Map<String, dynamic> data) {
    final property = _map(data['propertyDetails']);
    final availability = _map(data['availability']);
    final location = _map(data['location']);
    final area = property['size'];
    return {
      'title': data['title'],
      'description': data['description'],
      'property_type': property['propertyType'],
      'rent_amount': data['rent'],
      'rent_period': switch (data['rentPeriod']?.toString().toLowerCase()) {
        'day' || 'daily' => 'daily',
        'week' || 'weekly' => 'weekly',
        _ => 'monthly',
      },
      'advance_amount': data['advance'],
      'service_charge': data['serviceCharge'],
      'negotiation_mode': switch (data['negotiable']
          ?.toString()
          .trim()
          .toLowerCase()) {
        'true' || 'negotiable' => 'negotiable',
        'false' || 'fixed' => 'fixed',
        _ => 'not_specified',
      },
      'available_now': availability['availableNow'] ?? true,
      'available_from': _date(availability['availableFrom']),
      'bedrooms': property['bedrooms'],
      'bathrooms': property['bathrooms'],
      'balconies': property['balconies'],
      'parking_spaces': property['parkingSpaces'],
      'area_value': area,
      'area_unit': area == null
          ? null
          : switch (property['sizeUnit']) {
              'sq ft' || 'sq_ft' => 'sq_ft',
              'sq m' || 'sq_m' => 'sq_m',
              final unit => unit,
            },
      'furnishing': property['furnishing'],
      'preferred_tenant': property['preferredTenant'],
      'amenities': property['amenities'] ?? <String>[],
      'features': property['features'] ?? <String>[],
      'house_rules': property['rules'] ?? <String>[],
      'building_id': property['buildingId'],
      'building_name': property['buildingName'],
      'floor_number': property['floorNumber'],
      'unit_number': property['unitNumber'],
      'display_address': location['displayAddress'],
      'road': location['road'],
      'road_width': location['roadWidth'],
      'house': location['house'],
      'latitude': location['latitude'],
      'longitude': location['longitude'],
      'media': _map(data['media']),
      'contact': _map(data['contact']),
    };
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static String? _displayDate(dynamic value) {
    if (value is! String) return null;
    final date = DateTime.tryParse(value);
    return date == null ? null : DateFormat('dd/MM/yyyy', 'en').format(date);
  }

  static String? _date(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    final text = value.trim();
    final date =
        DateTime.tryParse(text) ??
        DateFormat('dd/MM/yyyy', 'en').tryParseStrict(text);
    if (date == null) throw const FormatException('Invalid availability date.');
    return DateFormat('yyyy-MM-dd', 'en').format(date);
  }
}
