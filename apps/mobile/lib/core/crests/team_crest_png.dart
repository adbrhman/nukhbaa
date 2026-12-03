/// A crest file made on the phone (script 401b1, plan 395 to 401, decision
/// 3): the picture the owner picked becomes a PNG of at most
/// [ClubCrests.maxBytes], with `dart:ui` alone, so no package is added. The
/// server checks the signature and the size again and trusts nothing it is
/// sent; this only spares the owner a refusal after the upload.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'club_crests.dart';

/// The longest side, in pixels, tried in turn from the largest. A crest is
/// drawn small, so each step down costs nothing anyone sees, and one of 96 px
/// is far under the limit even when it is made from a noisy photograph.
const List<int> teamCrestSides = <int>[512, 384, 256, 192, 128, 96];

/// [source] (the bytes of a JPEG, PNG or WEBP the owner picked) as a PNG of at
/// most [maxBytes]: the largest of [teamCrestSides] that fits, scaled down
/// with its proportions and its transparency kept, and never enlarged (a
/// small picture keeps its own size). An animated picture gives its first
/// frame. Null when [source] is not a picture the phone can read, or when none
/// of the sizes fits [maxBytes]; the cause is logged, never thrown, and
/// given to [onFailure] (short, for the screen that says why).
Future<Uint8List?> teamCrestPng(
  Uint8List source, {
  int maxBytes = ClubCrests.maxBytes,
  void Function(String reason)? onFailure,
}) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(source);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    int? smallest;
    for (final int side in teamCrestSides) {
      final Uint8List? png = await _fit(descriptor, side);
      if (png != null && png.length <= maxBytes) return png;
      if (png != null) smallest = png.length;
    }
    final String why = smallest == null
        ? 'the engine gave no PNG bytes'
        : 'smallest PNG is $smallest bytes, limit $maxBytes';
    debugPrint('teamCrestPng: $why');
    onFailure?.call(why);
    return null;
  } on Object catch (error) {
    debugPrint('teamCrestPng: $error');
    onFailure?.call(_short('$error'));
    return null;
  } finally {
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// [text] cut to 160 characters, so a long engine message fits a snack bar.
String _short(String text) =>
    text.length <= 160 ? text : text.substring(0, 160);

/// [descriptor]'s picture with its longest side at most [side], as a PNG.
Future<Uint8List?> _fit(ui.ImageDescriptor descriptor, int side) async {
  final int longest = math.max(descriptor.width, descriptor.height);
  final double scale = longest <= side ? 1 : side / longest;
  final ui.Codec codec = await descriptor.instantiateCodec(
    targetWidth: math.max(1, (descriptor.width * scale).round()),
    targetHeight: math.max(1, (descriptor.height * scale).round()),
  );
  try {
    final ui.FrameInfo frame = await codec.getNextFrame();
    try {
      final ByteData? data = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (data == null) return null;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
