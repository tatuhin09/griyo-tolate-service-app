import 'dart:convert';
import 'package:http/http.dart' as http;

class CloudinaryService {
  static const String cloudName = 's19l3n07';
  static const String uploadPreset = 'tolet_app_preset';

  static Future<String?> uploadImage(String filePath) async {
    final url = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
    final request = http.MultipartRequest('POST', url)
      ..fields['upload_preset'] = uploadPreset
      ..files.add(await http.MultipartFile.fromPath('file', filePath));

    final response = await request.send();
    final responseData = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      final jsonData = jsonDecode(responseData);
      return jsonData['secure_url'];
    }
    return null;
  }

  // একাধিক ছবি একটার পর একটা আপলোড করবে
  static Future<List<String>> uploadMultipleImages(List<String> filePaths) async {
    final List<String> uploadedUrls = [];
    for (final path in filePaths) {
      final url = await uploadImage(path);
      if (url != null) uploadedUrls.add(url);
    }
    return uploadedUrls;
  }
}