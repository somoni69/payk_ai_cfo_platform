import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// Removes a shared temp file after the receiving app has had time to read it.
void scheduleTempFileDeletion(
  File file, {
  Duration delay = const Duration(minutes: 5),
}) {
  unawaited(
    Future<void>.delayed(delay, () async {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // The OS temp directory is cleared eventually.
      }
    }),
  );
}

/// Computes a non-empty anchor rect for `ShareParams.sharePositionOrigin` so
/// iPadOS popover share sheets never throw an assertion error.
Rect? shareOriginFromContext(BuildContext? context) {
  if (context == null || !context.mounted) return null;
  final renderObject = context.findRenderObject();
  if (renderObject is RenderBox &&
      renderObject.hasSize &&
      !renderObject.size.isEmpty) {
    final origin = renderObject.localToGlobal(Offset.zero);
    return origin & renderObject.size;
  }
  return const Rect.fromLTWH(0, 0, 1, 1);
}
