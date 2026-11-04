import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../core/app_config.dart';
import '../models/diagnosis.dart';

/// Calls the AgriSense ML inference API (`apps/ml/serve.py`).
///
/// Returns `null` when no endpoint is configured. Throws on transport or
/// server errors so the caller can queue the request for expert review.
class MlService {
  const MlService._();

  static Future<Diagnosis?> predict(File image) async {
    if (!AppConfig.usesMl) return null;

    final Uri uri = Uri.parse('${AppConfig.mlEndpoint}/predict');
    final http.MultipartRequest request = http.MultipartRequest('POST', uri);
    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        image.path,
        contentType: MediaType.parse(_mimeTypeFor(image.path)),
      ),
    );

    final http.StreamedResponse streamed =
        await request.send().timeout(const Duration(seconds: 8));
    final http.Response response = await http.Response.fromStream(streamed);

    if (response.statusCode != 200) {
      throw HttpException('ML service returned HTTP ${response.statusCode}');
    }

    final Object? decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw const FormatException('Unexpected ML response payload');
    }
    return Diagnosis.fromMl(Map<String, dynamic>.from(decoded));
  }

  /// The inference API rejects uploads that are not labelled as images, and
  /// `MultipartFile` defaults to `application/octet-stream`.
  static String _mimeTypeFor(String path) {
    final String extension = path.split('.').last.toLowerCase();
    return switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'bmp' => 'image/bmp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
  }
}
