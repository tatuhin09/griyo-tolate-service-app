import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

/// Why an upload failed. Useful for showing a precise message to the user.
class CloudinaryUploadException implements Exception {
  const CloudinaryUploadException(this.code, [this.statusCode]);

  /// One of: file_missing, file_too_large, network, timeout, rejected,
  /// bad_response.
  final String code;
  final int? statusCode;

  @override
  String toString() =>
      'CloudinaryUploadException($code${statusCode == null ? '' : ', $statusCode'})';
}

/// Result of a multi-image upload that keeps track of failures.
class CloudinaryBatchResult {
  const CloudinaryBatchResult({
    required this.urls,
    required this.failedPaths,
    required this.uploadedByPath,
  });

  /// Uploaded HTTPS URLs, in the same order as the input paths.
  final List<String> urls;

  /// Input paths that could not be uploaded after retries.
  final List<String> failedPaths;

  final Map<String, String> uploadedByPath;

  bool get hasFailures => failedPaths.isNotEmpty;
}

class CloudinaryService {
  static const String cloudName = 's19l3n07';
  static const String uploadPreset = 'tolet_app_preset';

  static const videoUploadPreset = String.fromEnvironment(
    'CLOUDINARY_VIDEO_UPLOAD_PRESET',
    defaultValue: uploadPreset,
  );

  static const int maxImageBytes = 10 * 1024 * 1024;
  static const int maxVideoBytes = 100 * 1024 * 1024;
  static const int _attempts = 3;
  static const int _parallelUploads = 3;

  /// Same behavior as before: returns the HTTPS URL, or null on failure.
  static Future<String?> uploadImage(String filePath) =>
      _uploadOrNull(filePath, resource: 'image', preset: uploadPreset);

  static Future<String?> uploadListingVideo(String filePath) =>
      _uploadOrNull(filePath, resource: 'video', preset: videoUploadPreset);

  /// Like [uploadImage] but throws a [CloudinaryUploadException] so the UI can
  /// tell "file too large" from "no internet".
  static Future<String> uploadImageOrThrow(String filePath) => _upload(
    filePath,
    resource: 'image',
    preset: uploadPreset,
    maxBytes: maxImageBytes,
  );

  static Future<String> uploadListingVideoOrThrow(String filePath) => _upload(
    filePath,
    resource: 'video',
    preset: videoUploadPreset,
    maxBytes: maxVideoBytes,
  );

  /// Uploads up to three images at the same time. Successful URLs keep the
  /// order of [filePaths]. Never throws.
  static Future<List<String>> uploadMultipleImages(
    List<String> filePaths,
  ) async => (await uploadMultipleImagesDetailed(filePaths)).urls;

  /// Same as [uploadMultipleImages] but also reports which files failed, so
  /// the caller can ask the user to retry instead of silently dropping photos.
  static Future<CloudinaryBatchResult> uploadMultipleImagesDetailed(
    List<String> filePaths, {
    Future<String?> Function(String) upload = uploadImage,
  }) async {
    final results = List<String?>.filled(filePaths.length, null);
    var next = 0;

    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= filePaths.length) return;
        results[index] = await upload(filePaths[index]);
      }
    }

    final workers = math.min(_parallelUploads, filePaths.length);
    await Future.wait(List.generate(workers, (_) => worker()));

    final urls = <String>[];
    final failed = <String>[];
    final uploaded = <String, String>{};
    for (var i = 0; i < filePaths.length; i++) {
      final url = results[i];
      if (url == null) {
        failed.add(filePaths[i]);
      } else {
        urls.add(url);
        uploaded[filePaths[i]] = url;
      }
    }
    return CloudinaryBatchResult(
      urls: List.unmodifiable(urls),
      failedPaths: List.unmodifiable(failed),
      uploadedByPath: Map.unmodifiable(uploaded),
    );
  }

  /// Adds Cloudinary delivery transformations (automatic format + quality and
  /// an optional size cap) to an existing Cloudinary URL. Cuts mobile data use
  /// a lot on slow connections. Non-Cloudinary or already transformed URLs are
  /// returned unchanged.
  static String optimizedUrl(String url, {int? width, int? height}) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'res.cloudinary.com' ||
        uri.pathSegments.length < 4 ||
        uri.pathSegments[1] != 'image' ||
        uri.pathSegments[2] != 'upload') {
      return url;
    }
    const marker = '/upload/';
    final index = url.indexOf(marker);
    if (index < 0) return url;
    final head = url.substring(0, index + marker.length);
    final rest = url.substring(index + marker.length);
    // A fresh upload URL continues with a version segment such as v1712345678.
    if (!RegExp(r'^v\d+/').hasMatch(rest)) return url;
    final parts = <String>[
      'f_auto',
      'q_auto',
      if (width != null && width > 0) 'w_$width',
      if (height != null && height > 0) 'h_$height',
      if ((width ?? 0) > 0 || (height ?? 0) > 0) 'c_limit',
    ];
    return '$head${parts.join(',')}/$rest';
  }

  static Future<String?> _uploadOrNull(
    String filePath, {
    required String resource,
    required String preset,
  }) async {
    try {
      return await _upload(
        filePath,
        resource: resource,
        preset: preset,
        maxBytes: resource == 'video' ? maxVideoBytes : maxImageBytes,
      );
    } on CloudinaryUploadException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  static Future<String> _upload(
    String filePath, {
    required String resource,
    required String preset,
    required int maxBytes,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const CloudinaryUploadException('file_missing');
    }
    if (await file.length() > maxBytes) {
      throw const CloudinaryUploadException('file_too_large');
    }

    CloudinaryUploadException? last;
    for (var attempt = 1; attempt <= _attempts; attempt++) {
      try {
        return await _send(filePath, resource: resource, preset: preset);
      } on CloudinaryUploadException catch (error) {
        last = error;
        final retryable =
            error.code == 'network' ||
            error.code == 'timeout' ||
            (error.code == 'rejected' &&
                (error.statusCode == 429 || (error.statusCode ?? 0) >= 500));
        if (!retryable || attempt == _attempts) break;
        await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
      }
    }
    throw last ?? const CloudinaryUploadException('network');
  }

  static Future<String> _send(
    String filePath, {
    required String resource,
    required String preset,
  }) async {
    final url = Uri.https(
      'api.cloudinary.com',
      '/v1_1/$cloudName/$resource/upload',
    );
    final client = http.Client();
    try {
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = preset
        ..files.add(await http.MultipartFile.fromPath('file', filePath));
      final response = await client
          .send(request)
          .timeout(const Duration(minutes: 3));
      if (response.statusCode != 200) {
        throw CloudinaryUploadException('rejected', response.statusCode);
      }
      final body = await response.stream.bytesToString().timeout(
        const Duration(seconds: 20),
      );
      final data = jsonDecode(body);
      final secureUrl = data is Map ? data['secure_url'] : null;
      if (secureUrl is! String) {
        throw const CloudinaryUploadException('bad_response');
      }
      final uri = Uri.tryParse(secureUrl);
      if (uri?.scheme != 'https') {
        throw const CloudinaryUploadException('bad_response');
      }
      return secureUrl;
    } on TimeoutException {
      throw const CloudinaryUploadException('timeout');
    } on SocketException {
      throw const CloudinaryUploadException('network');
    } on http.ClientException {
      throw const CloudinaryUploadException('network');
    } on FormatException {
      throw const CloudinaryUploadException('bad_response');
    } finally {
      client.close();
    }
  }
}
