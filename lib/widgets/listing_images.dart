import 'dart:io';

import 'package:flutter/material.dart';

import '../core/localization/app_language.dart';
import '../models/listing_cover_frame.dart';
import '../theme/app_colors.dart';
import '../services/cloudinary_service.dart';

bool isRemoteListingMedia(String source) {
  final uri = Uri.tryParse(source);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

ImageProvider<Object> listingImageProvider(String source) =>
    isRemoteListingMedia(source)
    ? NetworkImage(source)
    : FileImage(File(source));

class ListingImage extends StatelessWidget {
  const ListingImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.frame,
    this.cacheWidth,
    this.allowLocal = false,
  });

  final String source;
  final BoxFit fit;
  final ListingCoverFrame? frame;
  final int? cacheWidth;
  final bool allowLocal;

  @override
  Widget build(BuildContext context) {
    const unavailable = Center(
      child: Icon(
        Icons.broken_image_outlined,
        size: 33,
        color: AppColors.navInactive,
      ),
    );
    if (!allowLocal && !isRemoteListingMedia(source)) return unavailable;
    final image = Image(
      image: ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        listingImageProvider(
          CloudinaryService.optimizedUrl(source, width: cacheWidth),
        ),
      ),
      fit: frame == null ? fit : BoxFit.fill,
      errorBuilder: (_, _, _) => unavailable,
    );
    final crop = frame;
    if (crop == null) return image;

    return ClipRect(
      child: FittedBox(
        fit: fit,
        child: SizedBox(
          width: 320,
          height: 320 / ListingCoverFrame.aspectRatio,
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth / crop.width;
              final height = box.maxHeight / crop.height;
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    left: -crop.left * width,
                    top: -crop.top * height,
                    width: width,
                    height: height,
                    child: image,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class ListingPhotoGallery extends StatefulWidget {
  const ListingPhotoGallery({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.allowLocal = false,
  });

  final List<String> images;
  final int initialIndex;
  final bool allowLocal;

  @override
  State<ListingPhotoGallery> createState() => _ListingPhotoGalleryState();
}

class _ListingPhotoGalleryState extends State<ListingPhotoGallery> {
  late int _active = widget.initialIndex;
  late final _pages = PageController(initialPage: widget.initialIndex);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _changePage(int index) {
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0D17),
      appBar: AppBar(
        foregroundColor: Colors.white,
        backgroundColor: const Color(0xFF0F0D17),
        title: Text('${_active + 1} / ${widget.images.length}'),
      ),
      bottomNavigationBar: widget.images.length > 1
          ? SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: context.tr('Previous photo', 'আগের ছবি'),
                    color: Colors.white,
                    onPressed: _active > 0
                        ? () => _changePage(_active - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text(
                    '${_active + 1} / ${widget.images.length}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  IconButton(
                    tooltip: context.tr('Next photo', 'পরের ছবি'),
                    color: Colors.white,
                    onPressed: _active < widget.images.length - 1
                        ? () => _changePage(_active + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        child: PageView.builder(
          controller: _pages,
          itemCount: widget.images.length,
          onPageChanged: (index) => setState(() => _active = index),
          itemBuilder: (context, index) => Semantics(
            label: context.tr('Full photo', 'পূর্ণ ছবি'),
            child: InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: ListingImage(
                  source: widget.images[index],
                  cacheWidth: 1080,
                  fit: BoxFit.contain,
                  allowLocal: widget.allowLocal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
