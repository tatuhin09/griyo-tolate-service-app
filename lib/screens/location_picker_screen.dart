import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

/// Owner uses this screen (opened from AddPostScreen) to pin the exact
/// location of the house. Returns a [LocationResult] via Navigator.pop
/// which you then save to Firestore as a GeoPoint.
///
/// Usage from AddPostScreen:
///
/// ```dart
/// final result = await Navigator.push&lt;LocationResult&gt;(
///   context,
///   MaterialPageRoute(builder: (_) => const LocationPickerScreen()),
/// );
/// if (result != null) {
///   setState(() {
///     _pickedLatLng = result.latLng;
///     _pickedAddress = result.address;
///   });
/// }
class LocationPickerScreen extends StatefulWidget {
  final LatLng? initialLocation;

  const LocationPickerScreen({super.key, this.initialLocation});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class LocationResult {
  final LatLng latLng;
  final String address;
  LocationResult(this.latLng, this.address);
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  GoogleMapController? _mapController;
  LatLng _pickedLocation = const LatLng(23.8103, 90.4125); // Dhaka default
  String _address = 'ম্যাপ সরিয়ে লোকেশন সিলেক্ট করুন';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLocation != null) {
      _pickedLocation = widget.initialLocation!;
      _reverseGeocode(_pickedLocation);
    } else {
      _goToCurrentLocation();
    }
  }

  Future<void> _goToCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      if (permission == LocationPermission.deniedForever) return;

      final pos = await Geolocator.getCurrentPosition();
      final current = LatLng(pos.latitude, pos.longitude);
      setState(() => _pickedLocation = current);
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(current, 16));
      _reverseGeocode(current);
    } catch (_) {
      // location off / permission denied — keep the default Dhaka pin
    }
  }

  Future<void> _reverseGeocode(LatLng point) async {
    setState(() => _loading = true);
    try {
      final placemarks =
          await placemarkFromCoordinates(point.latitude, point.longitude);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = [p.subLocality, p.locality, p.administrativeArea]
            .where((e) => e != null && e.isNotEmpty)
            .join(', ');
        setState(() => _address = parts.isEmpty ? 'ঠিকানা পাওয়া যায়নি' : parts);
      }
    } catch (_) {
      setState(() => _address = 'ঠিকানা পাওয়া যায়নি');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onCameraMove(CameraPosition position) {
    _pickedLocation = position.target;
  }

  void _onCameraIdle() {
    _reverseGeocode(_pickedLocation);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('লোকেশন পিন করুন')),
      body: Stack(
        alignment: Alignment.center,
        children: [
          GoogleMap(
            initialCameraPosition:
                CameraPosition(target: _pickedLocation, zoom: 15),
            onMapCreated: (c) => _mapController = c,
            onCameraMove: _onCameraMove,
            onCameraIdle: _onCameraIdle,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          // Fixed pin in the center of the screen — the map moves
          // underneath it, so wherever the pin points is the picked spot.
          const IgnorePointer(
            child: Icon(Icons.location_pin, size: 46, color: Colors.red),
          ),
          Positioned(
            bottom: 100,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _loading ? 'ঠিকানা খোঁজা হচ্ছে...' : _address,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton(
              heroTag: 'myLocationBtn',
              mini: true,
              onPressed: _goToCurrentLocation,
              child: const Icon(Icons.my_location),
            ),
          ),
          Positioned(
            bottom: 16,
            left: 16,
            right: 80,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  LocationResult(_pickedLocation, _address),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('এই লোকেশন কনফার্ম করুন'),
            ),
          ),
        ],
      ),
    );
  }
}