import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:tolet_app/core/maps/listing_pins.dart';
import 'package:tolet_app/models/tolet_post.dart';
import 'package:tolet_app/screens/location_picker_screen.dart';

void main() {
  test('the saved picker point wins over conflicting legacy coordinates', () {
    final post = ToLetPost.fromMap('listing', {
      'location': {'latitude': 23.81035741, 'longitude': 90.41251874},
      'geoLocation': {'latitude': 23.8108, 'longitude': 90.4129},
      'latitude': 23.9,
      'longitude': 90.8,
    });

    expect(listingPoint(post), const LatLng(23.81035741, 90.41251874));
  });

  test('legacy coordinate pairs are supported without mixing sources', () {
    final post = ToLetPost.fromMap('legacy', {
      'location': {'latitude': 23.7},
      'geoLocation': {'latitude': 23.8, 'longitude': 90.9},
    });
    final invalid = ToLetPost.fromMap('invalid', {
      'location': {'latitude': 200, 'longitude': 90.9},
      'geoLocation': {'latitude': 23.8},
      'longitude': 90.8,
    });

    expect(listingPoint(post), const LatLng(23.8, 90.9));
    expect(invalid.hasLocation, isFalse);
  });

  test('only identical saved points share a marker', () {
    ToLetPost post(String id, double latitude, double longitude) {
      return ToLetPost.fromMap(id, {
        'location': {'latitude': latitude, 'longitude': longitude},
        'propertyDetails': {'buildingId': 'same-building-id'},
      });
    }

    final first = post('first', 23.81031, 90.41251);
    final neighbour = post('neighbour', 23.81032, 90.41252);
    final samePoint = post('same-point', 23.81031, 90.41251);
    final groups = groupListingsAtExactPoint([first, neighbour, samePoint]);

    expect(groups, [
      [first, samePoint],
      [neighbour],
    ]);
    expect(listingPoint(groups[1].first), const LatLng(23.81032, 90.41252));
  });

  test('family, bachelor and showroom have distinct pin styles', () {
    ToLetPost post(String category, String tenant, String rent) {
      return ToLetPost.fromMap(category, {
        'rent': rent,
        'propertyDetails': {
          'propertyType': category,
          'preferredTenant': tenant,
        },
      });
    }

    final family = post('Flat', 'Family', '12000');
    final bachelor = post('Flat', 'Bachelor', '৯,৫০০');
    final showroom = post('Showroom', 'Family', 'Negotiable');

    expect(listingPinKind(family), ListingPinKind.family);
    expect(listingPinKind(bachelor), ListingPinKind.bachelor);
    expect(listingPinKind(showroom), ListingPinKind.showroom);
    expect(listingRentLabel(family.price), '৳12,000');
    expect(groupRentLabel([family, bachelor, showroom]), '৳9,500');
    expect(listingRentLabel(showroom.price), isNull);
  });

  testWidgets('an unconfigured map cannot save an unverified default point', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LocationPickerScreen()));

    expect(find.text('Barikoi map is not configured.'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(confirm.onPressed, isNull);
  });
}
