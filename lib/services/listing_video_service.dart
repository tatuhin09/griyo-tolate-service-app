import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';

class ListingVideoService {
  ListingVideoService._();

  static const clipSeconds = 90;
  static const maxUploadBytes = 40 * 1000 * 1000;

  // Older Android transcoder parameters express offsets as 32-bit microseconds.
  static const _maxSource = Duration(minutes: 30);

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<Duration> readDuration(File source) async {
    final metadata = await VideoCompress.getMediaInfo(
      source.path,
    ).timeout(const Duration(seconds: 15));
    final milliseconds = metadata.duration;
    if (milliseconds == null || !milliseconds.isFinite || milliseconds <= 0) {
      throw const FormatException('Unreadable video');
    }
    final duration = Duration(milliseconds: milliseconds.round());
    if (duration > _maxSource) throw const ListingVideoTooLong();
    return duration;
  }

  static Future<File> prepare({
    required File source,
    required Duration sourceDuration,
    required int startSeconds,
    required ValueChanged<double> onProgress,
    required bool Function() isCancelled,
  }) async {
    final trimming = sourceDuration > const Duration(seconds: clipSeconds);
    final trimFromEnd =
        (sourceDuration.inMilliseconds / 1000).ceil() -
        startSeconds -
        clipSeconds;
    // The Android plugin passes an offset from the end to TrimDataSource;
    // AVFoundation takes a clip duration instead.
    final lengthArgument = !trimming
        ? null
        : defaultTargetPlatform == TargetPlatform.android
        ? trimFromEnd.clamp(0, sourceDuration.inSeconds)
        : clipSeconds;

    final elapsed = Stopwatch()..start();
    final subscription = VideoCompress.compressProgress$.subscribe((progress) {
      if (progress.isFinite) {
        onProgress(progress.floor().clamp(0, 100) / 100);
      }
    });
    try {
      for (final quality in [
        VideoQuality.Res1280x720Quality,
        VideoQuality.Res960x540Quality,
      ]) {
        if (isCancelled()) throw const FormatException('Cancelled video');
        final remaining = const Duration(minutes: 3) - elapsed.elapsed;
        if (remaining <= Duration.zero) {
          throw TimeoutException('Video preparation');
        }
        onProgress(0);
        final info = await VideoCompress.compressVideo(
          source.path,
          quality: quality,
          deleteOrigin: false,
          includeAudio: true,
          startTime: trimming ? startSeconds : null,
          duration: lengthArgument,
        ).timeout(remaining);
        final output = info?.file;
        if (output == null) continue;
        if (output.path == source.path) {
          throw const FormatException('Compression returned the original');
        }
        var usable = false;
        try {
          final bytes = await output.length();
          final duration = info?.duration;
          usable =
              !isCancelled() &&
              bytes > 0 &&
              bytes <= maxUploadBytes &&
              duration != null &&
              duration.isFinite &&
              duration > 0 &&
              duration <= clipSeconds * 1000 + 150;
          if (usable) return output;
        } finally {
          if (!usable) await removeTemporary(output);
        }
      }
      throw const FormatException('Video could not fit the upload limit');
    } on TimeoutException {
      await cancel();
      rethrow;
    } finally {
      subscription.unsubscribe();
    }
  }

  static Future<void> cancel() async {
    try {
      await VideoCompress.cancelCompression().timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      // If the encoder already finished, the caller will discard its output.
    }
  }

  static Future<void> removeTemporary(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // The native cache may already have removed the temporary file.
    }
  }
}

class ListingVideoTooLong implements Exception {
  const ListingVideoTooLong();
}
