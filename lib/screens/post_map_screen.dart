import 'package:flutter/material.dart';

import '../core/maps/listing_pins.dart';
import '../theme/app_colors.dart';
import 'package:latlong2/latlong.dart';

import '../widgets/griyo_map_layer.dart';

class PostMapScreen extends StatefulWidget {
  final double latitude;
  final double longitude;
  final String title;
  final String rentLabel;
  final ListingPinKind pinKind;
  final String? location;
  final String? imageUrl;

  const PostMapScreen({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.title,
    required this.rentLabel,
    this.pinKind = ListingPinKind.other,
    this.location,
    this.imageUrl,
  });

  @override
  State<PostMapScreen> createState() => _PostMapScreenState();
}

class _PostMapScreenState extends State<PostMapScreen> {
  final _mapController = GriyoMapController();

  late final LatLng _propertyLocation;

  @override
  void initState() {
    super.initState();

    _propertyLocation = LatLng(widget.latitude, widget.longitude);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ─────────────────────────────────────────
          // FULL SCREEN MAP
          // ─────────────────────────────────────────
          Positioned.fill(
            child: GriyoMapView(
              controller: _mapController,
              initialCenter: _propertyLocation,
              initialZoom: 17,
              attributionBottom: 215,
              pins: [
                GriyoMapPin(
                  point: _propertyLocation,
                  kind: widget.pinKind,
                  label: widget.rentLabel,
                  selected: true,
                ),
              ],
            ),
          ),

          // ─────────────────────────────────────────
          // TOP HEADER
          // ─────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    _circleButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 15,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                widget.location ?? 'Property Location',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─────────────────────────────────────────
          // RECENTER BUTTON
          // ─────────────────────────────────────────
          Positioned(
            right: 16,
            bottom: 235,
            child: _circleButton(
              icon: Icons.my_location_rounded,
              onTap: _centerProperty,
            ),
          ),

          // ─────────────────────────────────────────
          // PROPERTY CARD
          // ─────────────────────────────────────────
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 16),
              child: _buildPropertyCard(),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────
  // PROPERTY CARD
  // ───────────────────────────────────────────────

  Widget _buildPropertyCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 25,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // PROPERTY IMAGE
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 105,
              height: 125,
              child:
                  widget.imageUrl != null && widget.imageUrl!.trim().isNotEmpty
                  ? Image.network(
                      widget.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) {
                        return _imagePlaceholder();
                      },
                    )
                  : _imagePlaceholder(),
            ),
          ),

          const SizedBox(width: 13),

          // PROPERTY INFO
          Expanded(
            child: SizedBox(
              height: 125,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF172033),
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.location_on_outlined,
                          size: 17,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 5),

                  if (widget.location != null)
                    Text(
                      widget.location!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                  const Spacer(),

                  Text(
                    widget.rentLabel,
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Container(
                    height: 35,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: Text(
                        'Pinned Location',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────
  // IMAGE PLACEHOLDER
  // ───────────────────────────────────────────────

  Widget _imagePlaceholder() {
    return Container(
      color: AppColors.surfaceMuted,
      child: const Center(
        child: Icon(
          Icons.home_work_outlined,
          color: AppColors.textLight,
          size: 34,
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────
  // BUTTON
  // ───────────────────────────────────────────────

  Widget _circleButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      elevation: 5,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(icon, color: const Color(0xFF172033), size: 23),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────
  // CENTER PROPERTY
  // ───────────────────────────────────────────────

  void _centerProperty() {
    _mapController.move(_propertyLocation, 16);
  }
}
