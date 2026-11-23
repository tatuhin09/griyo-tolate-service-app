import 'dart:convert';
import 'package:http/http.dart' as http;

class CloudinaryService {
  static const String cloudName = 's19l3n07';
  static const String uploadPreset = 'tolet_app_preset';

  static const videoUploadPreset = String.fromEnvironment(
    'CLOUDINARY_VIDEO_UPLOAD_PRESET',
    defaultValue: uploadPreset,
  );

  static Future<String?> uploadImage(String filePath) =>
      _upload(filePath, resource: 'image', preset: uploadPreset);

  static Future<String?> uploadListingVideo(String filePath) =>
      _upload(filePath, resource: 'video', preset: videoUploadPreset);

  static Future<String?> _upload(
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
      if (response.statusCode != 200) return null;
      final body = await response.stream.bytesToString().timeout(
        const Duration(seconds: 20),
      );
      final data = jsonDecode(body);
      final secureUrl = data is Map ? data['secure_url'] : null;
      if (secureUrl is! String) return null;
      final uri = Uri.tryParse(secureUrl);
      return uri?.scheme == 'https' ? secureUrl : null;
    } finally {
      client.close();
    }
  }

  // একাধিক ছবি একটার পর একটা আপলোড করবে
  static Future<List<String>> uploadMultipleImages(
    List<String> filePaths,
  ) async {
    final List<String> uploadedUrls = [];
    for (final path in filePaths) {
      final url = await uploadImage(path);
      if (url != null) uploadedUrls.add(url);
    }
    return uploadedUrls;
  }
}
