import 'listing_cover_frame.dart';

class ToLetPost {
  final String id;

  final String title;
  final String location;
  final String price;
  final String rentPeriod;
  final num? advance;
  final num? serviceCharge;
  final bool? availableNow;
  final String? availableFrom;
  final String category;

  final bool isAvailable;

  final String? description;
  final String? contactNumber;
  final List<String>? contactMethods;

  final List<String> imageUrls;
  final ListingCoverFrame? coverFrame;
  final String? videoUrl;

  final double? latitude;
  final double? longitude;

  final String? ownerId;
  final String? ownerName;
  final String? ownerPhotoUrl;
  final String? ownerEmail;

  final int? bedrooms;
  final int? bathrooms;
  final double? areaSqft;
  final String? areaUnit;

  final String? audience;
  final List<String> amenities;
  final List<String> features;
  final List<String> propertyRules;
  final String? furnishing;
  final int? parkingSpaces;
  final int? balconies;

  final DateTime? createdAt;

  // Building / flat support.
  final String? buildingId;
  final String? buildingName;
  final String? unitNumber;
  final String? floorNumber;

  final String status;
  final bool isVerified;
  final bool isFeatured;

  ToLetPost({
    required this.id,
    required this.title,
    required this.location,
    required this.price,
    required this.category,
    this.rentPeriod = 'Monthly',
    this.advance,
    this.serviceCharge,
    this.availableNow,
    this.availableFrom,
    this.isAvailable = true,
    this.description,
    this.contactNumber,
    this.contactMethods,
    this.imageUrls = const [],
    this.coverFrame,
    this.videoUrl,
    this.latitude,
    this.longitude,
    this.ownerId,
    this.ownerName,
    this.ownerPhotoUrl,
    this.ownerEmail,
    this.bedrooms,
    this.bathrooms,
    this.areaSqft,
    this.areaUnit,
    this.audience,
    this.amenities = const [],
    this.features = const [],
    this.propertyRules = const [],
    this.furnishing,
    this.parkingSpaces,
    this.balconies,
    this.createdAt,
    this.buildingId,
    this.buildingName,
    this.unitNumber,
    this.floorNumber,
    this.status = 'active',
    this.isVerified = false,
    this.isFeatured = false,
  });

  bool get acceptsCalls =>
      contactNumber?.trim().isNotEmpty == true &&
      _allowsContact(const {'call', 'phone'});

  bool get acceptsChat =>
      ownerId?.trim().isNotEmpty == true &&
      _allowsContact(const {'griyo chat', 'chat', 'message'});

  bool _allowsContact(Set<String> aliases) =>
      contactMethods?.any(
        (method) => aliases.contains(method.toLowerCase().trim()),
      ) ??
      true;

  bool get hasLocation {
    final lat = latitude;
    final lng = longitude;
    return _validCoordinates(lat, lng);
  }

  Map<String, dynamic> toMap({bool includeServerTimestamp = true}) {
    return {
      'title': title.trim(),
      'location': location.trim(),
      'price': price.trim(),
      'rentPeriod': rentPeriod,
      'advance': advance,
      'serviceCharge': serviceCharge,
      'availableNow': availableNow,
      'availableFrom': availableFrom,
      'category': category.trim(),

      'isAvailable': isAvailable,

      'description': description?.trim(),
      'contactNumber': acceptsCalls ? contactNumber?.trim() : null,
      if (contactMethods != null) 'contactMethods': contactMethods,

      'imageUrls': imageUrls,
      'coverFrame': coverFrame?.toMap(),
      'videoUrl': videoUrl,

      'ownerId': ownerId,
      'ownerName': ownerName,
      'ownerPhotoUrl': ownerPhotoUrl,
      'ownerEmail': ownerEmail,

      'bedrooms': bedrooms,
      'bathrooms': bathrooms,
      'areaSqft': areaSqft,
      'areaUnit': areaUnit,

      'audience': audience,
      'amenities': amenities,
      'features': features,
      'rules': propertyRules,
      'furnishing': furnishing,
      'parkingSpaces': parkingSpaces,
      'balconies': balconies,

      if (hasLocation)
        'geoLocation': <String, dynamic>{
          'latitude': latitude,
          'longitude': longitude,
        },

      // Building / flat.
      'buildingId': buildingId,
      'buildingName': buildingName,
      'unitNumber': unitNumber,
      'floorNumber': floorNumber,

      'status': status,
      'isVerified': isVerified,
      'isFeatured': isFeatured,

      if (includeServerTimestamp && createdAt != null) 'createdAt': createdAt,
    };
  }

  static bool isSearchableStatus(String status) => const {
    'active',
    'published',
    'available',
  }.contains(status.trim().toLowerCase());

  static bool _validCoordinates(double? lat, double? lng) =>
      lat != null &&
      lng != null &&
      lat.isFinite &&
      lng.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180;

  factory ToLetPost.fromMap(String id, Map<String, dynamic> map) {
    Map<String, dynamic> asMap(dynamic value) {
      if (value is Map<String, dynamic>) {
        return value;
      }

      if (value is Map) {
        return value.map((key, value) => MapEntry(key.toString(), value));
      }

      return const <String, dynamic>{};
    }

    String? cleanText(dynamic value) {
      final text = value?.toString().trim();
      return text == null || text.isEmpty ? null : text;
    }

    Object? currentField(
      Map<String, dynamic> section,
      String key,
      Object? legacy,
    ) => section.containsKey(key) ? section[key] : legacy;

    final propertyDetails = asMap(map['propertyDetails']);
    final locationData = asMap(map['location']);
    final media = asMap(map['media']);
    final contact = asMap(map['contact']);
    final availability = asMap(map['availability']);

    final urls = <String>[];

    final imageUrls = media['imageUrls'] ?? map['imageUrls'];

    if (imageUrls is Iterable) {
      urls.addAll(
        imageUrls.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
      );
    }

    final cover = cleanText(media['coverImageUrl'] ?? map['imageUrl']);
    if (cover != null) {
      if (media.containsKey('coverImageUrl') || urls.isEmpty) {
        urls.removeWhere((url) => url == cover);
        urls.insert(0, cover);
      }
    }

    final geo = asMap(map['geoLocation']);
    final nestedGeo = asMap(locationData['geoPoint']);

    DateTime? createdAt;

    final created = map['createdAt'];

    if (created is DateTime) {
      createdAt = created;
    } else if (created is String) {
      createdAt = DateTime.tryParse(created);
    }

    int? parseInt(dynamic value) {
      if (value is int) return value;

      if (value is num) return value.toInt();

      if (value is String) {
        return int.tryParse(value.trim());
      }

      return null;
    }

    double? parseDouble(dynamic value) {
      if (value is num) return value.toDouble();

      if (value is String) {
        return double.tryParse(value.trim());
      }

      return null;
    }

    num? parseCharge(Object? raw) {
      final amount = num.tryParse(
        raw?.toString().trim().replaceAll(',', '') ?? '',
      );
      return amount != null && amount.isFinite && amount >= 0 ? amount : null;
    }

    List<String> parseStringList(dynamic value) {
      if (value is! Iterable) return const [];

      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final status = cleanText(map['status']) ?? 'active';

    final displayLocation =
        cleanText(locationData['displayAddress'] ?? locationData['address']) ??
        [
          cleanText(locationData['area']),
          cleanText(locationData['district']),
        ].whereType<String>().join(', ').trim();

    final legacyLocation = map['location'] is String
        ? cleanText(map['location'])
        : null;

    final rawPrice =
        map['rent'] ?? map['price'] ?? asMap(map['pricing'])['price'];

    double? latitude;
    double? longitude;
    // Prefer the owner's saved map selection. Legacy fields are used only as
    // pairs so a latitude from one pin is never joined to another longitude.
    for (final source in [locationData, nestedGeo, geo, map]) {
      final lat = parseDouble(source['latitude'] ?? source['lat']);
      final lng = parseDouble(source['longitude'] ?? source['lng']);
      if (_validCoordinates(lat, lng)) {
        latitude = lat;
        longitude = lng;
        break;
      }
    }

    final propertyType =
        cleanText(
          propertyDetails['propertyType'] ??
              map['propertyType'] ??
              map['category'],
        ) ??
        'Property';

    final nestedAmenities = parseStringList(propertyDetails['amenities']);

    final legacyAmenities = parseStringList(map['amenities']);

    final available = map['isAvailable'] is bool
        ? map['isAvailable'] as bool
        : isSearchableStatus(status) && availability['isUnavailable'] != true;

    return ToLetPost(
      id: id,
      title: cleanText(map['title']) ?? 'Property for Rent',
      location: displayLocation.isNotEmpty
          ? displayLocation
          : legacyLocation ?? 'Location not specified',
      price: cleanText(rawPrice) ?? 'Ask for price',
      rentPeriod:
          cleanText(map['rentPeriod'] ?? asMap(map['pricing'])['period']) ??
          'Monthly',
      advance: parseCharge(map['advance']),
      serviceCharge: parseCharge(map['serviceCharge']),
      availableNow:
          (availability['availableNow'] ?? map['availableNow']) is bool
          ? (availability['availableNow'] ?? map['availableNow']) as bool
          : null,
      availableFrom: cleanText(
        currentField(availability, 'availableFrom', map['availableFrom']),
      ),
      category: propertyType,

      isAvailable: available,

      description: cleanText(map['description']),
      contactNumber: cleanText(contact['phone'] ?? map['contactNumber']),
      contactMethods:
          contact.containsKey('methods') || map.containsKey('contactMethods')
          ? parseStringList(contact['methods'] ?? map['contactMethods'])
          : null,

      imageUrls: urls.toSet().toList(growable: false),
      coverFrame: ListingCoverFrame.fromMap(
        media.containsKey('coverFrame')
            ? media['coverFrame']
            : map['coverFrame'],
      ),
      videoUrl: cleanText(
        media.containsKey('videoUrl') ? media['videoUrl'] : map['videoUrl'],
      ),

      latitude: latitude,
      longitude: longitude,

      ownerId: map['ownerId']?.toString(),
      ownerName: map['ownerName']?.toString(),
      ownerPhotoUrl: map['ownerPhotoUrl']?.toString(),
      ownerEmail: map['ownerEmail']?.toString(),

      bedrooms: parseInt(
        currentField(propertyDetails, 'bedrooms', map['bedrooms']),
      ),
      bathrooms: parseInt(
        currentField(propertyDetails, 'bathrooms', map['bathrooms']),
      ),
      areaSqft: parseDouble(
        currentField(propertyDetails, 'size', map['areaSqft']),
      ),
      areaUnit: cleanText(
        currentField(propertyDetails, 'sizeUnit', map['areaUnit']),
      ),

      audience: cleanText(
        currentField(
          propertyDetails,
          'preferredTenant',
          cleanText(map['preferredTenant']) ?? cleanText(map['audience']),
        ),
      ),

      amenities: propertyDetails.containsKey('amenities')
          ? nestedAmenities
          : legacyAmenities,
      features: parseStringList(
        currentField(propertyDetails, 'features', map['features']),
      ),
      propertyRules: parseStringList(
        currentField(propertyDetails, 'rules', map['rules']),
      ),
      furnishing: cleanText(
        currentField(propertyDetails, 'furnishing', map['furnishing']),
      ),
      parkingSpaces: parseInt(
        currentField(propertyDetails, 'parkingSpaces', map['parkingSpaces']),
      ),
      balconies: parseInt(
        currentField(propertyDetails, 'balconies', map['balconies']),
      ),

      createdAt: createdAt,

      buildingId: cleanText(propertyDetails['buildingId'] ?? map['buildingId']),
      buildingName: cleanText(
        currentField(propertyDetails, 'buildingName', map['buildingName']),
      ),
      unitNumber: cleanText(
        currentField(propertyDetails, 'unitNumber', map['unitNumber']),
      ),
      floorNumber: cleanText(
        currentField(propertyDetails, 'floorNumber', map['floorNumber']),
      ),

      status: status,

      isVerified: map['isVerified'] is bool ? map['isVerified'] as bool : false,

      isFeatured: map['isFeatured'] is bool ? map['isFeatured'] as bool : false,
    );
  }
}
