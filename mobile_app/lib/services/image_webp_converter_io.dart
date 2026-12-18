import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel _imageConverterChannel = MethodChannel(
  'jjaass/image_converter',
);

Future<Uint8List?> convertBytesToWebp({
  required Uint8List bytes,
  required String sourceMimeType,
  required int quality,
  required int maxDimension,
}) async {
  if (!Platform.isAndroid) return null;
  try {
    final result = await _imageConverterChannel.invokeMethod<Uint8List>(
      'convertToWebp',
      <String, dynamic>{
        'bytes': bytes,
        'quality': quality.clamp(1, 100),
        'maxDimension': maxDimension,
      },
    );
    return result;
  } catch (e) {
    debugPrint('ImageWebpConverter (Android) skipped: $e');
    return null;
  }
}
