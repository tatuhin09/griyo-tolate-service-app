import 'package:flutter/material.dart';

import '../../models/tolet_post.dart';
import '../localization/app_language.dart';
import 'property_record.dart';

enum RentalType {
  flat,
  house,
  room,
  office,
  shop,
  showroom,
  warehouse,
  land,
  parking,
  other;

  String label(BuildContext context) => switch (this) {
    flat => context.tr('Flat', 'ফ্ল্যাট'),
    house => context.tr('House', 'বাড়ি'),
    room => context.tr('Room or mess', 'রুম বা মেস'),
    office => context.tr('Office', 'অফিস'),
    shop => context.tr('Shop', 'দোকান'),
    showroom => context.tr('Showroom', 'শোরুম'),
    warehouse => context.tr('Warehouse', 'গুদাম'),
    land => context.tr('Land', 'জমি'),
    parking => context.tr('Parking', 'পার্কিং'),
    other => context.tr('Other', 'অন্যান্য'),
  };

  bool get canHaveTenant =>
      this == flat || this == house || this == room || this == other;

  static RentalType fromListing(String category) {
    final value = _normalize(category);
    const aliases = {
      showroom: ['showroom', 'শোরুম'],
      office: ['office', 'অফিস'],
      shop: ['shop', 'দোকান'],
      warehouse: ['warehouse', 'গুদাম'],
      land: ['land', 'plot', 'জমি'],
      parking: ['parking', 'garage', 'পার্কিং', 'গ্যারেজ'],
      room: [
        'room',
        'sublet',
        'hostel',
        'mess',
        'paying guest',
        'রুম',
        'সাবলেট',
        'হোস্টেল',
        'মেস',
      ],
      flat: ['flat', 'apartment', 'ফ্ল্যাট', 'অ্যাপার্টমেন্ট'],
      house: ['house', 'villa', 'duplex', 'বাড়ি', 'ভিলা', 'ডুপ্লেক্স'],
    };
    for (final entry in aliases.entries) {
      if (entry.value.any((word) => _containsPhrase(value, _normalize(word)))) {
        return entry.key;
      }
    }
    return other;
  }
}

enum RentalTenant {
  family,
  bachelor,
  couple;

  String label(BuildContext context) => switch (this) {
    family => context.tr('Family', 'ফ্যামিলি'),
    bachelor => context.tr('Bachelor / students', 'ব্যাচেলর / শিক্ষার্থী'),
    couple => context.tr('Couple', 'দম্পতি'),
  };

  bool accepts(String value) {
    final aliases = switch (this) {
      family => ['family', 'ফ্যামিলি', 'পরিবার'],
      bachelor => [
        'bachelor',
        'bachelors',
        'student',
        'students',
        'ব্যাচেলর',
        'ছাত্র',
        'শিক্ষার্থী',
      ],
      couple => ['couple', 'couples', 'দম্পতি'],
    };
    return aliases.any((alias) => _containsPhrase(value, _normalize(alias)));
  }
}

class RentalSearchFilters {
  const RentalSearchFilters({
    this.query = '',
    this.area = '',
    this.minRent,
    this.maxRent,
    this.types = const {},
    this.tenants = const {},
  });

  final String query;
  final String area;
  final int? minRent;
  final int? maxRent;
  final Set<RentalType> types;
  final Set<RentalTenant> tenants;

  bool get hasBudget => minRent != null || maxRent != null;

  int get filterCount =>
      (area.trim().isNotEmpty ? 1 : 0) +
      (hasBudget ? 1 : 0) +
      (types.isNotEmpty ? 1 : 0) +
      (tenants.isNotEmpty ? 1 : 0);

  RentalSearchFilters withQuery(String value) => RentalSearchFilters(
    query: value.trim(),
    area: area,
    minRent: minRent,
    maxRent: maxRent,
    types: types,
    tenants: tenants,
  );

  RentalSearchFilters withFacets({
    Set<RentalType>? types,
    Set<RentalTenant>? tenants,
  }) => RentalSearchFilters(
    query: query,
    area: area,
    minRent: minRent,
    maxRent: maxRent,
    types: types ?? this.types,
    tenants: tenants ?? this.tenants,
  );

  List<ToLetPost> matchingListings(Iterable<PropertyRecord> records) {
    final queryWords = _searchTerms(query);
    final areaWords = _searchTerms(area);
    final results = <ToLetPost>[];

    for (final record in records) {
      final ToLetPost post;
      try {
        post = record.toPost();
      } catch (_) {
        // Keep the remaining results usable if an old record is malformed.
        continue;
      }
      if (!post.isAvailable || !ToLetPost.isSearchableStatus(post.status)) {
        continue;
      }

      final type = RentalType.fromListing(post.category);
      if (types.isNotEmpty && !types.contains(type)) continue;

      if (tenants.isNotEmpty) {
        if (!type.canHaveTenant) continue;
        final tenant = _normalize(post.audience ?? '');
        if (![
              'any',
              'anyone',
              'যে কেউ',
              'সবার জন্য',
            ].any((alias) => _containsPhrase(tenant, _normalize(alias))) &&
            !tenants.any((filter) => filter.accepts(tenant))) {
          continue;
        }
      }

      final data = record.data;
      if (hasBudget) {
        final period = _normalize(post.rentPeriod);
        if (!const {
          'monthly',
          'month',
          'per month',
          'মাসিক',
          'মাস',
        }.contains(period)) {
          continue;
        }
        final rent = rentalAmount(post.price);
        if (rent == null ||
            (minRent != null && rent < minRent!) ||
            (maxRent != null && rent > maxRent!)) {
          continue;
        }
      }

      if (queryWords.isNotEmpty || areaWords.isNotEmpty) {
        final location = data['location'];
        final address = _searchText([
          post.location,
          data['area'],
          data['address'],
          data['district'],
          _field(location, 'area'),
          _field(location, 'district'),
          _field(location, 'road'),
          _field(location, 'house'),
        ]);
        if (!_matchesTerms(address, areaWords)) continue;
        if (queryWords.isNotEmpty) {
          final searchable =
              '$address ${_searchText([post.title, post.description, post.category, post.buildingName, post.audience])}';
          if (!_matchesTerms(searchable, queryWords)) continue;
        }
      }
      results.add(post);
    }
    return results;
  }
}

Object? _field(Object? value, String key) => value is Map ? value[key] : null;

bool _containsPhrase(String text, String phrase) =>
    ' $text '.contains(' $phrase ');

final _rentPattern = RegExp(
  r'^৳?\s*(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d+)?$',
);

num? rentalAmount(String value) {
  final text = _westernDigits(value.trim())
      .replaceFirst(RegExp(r'^(?:bdt|tk)\.?\s*', caseSensitive: false), '')
      .replaceFirst(
        RegExp(r'\s*(?:bdt|tk\.?|টাকা)$', caseSensitive: false),
        '',
      );
  if (!_rentPattern.hasMatch(text)) return null;
  final amount = num.tryParse(text.replaceAll(RegExp(r'[,৳\s]'), ''));
  return amount != null && amount.isFinite && amount >= 0 ? amount : null;
}

String _westernDigits(String value) => value.replaceAllMapped(
  RegExp(r'[০-৯]'),
  (match) => (match[0]!.codeUnitAt(0) - '০'.codeUnitAt(0)).toString(),
);

String _normalize(String value) => _westernDigits(value.toLowerCase())
    .replaceAll(RegExp(r'[\u200c\u200d]'), '')
    .replaceAll('য়', 'য়')
    .replaceAll('ড়', 'ড়')
    .replaceAll('ঢ়', 'ঢ়')
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();

final _searchAliases = [
  for (final entry in const {
    'dhaka': ['ঢাকা', 'dacca'],
    'mirpur': ['মিরপুর', 'মীরপুর', 'mir pur'],
    'dhanmondi': ['ধানমন্ডি', 'ধানমণ্ডি', 'dhanmandi', 'dhan mondi'],
    'uttara': ['উত্তরা', 'uttra'],
    'gulshan': ['গুলশান'],
    'banani': ['বনানী', 'বনানি'],
    'baridhara': ['বারিধারা', 'বারিধরা'],
    'badda': ['বাড্ডা', 'বাডা'],
    'bashundhara': ['বসুন্ধরা', 'bashundora', 'basundhara'],
    'banasree': ['বনশ্রী', 'banasri', 'bonosree'],
    'rampura': ['রামপুরা'],
    'mohammadpur': ['মোহাম্মদপুর', 'মুহাম্মদপুর', 'mohammedpur', 'mohamadpur'],
    'lalmatia': ['লালমাটিয়া', 'lalmatya'],
    'shyamoli': ['শ্যামলী', 'শ্যামলি', 'shamoli'],
    'agargaon': ['আগারগাঁও', 'আগারগাও'],
    'tejgaon': ['তেজগাঁও', 'তেজগাও'],
    'pallabi': ['পল্লবী', 'palloby'],
    'kalshi': ['কালশী', 'কালশি'],
    'shewrapara': ['শেওড়াপাড়া', 'sheorapara'],
    'mohakhali': ['মহাখালী', 'মহাখালি'],
    'khilkhet': ['খিলক্ষেত'],
    'malibagh': ['মালিবাগ', 'malibag'],
    'moghbazar': ['মগবাজার', 'mogbazar'],
    'jatrabari': ['যাত্রাবাড়ী', 'যাত্রাবাড়ি'],
    'savar': ['সাভার'],
    'narayanganj': ['নারায়ণগঞ্জ', 'নারায়নগঞ্জ'],
    'gazipur': ['গাজীপুর', 'গাজিপুর'],
    'chattogram': ['চট্টগ্রাম', 'chittagong'],
    'sylhet': ['সিলেট'],
    'rajshahi': ['রাজশাহী'],
    'khulna': ['খুলনা'],
    'barishal': ['বরিশাল', 'barisal'],
    'rangpur': ['রংপুর'],
    'mymensingh': ['ময়মনসিংহ'],
    'cumilla': ['কুমিল্লা', 'comilla'],
    'coxs bazar': ['কক্সবাজার', 'cox s bazar'],
    'flat': ['ফ্ল্যাট', 'apartment', 'অ্যাপার্টমেন্ট'],
    'family': ['ফ্যামিলি', 'পরিবার'],
    'bachelor': ['ব্যাচেলর'],
    'showroom': ['শোরুম'],
    'house': ['বাড়ি'],
    'room': ['রুম'],
    'office': ['অফিস'],
  }.entries)
    (
      RegExp(
        r'(^| )('
        "${entry.value.map((word) => RegExp.escape(_normalize(word))).join('|')}"
        r')(?= |$)',
      ),
      entry.key,
    ),
];

String _searchText(Iterable<Object?> fields) {
  var text = _normalize(fields.whereType<Object>().join(' '));
  for (final (pattern, replacement) in _searchAliases) {
    text = text.replaceAllMapped(pattern, (match) => '${match[1]}$replacement');
  }
  return text;
}

Iterable<String> _searchTerms(String value) =>
    _searchText([value]).split(' ').where((word) => word.isNotEmpty);

bool _matchesTerms(String text, Iterable<String> words) => words.every(
  (word) => RegExp(r'^\d+$').hasMatch(word)
      ? _containsPhrase(text, word)
      : text.contains(word),
);
