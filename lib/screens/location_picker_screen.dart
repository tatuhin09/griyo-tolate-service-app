import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../core/localization/app_language.dart';
import '../core/maps/barikoi_config.dart';
import '../core/maps/listing_pins.dart';
import '../theme/app_colors.dart';
import '../widgets/griyo_map_layer.dart';

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    this.initialLocation,
    this.initialAddress = '',
    this.choosingSearchArea = false,
    this.serviceAreaHint,
  });

  final LatLng? initialLocation;
  final String initialAddress;
  final bool choosingSearchArea;
  final String? serviceAreaHint;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class LocationResult {
  const LocationResult(this.latLng, this.address);

  final LatLng latLng;
  final String? address;
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const _dhaka = LatLng(23.8103, 90.4125);

  final _mapController = GriyoMapController();
  late LatLng? _pickedPoint = widget.initialLocation;
  LatLng? _viewCenter;
  bool _locating = false;
  bool _confirming = false;
  bool _mapReady = false;
  int _selection = 0;

  Future<void> _locate() async {
    if (_locating || _confirming) return;
    final selection = _selection;
    setState(() => _locating = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw StateError('Location unavailable');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted || selection != _selection || _confirming) return;
      final location = LatLng(position.latitude, position.longitude);
      _viewCenter = location;
      if (widget.serviceAreaHint != null) _pickedPoint = location;
      _mapController.move(location, 18);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Current location is unavailable. You can still choose a place on the map.',
              'বর্তমান অবস্থান পাওয়া যায়নি। ম্যাপে ট্যাপ করে জায়গা বেছে নিন।',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _confirmLocation() async {
    final point = _pickedPoint;
    if (!_mapReady || point == null || _confirming) return;
    setState(() => _confirming = true);
    final oldAddress = widget.initialAddress.trim();
    final address = widget.choosingSearchArea
        ? null
        : point == widget.initialLocation && oldAddress.isNotEmpty
        ? oldAddress
        : await BarikoiConfig.addressFor(point);
    if (mounted) Navigator.pop(context, LocationResult(point, address));
  }

  @override
  Widget build(BuildContext context) {
    final point = _pickedPoint;
    return PopScope(
      canPop: !_confirming,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.choosingSearchArea
                ? context.tr('Choose a preferred area', 'পছন্দের এলাকা বাছুন')
                : context.tr('Set the property pin', 'বাসার পিন বসান'),
          ),
          actions: [
            IconButton(
              tooltip: widget.serviceAreaHint == null
                  ? context.tr('Center on my location', 'আমার অবস্থানে যান')
                  : context.tr('Use my location', 'আমার অবস্থান ব্যবহার করুন'),
              icon: const Icon(Icons.my_location_rounded),
              onPressed: _locating || _confirming ? null : _locate,
            ),
          ],
        ),
        body: GriyoMapView(
          controller: _mapController,
          initialCenter: _viewCenter ?? point ?? _dhaka,
          initialZoom: point == null ? 15 : 18,
          pins: [
            if (point != null)
              GriyoMapPin(point: point, kind: ListingPinKind.picker),
          ],
          onReadinessChanged: (ready) {
            setState(() => _mapReady = ready);
            final center = _viewCenter;
            if (ready && center != null) _mapController.move(center, 18);
          },
          onTap: (point) {
            if (_confirming) return;
            setState(() {
              _selection++;
              _pickedPoint = point;
            });
          },
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Material(
            color: AppColors.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.serviceAreaHint ??
                        (widget.choosingSearchArea
                            ? context.tr(
                                'Tap the area where you want a home. Only an approximate area is saved.',
                                'যেখানে বাসা চান সেখানে ট্যাপ করুন। শুধু আনুমানিক এলাকা সেভ হবে।',
                              )
                            : point == null
                            ? context.tr(
                                'Zoom in and tap the building or entrance.',
                                'জুম করে ভবন বা প্রবেশপথের ওপর ট্যাপ করুন।',
                              )
                            : context.tr(
                                'Check that the tip of the pin touches the building.',
                                'পিনের ডগা ভবনের ওপর আছে কি না দেখুন।',
                              )),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: !_mapReady || point == null || _confirming
                        ? null
                        : _confirmLocation,
                    child: _confirming
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            widget.choosingSearchArea
                                ? context.tr(
                                    'Confirm area',
                                    'এলাকা নিশ্চিত করুন',
                                  )
                                : context.tr(
                                    'Confirm this pin',
                                    'এই পিনটি নিশ্চিত করুন',
                                  ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
