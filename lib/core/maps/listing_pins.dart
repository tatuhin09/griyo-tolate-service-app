import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../models/tolet_post.dart';
import '../localization/app_language.dart';
import '../property/rental_search.dart';

enum ListingPinKind {
  family(Color(0xFF5735CB), Icons.family_restroom_rounded),
  bachelor(Color(0xFF066D70), Icons.person_rounded),
  showroom(Color(0xFF9A4605), Icons.storefront_outlined),
  commercial(Color(0xFF334888), Icons.apartment_rounded),
  room(Color(0xFF0B58A3), Icons.bed_outlined),
  other(Color(0xFF39445A), Icons.home_outlined),
  multiple(Color(0xFF34305C), Icons.layers_outlined),
  picker(Color(0xFF5735CB), Icons.add_location_alt_outlined),
  currentLocation(Color(0xFF2563EB), Icons.my_location_rounded);

  const ListingPinKind(this.color, this.icon);

  final Color color;
  final IconData icon;

  String label(BuildContext context) => switch (this) {
    family => context.tr('Family', 'ফ্যামিলি'),
    bachelor => context.tr('Bachelor', 'ব্যাচেলর'),
    showroom => context.tr('Showroom', 'শোরুম'),
    commercial => context.tr('Commercial', 'বাণিজ্যিক'),
    room => context.tr('Room', 'রুম'),
    other => context.tr('Other rental', 'অন্যান্য বাসা'),
    multiple => context.tr('Multiple listings', 'একাধিক পোস্ট'),
    picker => context.tr('Selected location', 'নির্বাচিত জায়গা'),
    currentLocation => context.tr('Current location', 'বর্তমান অবস্থান'),
  };
}

ListingPinKind listingPinKind(ToLetPost post) {
  final category = post.category.trim().toLowerCase();
  final tenant = post.audience?.trim().toLowerCase() ?? '';
  if (category.contains('showroom') || category.contains('শোরুম')) {
    return ListingPinKind.showroom;
  }
  if ([
    'shop',
    'office',
    'commercial',
    'warehouse',
    'দোকান',
    'অফিস',
  ].any(category.contains)) {
    return ListingPinKind.commercial;
  }
  if ([
    'bachelor',
    'student',
    'ব্যাচেলর',
    'ছাত্র',
  ].any((value) => tenant.contains(value) || category.contains(value))) {
    return ListingPinKind.bachelor;
  }
  if ([
    'family',
    'ফ্যামিলি',
    'পরিবার',
  ].any((value) => tenant.contains(value) || category.contains(value))) {
    return ListingPinKind.family;
  }
  if (['room', 'hostel', 'mess', 'রুম', 'মেস'].any(category.contains)) {
    return ListingPinKind.room;
  }
  return ListingPinKind.other;
}

List<List<ToLetPost>> groupListingsAtExactPoint(Iterable<ToLetPost> posts) {
  final groups = <(double, double), List<ToLetPost>>{};
  for (final post in posts) {
    if (!post.hasLocation) continue;
    final key = (post.latitude!, post.longitude!);
    groups.putIfAbsent(key, () => []).add(post);
  }
  return groups.values.toList(growable: false);
}

LatLng listingPoint(ToLetPost post) => LatLng(post.latitude!, post.longitude!);

String? listingRentLabel(String rent) {
  final amount = rentalAmount(rent);
  return amount == null
      ? null
      : '৳${NumberFormat('#,##0.##', 'en').format(amount)}';
}

String? groupRentLabel(List<ToLetPost> posts) {
  num? lowest;
  for (final post in posts) {
    final rent = rentalAmount(post.price);
    if (rent != null && (lowest == null || rent < lowest)) lowest = rent;
  }
  return lowest == null ? null : listingRentLabel(lowest.toString());
}
