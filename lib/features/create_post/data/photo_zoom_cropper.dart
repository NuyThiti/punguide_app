import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

/// The part of an [image] a frame of [frameAspect] (width / height) shows
/// once the photo is fitted inside it (`BoxFit.contain`) and then scaled by
/// [zoom] about its centre — exactly what the review screen draws.
///
/// At zoom 1 that is the whole photo; past it, a centred window that shrinks
/// with the zoom on each axis, never wider or taller than the photo itself.
Rect zoomCropRect(Size image, double frameAspect, double zoom) {
  final fit = math.min(frameAspect / image.width, 1 / image.height);
  final scale = fit * math.max(zoom, 1);
  final width = math.min(image.width, frameAspect / scale);
  final height = math.min(image.height, 1 / scale);
  return Rect.fromCenter(
    center: image.center(Offset.zero),
    width: width,
    height: height,
  );
}

/// Bakes a review-screen zoom into a new file: the visible window of the
/// photo at [path], re-encoded as PNG no longer than [maxSide] on its long
/// edge (the media endpoint takes up to 15 MB).
///
/// Returns the new file's path. Throws if the photo can't be decoded — the
/// caller keeps the original then.
Future<String> cropToZoom(
  String path, {
  required double frameAspect,
  required double zoom,
  int maxSide = 1800,
}) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  final source = (await codec.getNextFrame()).image;
  try {
    final crop = zoomCropRect(
      Size(source.width.toDouble(), source.height.toDouble()),
      frameAspect,
      zoom,
    );
    final shrink = math.min(1.0, maxSide / math.max(crop.width, crop.height));
    final outW = math.max(1, (crop.width * shrink).round());
    final outH = math.max(1, (crop.height * shrink).round());

    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      source,
      crop,
      Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final cropped = await recorder.endRecording().toImage(outW, outH);
    try {
      final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('PNG encode failed');
      // Not the temp dir: the composer's local draft keeps pointing at this
      // file after the app is closed.
      final dir = Directory(
          '${(await getApplicationDocumentsDirectory()).path}/post_crops');
      await dir.create(recursive: true);
      final out = File(
          '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_${path.hashCode.abs()}.png');
      await out.writeAsBytes(png.buffer.asUint8List(), flush: true);
      return out.path;
    } finally {
      cropped.dispose();
    }
  } finally {
    source.dispose();
  }
}
