import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../models/listing_cover_frame.dart';
import '../theme/app_colors.dart';
import '../widgets/listing_images.dart';

class ListingCoverEditor extends StatefulWidget {
  const ListingCoverEditor({
    super.key,
    required this.source,
    this.initialFrame,
  });

  final String source;
  final ListingCoverFrame? initialFrame;

  @override
  State<ListingCoverEditor> createState() => _ListingCoverEditorState();
}

class _ListingCoverEditorState extends State<ListingCoverEditor> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_readSize, onError: _onError);
  double? _sourceAspect;
  double _zoom = 1;
  Offset _center = const Offset(.5, .5);
  Offset _centerAtStart = Offset.zero;
  Offset _touchAtStart = Offset.zero;
  double _zoomAtStart = 1;
  bool _imageError = false;

  double get _baseWidth =>
      math.min(1, ListingCoverFrame.aspectRatio / _sourceAspect!);
  double get _baseHeight =>
      math.min(1, _sourceAspect! / ListingCoverFrame.aspectRatio);

  ListingCoverFrame get _frame {
    final width = _baseWidth / _zoom;
    final height = _baseHeight / _zoom;
    return ListingCoverFrame(
      left: (_center.dx - width / 2).clamp(0, 1 - width).toDouble(),
      top: (_center.dy - height / 2).clamp(0, 1 - height).toDouble(),
      width: width,
      height: height,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    final stream = listingImageProvider(
      widget.source,
    ).resolve(createLocalImageConfiguration(context));
    _stream = stream;
    stream.addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _readSize(ImageInfo info, bool synchronous) {
    final aspect = info.image.width / info.image.height;
    info.dispose();
    if (!mounted || _sourceAspect != null) return;
    setState(() {
      _sourceAspect = aspect;
      final frame = widget.initialFrame;
      if (frame != null) {
        _zoom = (_baseWidth / frame.width).clamp(1, 3).toDouble();
        _center = Offset(
          frame.left + frame.width / 2,
          frame.top + frame.height / 2,
        );
      }
    });
  }

  void _onError(Object error, StackTrace? stack) {
    if (mounted) setState(() => _imageError = true);
  }

  void _scale(ScaleUpdateDetails details, Size size) {
    setState(() {
      _zoom = (_zoomAtStart * details.scale).clamp(1, 3).toDouble();
      final delta = details.localFocalPoint - _touchAtStart;
      _center =
          _centerAtStart -
          Offset(
            delta.dx * (_baseWidth / _zoom) / size.width,
            delta.dy * (_baseHeight / _zoom) / size.height,
          );
      final crop = _frame;
      _center = Offset(crop.left + crop.width / 2, crop.top + crop.height / 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _sourceAspect != null;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Frame the cover', 'কভার সাজান'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              context.tr(
                'Drag or pinch to choose the part renters see first. They can still open the full photo.',
                'টেনে বা জুম করে কভারের অংশ বাছুন। ছবিতে ট্যাপ করলে পুরো ছবিই দেখা যাবে।',
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: ListingCoverFrame.aspectRatio,
                child: ColoredBox(
                  color: AppColors.primaryLight,
                  child: _imageError
                      ? Center(
                          child: Text(
                            context.tr(
                              'The photo could not be loaded.',
                              'ছবিটি লোড করা যায়নি।',
                            ),
                          ),
                        )
                      : !hasPhoto
                      ? const Center(child: CircularProgressIndicator())
                      : LayoutBuilder(
                          builder: (context, box) => GestureDetector(
                            onScaleStart: (details) {
                              final crop = _frame;
                              _centerAtStart = Offset(
                                crop.left + crop.width / 2,
                                crop.top + crop.height / 2,
                              );
                              _touchAtStart = details.localFocalPoint;
                              _zoomAtStart = _zoom;
                            },
                            onScaleUpdate: (details) => _scale(
                              details,
                              Size(box.maxWidth, box.maxHeight),
                            ),
                            child: ListingImage(
                              source: widget.source,
                              frame: _frame,
                              allowLocal: true,
                            ),
                          ),
                        ),
                ),
              ),
            ),
            if (hasPhoto) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.zoom_out),
                  Expanded(
                    child: Slider(
                      value: _zoom,
                      min: 1,
                      max: 3,
                      onChanged: (zoom) => setState(() => _zoom = zoom),
                    ),
                  ),
                  const Icon(Icons.zoom_in),
                ],
              ),
              TextButton(
                onPressed: () => setState(() {
                  _zoom = 1;
                  _center = const Offset(.5, .5);
                }),
                child: Text(context.tr('Reset framing', 'কভার আগের মতো করুন')),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton(
          onPressed: hasPhoto ? () => Navigator.pop(context, _frame) : null,
          child: Text(context.tr('Use this cover', 'এই কভার ব্যবহার করুন')),
        ),
      ),
    );
  }
}
