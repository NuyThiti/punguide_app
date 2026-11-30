import '../../../core/api/models/trip_content.dart';
import '../../../core/api/pluno_api.dart';

/// One chip under an album's hero: a heading of the post's content and the
/// pictures embedded under it.
///
/// The chips follow the write-up, not a fixed taxonomy: a post whose sections
/// are headed อาหาร and เที่ยว gets exactly those two, in the order written.
/// The pictures come straight from the section (each carries its own URLs),
/// so a chip's count and grid are complete without paging the gallery.
class AlbumSection {
  const AlbumSection({required this.label, required this.photos});

  final String label;
  final List<MediaUrls> photos;
}

/// The sections worth a chip: those with at least one picture that can be
/// drawn. An untitled section still gets one, named by its place in the post.
/// Labels are unique.
List<AlbumSection> albumSectionsOf(List<TripContent> contents) {
  // Two headings with the same title share one chip — a chip is a label
  // the traveller reads, and the selection is kept by that label.
  final byLabel = <String, List<MediaUrls>>{};
  for (var i = 0; i < contents.length; i++) {
    final section = contents[i];
    final photos = <MediaUrls>[
      for (final image in section.images)
        if (!image.unavailable && image.urls != null) image.urls!,
    ];
    if (photos.isEmpty) continue;
    final title = section.title.trim();
    final label = title.isEmpty ? 'หัวข้อที่ ${i + 1}' : title;
    (byLabel[label] ??= <MediaUrls>[]).addAll(photos);
  }
  return [
    for (final entry in byLabel.entries)
      AlbumSection(label: entry.key, photos: entry.value),
  ];
}

/// A plan trip's chips: one per day that has pictures, in day order.
///
/// A plan has no written sections, so its pictures are sorted by the day
/// they belong to — the gallery's own `dayNumber`, else the day holding the
/// stop the picture was filed against. A picture tied to no day only shows
/// under ทั้งหมด.
///
/// Built from the gallery pages read so far, so a long plan's counts grow as
/// more pages load.
List<AlbumSection> albumDaySectionsOf(
  List<ItineraryDay> days,
  List<GalleryImage> photos,
) {
  final dayOfStop = <String, int>{
    for (final day in days)
      for (final stop in day.activities) stop.id: day.dayNumber,
  };
  final byDay = <int, List<MediaUrls>>{};
  for (final photo in photos) {
    final day = photo.dayNumber ??
        (photo.sourceActivityId == null
            ? null
            : dayOfStop[photo.sourceActivityId]);
    if (day == null) continue;
    (byDay[day] ??= <MediaUrls>[]).add(photo.urls);
  }
  final order = byDay.keys.toList()..sort();
  return [
    for (final day in order)
      AlbumSection(label: 'วันที่ $day', photos: byDay[day]!),
  ];
}
