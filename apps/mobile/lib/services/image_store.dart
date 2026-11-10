import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Copies picked images into the app's documents directory so they survive
/// cache eviction and remain available in request history.
class ImageStore {
  const ImageStore._();

  static Future<String> persist(String sourcePath) async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory images = Directory(
      '${docs.path}${Platform.pathSeparator}agrisense_images',
    );
    if (!await images.exists()) {
      await images.create(recursive: true);
    }

    final String extension =
        sourcePath.contains('.') ? sourcePath.split('.').last : 'jpg';
    final String destination =
        '${images.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}.$extension';
    await File(sourcePath).copy(destination);
    return destination;
  }
}
