import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as maplibre;
import 'package:url_launcher/url_launcher.dart';

import '../core/localization/app_language.dart';
import '../core/maps/barikoi_config.dart';
import '../core/maps/listing_pins.dart';
import '../theme/app_colors.dart';

class GriyoMapController {
  maplibre.MapLibreMapController? _native;

  void move(LatLng point, double zoom) => _moveCamera(
    maplibre.CameraUpdate.newLatLngZoom(_nativePoint(point), zoom),
  );

  void fitListings(Iterable<LatLng> points) {
    final iterator = points.iterator;
    if (!iterator.moveNext()) return;

    final first = iterator.current;
    var south = first.latitude;
    var north = south;
    var west = first.longitude;
    var east = west;
    while (iterator.moveNext()) {
      final point = iterator.current;
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }
    if (north - south < 0.0001 && east - west < 0.0001) {
      move(first, 17);
      return;
    }

    _moveCamera(
      maplibre.CameraUpdate.newLatLngBounds(
        maplibre.LatLngBounds(
          southwest: maplibre.LatLng(south, west),
          northeast: maplibre.LatLng(north, east),
        ),
        left: 38,
        top: 158,
        right: 38,
        bottom: 64,
      ),
    );
  }

  void _moveCamera(maplibre.CameraUpdate update) {
    final native = _native;
    if (native == null) return;
    unawaited(
      native
          .moveCamera(update)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
  }
}

maplibre.LatLng _nativePoint(LatLng point) =>
    maplibre.LatLng(point.latitude, point.longitude);

class GriyoMapPin {
  const GriyoMapPin({
    required this.point,
    required this.kind,
    this.label = '',
    this.selected = false,
    this.onTap,
  });

  final LatLng point;
  final ListingPinKind kind;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
}

class GriyoMapView extends StatefulWidget {
  const GriyoMapView({
    super.key,
    required this.controller,
    required this.initialCenter,
    required this.initialZoom,
    this.pins = const [],
    this.tappablePins = false,
    this.onReadinessChanged,
    this.onTap,
    this.attributionBottom = 12,
  });

  final GriyoMapController controller;
  final LatLng initialCenter;
  final double initialZoom;
  final List<GriyoMapPin> pins;
  final bool tappablePins;
  final ValueChanged<bool>? onReadinessChanged;
  final ValueChanged<LatLng>? onTap;
  final double attributionBottom;

  @override
  State<GriyoMapView> createState() => _GriyoMapViewState();
}

class _GriyoMapViewState extends State<GriyoMapView> {
  static const _sourceId = 'griyo-listings-source';
  static const _layerId = 'griyo-listings';
  static const _locationLayerId = 'griyo-location';

  final _imageIds = <(ListingPinKind, String, bool), String>{};
  Map<String, VoidCallback> _actions = {};
  int _nextFeatureId = 0;
  int _attempt = 0;
  Timer? _timeout;
  bool _ready = false;
  bool _failed = false;
  bool _updating = false;
  bool _pendingUpdate = false;

  bool get _supportsNativeMap =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _startTimeout();
  }

  void _startTimeout() {
    if (!_supportsNativeMap || !BarikoiConfig.isConfigured) return;
    _timeout = Timer(const Duration(seconds: 22), () {
      if (mounted && !_ready) _markFailed();
    });
  }

  @override
  void didUpdateWidget(GriyoMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pins != widget.pins) unawaited(_refreshPins());
  }

  void _retry() {
    _timeout?.cancel();
    if (_ready) widget.onReadinessChanged?.call(false);
    setState(() {
      _attempt++;
      _ready = false;
      _failed = false;
      _actions = {};
      _imageIds.clear();
      widget.controller._native = null;
    });
    _startTimeout();
  }

  Future<void> _initialize(maplibre.MapLibreMapController controller) async {
    try {
      await controller.addGeoJsonSource(_sourceId, _geoJson(const []));
      await controller.addSymbolLayer(
        _sourceId,
        _layerId,
        const maplibre.SymbolLayerProperties(
          iconImage: ['get', 'image'],
          iconAnchor: 'bottom',
          iconAllowOverlap: true,
          iconPitchAlignment: 'viewport',
          iconRotationAlignment: 'viewport',
          symbolSortKey: ['get', 'priority'],
        ),
        filter: const [
          '==',
          ['get', 'location'],
          false,
        ],
      );
      await controller.addSymbolLayer(
        _sourceId,
        _locationLayerId,
        const maplibre.SymbolLayerProperties(
          iconImage: ['get', 'image'],
          iconAnchor: 'center',
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        filter: const [
          '==',
          ['get', 'location'],
          true,
        ],
        enableInteraction: false,
      );
      if (!_isCurrent(controller)) return;
      _timeout?.cancel();
      setState(() {
        _ready = true;
        _failed = false;
      });
      widget.onReadinessChanged?.call(true);
      await _refreshPins();
    } catch (_) {
      if (_isCurrent(controller)) _markFailed();
    }
  }

  void _markFailed() {
    final wasReady = _ready;
    _timeout?.cancel();
    setState(() {
      _ready = false;
      _failed = true;
    });
    if (wasReady) widget.onReadinessChanged?.call(false);
  }

  bool _isCurrent(maplibre.MapLibreMapController controller) =>
      mounted && widget.controller._native == controller;

  Future<void> _refreshPins() async {
    if (!_ready) return;
    _pendingUpdate = true;
    if (_updating) return;

    _updating = true;
    try {
      while (_pendingUpdate && mounted && _ready) {
        final controller = widget.controller._native;
        if (controller == null) return;
        _pendingUpdate = false;
        try {
          await _writePins(controller);
        } catch (_) {
          if (_isCurrent(controller)) {
            _markFailed();
            return;
          }
        }
      }
    } finally {
      _updating = false;
    }
  }

  Future<void> _writePins(maplibre.MapLibreMapController controller) async {
    final pins = widget.pins;
    final features = <Map<String, Object>>[];
    final actions = <String, VoidCallback>{};
    for (final pin in pins) {
      if (!_isCurrent(controller) || _pendingUpdate) return;
      final appearance = (pin.kind, pin.label, pin.selected);
      var imageId = _imageIds[appearance];
      if (imageId == null) {
        imageId = 'griyo-pin-${_imageIds.length}';
        final bytes = await _drawPin(pin);
        if (!_isCurrent(controller)) return;
        await controller.addImage(imageId, bytes);
        if (!_isCurrent(controller)) return;
        _imageIds[appearance] = imageId;
      }
      final id = ++_nextFeatureId;
      if (pin.onTap != null) actions['$id'] = pin.onTap!;
      features.add({
        'type': 'Feature',
        'id': id,
        'properties': {
          'id': id,
          'image': imageId,
          'priority': pin.selected ? 1 : 0,
          'location': pin.kind == ListingPinKind.currentLocation,
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [pin.point.longitude, pin.point.latitude],
        },
      });
    }
    if (!_isCurrent(controller) || _pendingUpdate) return;
    await controller.setGeoJsonSource(_sourceId, _geoJson(features));
    if (_isCurrent(controller)) _actions = actions;
  }

  Map<String, Object> _geoJson(List<Map<String, Object>> features) => {
    'type': 'FeatureCollection',
    'features': features,
  };

  @override
  void dispose() {
    _timeout?.cancel();
    widget.controller._native = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = BarikoiConfig.styleUri;
    if (style == null || !_supportsNativeMap) {
      return _MapStatus(
        label: style == null
            ? context.tr(
                'Barikoi map is not configured.',
                'Barikoi ম্যাপ এখনো সেট করা হয়নি।',
              )
            : context.tr(
                'Map is available on Android, iOS and web.',
                'ম্যাপ Android, iOS ও ওয়েবে দেখা যাবে।',
              ),
      );
    }

    final attempt = _attempt;
    return Stack(
      fit: StackFit.expand,
      children: [
        maplibre.MapLibreMap(
          key: ValueKey(attempt),
          styleString: style.toString(),
          initialCameraPosition: maplibre.CameraPosition(
            target: _nativePoint(widget.initialCenter),
            zoom: widget.initialZoom,
          ),
          minMaxZoomPreference: const maplibre.MinMaxZoomPreference(3, 22),
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          compassEnabled: false,
          annotationOrder: const [],
          foregroundLoadColor: AppColors.primarySoft,
          attributionButtonMargins: math.Point(
            10,
            widget.attributionBottom + 26,
          ),
          onMapCreated: (controller) {
            if (!mounted || attempt != _attempt) return;
            widget.controller._native = controller;
            controller.onFeatureTapped.add((_, _, id, layer, _) {
              if (_isCurrent(controller) && layer == _layerId) {
                _actions[id]?.call();
              }
            });
          },
          onStyleLoadedCallback: () {
            final controller = widget.controller._native;
            if (controller != null && attempt == _attempt) {
              unawaited(_initialize(controller));
            }
          },
          onMapClick: (_, point) {
            if (_ready && !_failed && attempt == _attempt) {
              widget.onTap?.call(LatLng(point.latitude, point.longitude));
            }
          },
        ),
        if (_failed)
          _MapStatus(
            label: context.tr(
              'Could not load the Barikoi map.',
              'Barikoi ম্যাপ লোড করা যায়নি।',
            ),
            onRetry: _retry,
          )
        else if (!_ready)
          const IgnorePointer(
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (_ready && !_failed)
          Positioned(
            right: 8,
            bottom: widget.attributionBottom,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => launchUrl(Uri.https('barikoi.com')),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  child: Text('© Barikoi', style: TextStyle(fontSize: 11)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MapStatus extends StatelessWidget {
  const _MapStatus({required this.label, this.onRetry});

  final String label;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.primarySoft,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.map_outlined,
                size: 32,
                color: AppColors.primary,
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: Text(context.tr('Try again', 'আবার চেষ্টা করুন')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<Uint8List> _drawPin(GriyoMapPin pin) async {
  final color = pin.kind.color;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  late final int width;
  late final int height;

  if (pin.kind == ListingPinKind.currentLocation) {
    width = height = 24;
    canvas.drawCircle(const Offset(12, 12), 11, paint..color = Colors.white);
    canvas.drawCircle(const Offset(12, 12), 8, paint..color = color);
  } else {
    final icon = pin.kind.icon;
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          color: Colors.white,
          fontSize: pin.label.isEmpty ? 20 : 16,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final label = TextPainter(
      text: TextSpan(
        text: pin.label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 120);

    width = (pin.label.isEmpty ? 40 : 42 + label.width).ceil();
    height = 46;
    final center = width / 2;
    final pointer = ui.Path()
      ..moveTo(center - 10, 31)
      ..lineTo(center, height.toDouble())
      ..lineTo(center + 10, 31)
      ..close();
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(2, 2, width - 2, 37),
      const Radius.circular(12),
    );
    canvas.drawPath(pointer, paint..color = Colors.white);
    canvas.drawPath(
      ui.Path()
        ..moveTo(center - 7, 32)
        ..lineTo(center, height - 2)
        ..lineTo(center + 7, 32)
        ..close(),
      paint..color = color,
    );
    canvas.drawRRect(
      body.inflate(pin.selected ? 2 : 1),
      paint..color = pin.selected ? AppColors.textDark : Colors.white,
    );
    canvas.drawRRect(body, paint..color = color);
    glyph.paint(
      canvas,
      Offset(
        pin.label.isEmpty ? center - glyph.width / 2 : 10,
        (39 - glyph.height) / 2,
      ),
    );
    if (pin.label.isNotEmpty) {
      label.paint(canvas, Offset(31, (39 - label.height) / 2));
    }
    glyph.dispose();
    label.dispose();
  }

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
