import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tolet_app/services/cloudinary_service.dart';

void main() {
  const base = 'https://res.cloudinary.com/griyo/image/upload/';
  const photo = '${base}v123/home.jpg';

  test('optimizes Cloudinary delivery without modifying other URLs', () {
    expect(
      CloudinaryService.optimizedUrl(photo, width: 600),
      '${base}f_auto,q_auto,w_600,c_limit/v123/home.jpg',
    );
    expect(
      CloudinaryService.optimizedUrl(photo, width: 600, height: 300),
      '${base}f_auto,q_auto,w_600,h_300,c_limit/v123/home.jpg',
    );
    for (final url in [
      '${base}w_600/v123/home.jpg',
      'https://example.test/v123/home.jpg',
      'https://res.cloudinary.com/griyo/video/upload/v123/tour.mp4',
    ]) {
      expect(CloudinaryService.optimizedUrl(url, width: 600), url);
    }
  });

  test(
    'parallel batch preserves photo order and records failed paths',
    () async {
      final first = Completer<String?>();
      final upload = CloudinaryService.uploadMultipleImagesDetailed(
        ['cover', 'unreadable', 'third'],
        upload: (path) async => switch (path) {
          'cover' => await first.future,
          'third' => '${base}v123/third.jpg',
          _ => null,
        },
      );
      await Future<void>.delayed(Duration.zero);
      first.complete(photo);
      final result = await upload;
      expect(result.urls, [photo, '${base}v123/third.jpg']);
      expect(result.failedPaths, ['unreadable']);
      expect(result.hasFailures, isTrue);
      expect(result.uploadedByPath['cover'], photo);
    },
  );

  test(
    'missing local photo is returned as a failure without an upload',
    () async {
      final result = await CloudinaryService.uploadMultipleImagesDetailed([
        '/nonexistent-griyo-fixture/missing.jpg',
      ]);
      expect(result.urls, isEmpty);
      expect(result.failedPaths, hasLength(1));
    },
  );
}
