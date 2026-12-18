import 'dart:convert';
import 'dart:typed_data';

import 'image_webp_converter_stub.dart'
    if (dart.library.js_interop) 'image_webp_converter_web.dart'
    if (dart.library.io) 'image_webp_converter_io.dart';

class ConvertedImageResult {
  final Uint8List bytes;
  final String mimeType;
  final String dataUrl;
  final String fileName;
  final bool isWebp;

  const ConvertedImageResult({
    required this.bytes,
    required this.mimeType,
    required this.dataUrl,
    required this.fileName,
    required this.isWebp,
  });
}

/// Automatically converts customer-picked PNG/JPEG images to compressed WebP
/// using native Android `Bitmap.compress(WEBP_LOSSY)` or HTML5 `<canvas>` on Web.
class ImageWebpConverter {
  static Future<ConvertedImageResult> convertToWebp({
    required Uint8List bytes,
    String? originalName,
    int quality = 78,
    int maxDimension = 800,
    String fallbackBaseName = 'image',
  }) async {
    final detectedMime = _detectMimeType(bytes, originalName);

    // If the bytes are already WebP and reasonably sized, keep them as WebP.
    if (_isWebpBytes(bytes) && bytes.length <= 512 * 1024) {
      final fileName = _normalizeFileName(
        originalName,
        fallbackBaseName: fallbackBaseName,
        targetExt: 'webp',
      );
      return ConvertedImageResult(
        bytes: bytes,
        mimeType: 'image/webp',
        dataUrl: 'data:image/webp;base64,${base64Encode(bytes)}',
        fileName: fileName,
        isWebp: true,
      );
    }

    final convertedBytes = await convertBytesToWebp(
      bytes: bytes,
      sourceMimeType: detectedMime,
      quality: quality,
      maxDimension: maxDimension,
    );

    if (convertedBytes != null &&
        convertedBytes.isNotEmpty &&
        _isWebpBytes(convertedBytes)) {
      final fileName = _normalizeFileName(
        originalName,
        fallbackBaseName: fallbackBaseName,
        targetExt: 'webp',
      );
      return ConvertedImageResult(
        bytes: convertedBytes,
        mimeType: 'image/webp',
        dataUrl: 'data:image/webp;base64,${base64Encode(convertedBytes)}',
        fileName: fileName,
        isWebp: true,
      );
    }

    // Safe fallback if the current platform does not support native WebP encoding.
    final fallbackExt = _extensionForMime(detectedMime);
    final fileName = _normalizeFileName(
      originalName,
      fallbackBaseName: fallbackBaseName,
      targetExt: fallbackExt,
    );
    return ConvertedImageResult(
      bytes: bytes,
      mimeType: detectedMime,
      dataUrl: 'data:$detectedMime;base64,${base64Encode(bytes)}',
      fileName: fileName,
      isWebp: detectedMime == 'image/webp',
    );
  }

  /// Checks RIFF....WEBP magic header bytes.
  static bool _isWebpBytes(Uint8List bytes) {
    return bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50; // P
  }

  static bool _isPngBytes(Uint8List bytes) {
    return bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
  }

  static String _detectMimeType(Uint8List bytes, String? originalName) {
    if (_isWebpBytes(bytes)) return 'image/webp';
    if (_isPngBytes(bytes)) return 'image/png';
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    final lower = (originalName ?? '').toLowerCase();
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.png')) return 'image/png';
    return 'image/jpeg';
  }

  static String _extensionForMime(String mimeType) {
    switch (mimeType) {
      case 'image/webp':
        return 'webp';
      case 'image/png':
        return 'png';
      default:
        return 'jpg';
    }
  }

  static String _normalizeFileName(
    String? originalName, {
    required String fallbackBaseName,
    required String targetExt,
  }) {
    final trimmed = (originalName ?? '').trim();
    if (trimmed.isEmpty) return '$fallbackBaseName.$targetExt';
    final dotIndex = trimmed.lastIndexOf('.');
    final base = dotIndex > 0 ? trimmed.substring(0, dotIndex) : trimmed;
    return '$base.$targetExt';
  }
}
