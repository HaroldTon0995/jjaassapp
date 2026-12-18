import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

Future<Uint8List?> convertBytesToWebp({
  required Uint8List bytes,
  required String sourceMimeType,
  required int quality,
  required int maxDimension,
}) async {
  final completer = Completer<Uint8List?>();
  final img = web.HTMLImageElement();

  img.onload = (web.Event _) {
    try {
      final origW = img.naturalWidth;
      final origH = img.naturalHeight;
      if (origW <= 0 || origH <= 0) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      double scale = 1.0;
      if (maxDimension > 0 && (origW > maxDimension || origH > maxDimension)) {
        scale = maxDimension / (origW > origH ? origW : origH);
      }
      final targetW = (origW * scale).round().clamp(1, origW);
      final targetH = (origH * scale).round().clamp(1, origH);

      final canvas = web.HTMLCanvasElement()
        ..width = targetW
        ..height = targetH;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (ctx == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      ctx.drawImage(img, 0, 0, targetW.toDouble(), targetH.toDouble());
      final q = (quality.clamp(1, 100) / 100.0).toJS;
      final webpDataUrl = canvas.toDataURL('image/webp', q);

      if (!webpDataUrl.startsWith('data:image/webp;base64,')) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      final base64Str = webpDataUrl.substring('data:image/webp;base64,'.length);
      final webpBytes = base64Decode(base64Str);
      if (!completer.isCompleted) completer.complete(webpBytes);
    } catch (e) {
      debugPrint('ImageWebpConverter (Web) failed: $e');
      if (!completer.isCompleted) completer.complete(null);
    }
  }.toJS;

  img.onerror = (web.Event _) {
    if (!completer.isCompleted) completer.complete(null);
  }.toJS;

  img.src = 'data:$sourceMimeType;base64,${base64Encode(bytes)}';
  return completer.future;
}
