import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../models/tolet_post.dart';
import 'details_screen.dart';

/// HomeMapScreen — replaces the search icon on the home screen.
///
/// Shows every post that has a pinned location as a marker labeled with
/// its rent, plus the user's current location (blue dot) once
/// location permission is granted. Tap a marker to view the post details.
///
/// Usage from HomeScreen:
///
/// IconButton(
///   icon: const Icon(Icons.map_outlined),
///   onPressed: () {
///     Navigator.push(context, MaterialPageRoute(
///       builder: (_) => const HomeMapScreen(),
///     ));
///   },
/// )
class HomeMapScreen extends StatefulWidget {
  const HomeMapScreen({super.key});

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> {
  GoogleMapController? _controller;
  Set<Marker> _markers = {};
  bool _loading = true;
  LatLng _lastKnownPosition = const LatLng(23.8103, 90.4125); // Dhaka fallback

  @override
  void initState() {
    super.initState();
    _ensureLocationPermission();
    _loadPosts();
  }

  Future<void> _ensureLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        try {
          final position = await Geolocator.getCurrentPosition();
          if (mounted) {
            setState(() {
              _lastKnownPosition = LatLng(
                position.latitude,
                position.longitude,
              );
            });
          }
        } catch (e) {
          // Fallback to default location
        }
      }
    } catch (e) {
      // Handle permission error gracefully
    }
  }

  Future<void> _loadPosts() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('geoLocation', isNull: false)
          .get();

      final markers = <Marker>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final geo = data['geoLocation'] as GeoPoint?;
        if (geo == null) continue;

        final rent = data['rent']?.toString() ?? 'N/A';
        final title = data['title'] ?? 'বাড়ি ভাড়া';

        markers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(geo.latitude, geo.longitude),
            infoWindow: InfoWindow(
              title: '৳ $rent/মাস',
              snippet: title,
              onTap: () {
                try {
                  final post = ToLetPost.fromMap(doc.id, data);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DetailsScreen(post: post),
                    ),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('পোস্ট লোড করতে ব্যর্থ: $e')),
                  );
                }
              },
            ),
          ),
        );
      }

      if (mounted) {
        setState(() {
          _markers = markers;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('পোস্ট লোড করতে ব্যর্থ: $e')));
      }
    }
  }

  void _centerOnUserLocation() {
    if (_controller != null) {
      _controller!.animateCamera(
        CameraUpdate.newLatLngZoom(_lastKnownPosition, 14),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: const Text(
          'আশেপাশের বাসা',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Badge(
                label: Text('${_markers.length}'),
                backgroundColor: Colors.red.shade600,
                child: IconButton(
                  icon: const Icon(Icons.location_on),
                  onPressed: _loadPosts,
                  tooltip: 'রিফ্রেশ করুন',
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('বাসা লোড হচ্ছে...'),
                ],
              ),
            )
          : GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _lastKnownPosition,
                zoom: 12,
              ),
              onMapCreated: (c) => _controller = c,
              myLocationEnabled: true,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: true,
              markers: _markers,
            ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            onPressed: _loadPosts,
            heroTag: 'refresh',
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0F172A),
            tooltip: 'রিফ্রেশ করুন',
            child: const Icon(Icons.refresh),
          ),
          const SizedBox(height: 8),
          FloatingActionButton(
            onPressed: _centerOnUserLocation,
            heroTag: 'center',
            backgroundColor: const Color(0xFF0F172A),
            foregroundColor: Colors.white,
            tooltip: 'আপনার অবস্থান',
            child: const Icon(Icons.my_location),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}
