import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/create_post/data/photo_zoom_cropper.dart';

void main() {
  group('zoomCropRect', () {
    test('zoom 1 keeps the whole photo', () {
      expect(zoomCropRect(const Size(4000, 3000), 1.1, 1),
          const Rect.fromLTWH(0, 0, 4000, 3000));
      expect(zoomCropRect(const Size(3000, 4000), 1.1, 1),
          const Rect.fromLTWH(0, 0, 3000, 4000));
    });

    test('a landscape photo is trimmed on both axes once the frame fills', () {
      // Fitted in a 1.1 frame, 4000x3000 is width-bound: 1.5x zoom shows
      // 1/1.5 of its width, and a frame's height of it — less than all.
      final rect = zoomCropRect(const Size(4000, 3000), 1.1, 1.5);
      expect(rect.width, closeTo(4000 / 1.5, 0.01));
      expect(rect.height, closeTo(4000 / 1.5 / 1.1, 0.01));
      expect(rect.center.dx, closeTo(2000, 0.01));
      expect(rect.center.dy, closeTo(1500, 0.01));
    });

    test('a portrait photo keeps its full width until the zoom reaches it',
        () {
      // 3000x4000 at 1.1 fills only 1/1.1·0.75 of the frame's width, so a
      // small zoom only trims its height.
      final rect = zoomCropRect(const Size(3000, 4000), 1.1, 1.2);
      expect(rect.width, 3000);
      expect(rect.height, closeTo(4000 / 1.2, 0.01));
    });

    test('a zoom under 1 is treated as 1', () {
      expect(zoomCropRect(const Size(100, 100), 1.1, 0.5),
          const Rect.fromLTWH(0, 0, 100, 100));
    });
  });
}
