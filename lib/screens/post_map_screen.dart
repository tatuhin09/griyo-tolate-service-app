import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// PostMapScreen — show a single post's location
///
/// Opened from DetailsScreen when a user taps the map icon.
/// Shows one marker for that post's pinned location with rent info.
///
/// Usage from DetailsScreen (e.g. an IconButton in the AppBar):
///
/// IconButton(
///   icon: const Icon(Icons.map_outlined),
///   onPressed: () {
///     Navigator.push(context, MaterialPageRoute(
///       builder: (_) => PostMapScreen(
///         latitude: post.geoLocation.latitude,
///         longitude: post.geoLocation.longitude,
///         title: post.title,
///         rentLabel: '৳ ${post.rent}/মাস',
///       ),
///     ));
///   },
/// )
class PostMapScreen extends StatefulWidget {
  final double latitude;
  final double longitude;
  final String title;
  final String rentLabel; // e.g. "৳ 50000/মাস"

  const PostMapScreen({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.title,
    required this.rentLabel,
  });

  @override
  State<PostMapScreen> createState() => _PostMapScreenState();
}

class _PostMapScreenState extends State<PostMapScreen> {
  late GoogleMapController _controller;
  late LatLng _point;

  @override
  void initState() {
    super.initState();
    _point = LatLng(widget.latitude, widget.longitude);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16, top: 8, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                widget.rentLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
      body: GoogleMap(
        initialCameraPosition: CameraPosition(target: _point, zoom: 16),
        onMapCreated: (c) => _controller = c,
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        zoomControlsEnabled: true,
        mapToolbarEnabled: true,
        markers: {
          Marker(
            markerId: const MarkerId('post'),
            position: _point,
            infoWindow: InfoWindow(
              title: widget.rentLabel,
              snippet: widget.title,
            ),
          ),
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          _controller.animateCamera(CameraUpdate.newLatLngZoom(_point, 16));
        },
        backgroundColor: const Color(0xFF0F172A),
        tooltip: 'বাড়ির অবস্থানে ফোকাস করুন',
        child: const Icon(Icons.center_focus_strong, color: Colors.white),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
