// File: lib/features/photos/data/photo_processor.dart
// Purpose: Resizes clinical photos and strips all EXIF/GPS location metadata by
// decoding and re-encoding via package:image before uploading to S3.
// Used by: photos_page.dart and unit tests.
// Security note: Removes GPS/location and camera EXIF tags from patient photos.

import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Pure-Dart image processor that resizes and strips EXIF/GPS metadata.
class PhotoProcessor {
  PhotoProcessor._();

  /// Decodes [rawBytes], resizes if wider than [maxWidth] px, and re-encodes as
  /// clean JPEG bytes (stripping all EXIF/GPS location metadata).
  ///
  /// Throws [FormatException] if [rawBytes] is not a valid JPEG or PNG image.
  static Uint8List stripMetadataAndResize(
    Uint8List rawBytes, {
    int maxWidth = 1280,
    int jpegQuality = 85,
  }) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Unsupported or corrupted image file.');
    }

    final resized = decoded.width > maxWidth
        ? img.copyResize(decoded, width: maxWidth)
        : decoded;

    // Re-encoding without copying exifData removes all GPS/location metadata.
    return Uint8List.fromList(img.encodeJpg(resized, quality: jpegQuality));
  }
}
