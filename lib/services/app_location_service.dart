import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class AppLocationData {
  const AppLocationData({
    required this.latitude,
    required this.longitude,
    required this.address,
  });

  final double latitude;
  final double longitude;
  final String address;
}

class AppLocationException implements Exception {
  const AppLocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AppLocationService {
  AppLocationService._();

  static final ValueNotifier<AppLocationData?> current =
      ValueNotifier<AppLocationData?>(null);

  static Future<AppLocationData?>? _activeRequest;

  static Future<AppLocationData?> ensureCurrentLocation() {
    final saved = current.value;

    if (saved != null) {
      return Future<AppLocationData?>.value(saved);
    }

    final active = _activeRequest;
    if (active != null) return active;

    final request = _loadCurrentLocation();
    _activeRequest = request;

    return request.whenComplete(() {
      _activeRequest = null;
    });
  }

  static Future<AppLocationData?> refreshCurrentLocation() {
    final active = _activeRequest;
    if (active != null) return active;

    final request = _loadCurrentLocation();
    _activeRequest = request;

    return request.whenComplete(() {
      _activeRequest = null;
    });
  }

  static void setPickedLocation({
    required double latitude,
    required double longitude,
    required String address,
  }) {
    final cleanAddress = address.trim();

    current.value = AppLocationData(
      latitude: latitude,
      longitude: longitude,
      address: cleanAddress.isEmpty ? 'Selected location' : cleanAddress,
    );
  }

  static Future<AppLocationData?> _loadCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw const AppLocationException('Turn on Location/GPS and try again.');
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      throw const AppLocationException(
        'Location permission is permanently denied. Enable it from app settings.',
      );
    }

    if (permission == LocationPermission.denied) {
      throw const AppLocationException(
        'Location permission is required to show nearby listings.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );

    final address = await _addressFor(position.latitude, position.longitude);

    final result = AppLocationData(
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
    );

    current.value = result;
    return result;
  }

  static Future<String> _addressFor(double latitude, double longitude) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);

      if (placemarks.isEmpty) {
        return 'Current location';
      }

      final place = placemarks.first;
      final parts = <String>{
        if ((place.subLocality ?? '').trim().isNotEmpty)
          place.subLocality!.trim(),
        if ((place.locality ?? '').trim().isNotEmpty) place.locality!.trim(),
        if ((place.administrativeArea ?? '').trim().isNotEmpty)
          place.administrativeArea!.trim(),
      }.toList();

      return parts.isEmpty ? 'Current location' : parts.join(', ');
    } catch (_) {
      return 'Current location';
    }
  }
}
