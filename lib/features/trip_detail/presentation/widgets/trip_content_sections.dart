import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/api/api_providers.dart';
import '../../../../core/api/models/place.dart';
import '../../../../core/api/models/safety.dart';
import '../../../../core/api/models/trip_content.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/formatting/spot_detail_text.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../../shared/widgets/full_image_viewer.dart';
import '../../../safety/presentation/providers/safety_providers.dart';

/// Every photo in a post a reader can actually open, in reading order.
///
/// Uploaded media wins over a section's legacy URLs, the same rule a spot's
/// own carousel follows, and an `unavailable` upload is left out — it has no
/// picture to show.
List<String> postPhotoUrls(List<TripContent> sections) =>
    [for (final photo in postPhotos(sections)) photo.url];

/// One picture in a post, with the media id a report needs — null for the
/// legacy URL-only sections, which have none.
typedef PostPhoto = ({String url, String? mediaId});

/// [postPhotoUrls] with each picture's media id beside it.
List<PostPhoto> postPhotos(List<TripContent> sections) => [
      for (final section in sections)
        if (section.mediaIds != null)
          for (final image in section.images)
            if (!image.unavailable && image.urls != null)
              (url: image.urls!.full, mediaId: image.mediaId)
            else
              ...[]
        else
          for (final url in section.imageUrls) (url: url, mediaId: null),
    ];

/// ⋯ in the full-size viewer, with the viewer's context and the media id of
/// the photo on screen (null for a legacy URL-only picture).
typedef PhotoMore = void Function(BuildContext viewerContext, String? mediaId);

/// A post's spots, as a reader sees them.
///
/// Built 2026-09-24 from Figma `2183-21784` ("case มีหัวข้อ"). Its sibling
/// frame, "case ไม่มีหัวข้อ", is the same page with the headings absent — which
/// is what a section with an empty title produces here.
///
/// The mirror of the composer's spot cards, minus every editing affordance:
/// no "ใช้เป็นหน้าปก", no "ย้ายรูป", no dashed add-chips, and no distance,
/// because the reader is not standing where the writer was.
class TripContentSections extends StatelessWidget {
  const TripContentSections({
    super.key,
    required this.sections,
    required this.gutter,
    this.onPhotoMore,
  });

  final List<TripContent> sections;

  /// Report / block from a photo opened full size. Null on the owner's own
  /// post, which leaves the viewer without ⋯.
  final PhotoMore? onPhotoMore;

  /// The page's side margin. Headings and a card's text keep it; the photos
  /// deliberately break out of it and run to the screen's edge.
  final double gutter;

  /// Consecutive sections sharing a title are one heading's worth.
  ///
  /// The assistant writes one section per photo, so a spot the writer added
  /// four pictures to comes back as four sections under the same heading —
  /// each its own card, all inside the one collapsible group.
  List<_ContentGroup> get _groups {
    final groups = <_ContentGroup>[];
    for (final section in sections) {
      if (section.title.isNotEmpty &&
          groups.isNotEmpty &&
          groups.last.title == section.title) {
        groups.last.sections.add(section);
      } else {
        groups.add(_ContentGroup(section.title, [section]));
      }
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    if (groups.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Keyed by position as well as title: "case ไม่มีหัวข้อ" gives every
        // group the same empty title, and duplicate keys in one Column throw.
        for (var i = 0; i < groups.length; i++)
          _SpotGroup(
            key: ValueKey('$i:${groups[i].title}'),
            group: groups[i],
            gutter: gutter,
            onPhotoMore: onPhotoMore,
          ),
      ],
    );
  }
}

/// One heading and the cards under it.
///
/// The heading collapses the group. A group with no title — "case ไม่มีหัวข้อ"
/// — has nothing to tap, so its cards are always open.
class _SpotGroup extends StatefulWidget {
  const _SpotGroup({
    super.key,
    required this.group,
    required this.gutter,
    this.onPhotoMore,
  });

  final _ContentGroup group;
  final double gutter;
  final PhotoMore? onPhotoMore;

  @override
  State<_SpotGroup> createState() => _SpotGroupState();
}

class _SpotGroupState extends State<_SpotGroup> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final titled = widget.group.title.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titled) ...[
          const SizedBox(height: 20),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.gutter),
            child: _GroupHeading(
              title: widget.group.title,
              open: _open,
              onTap: () => setState(() => _open = !_open),
            ),
          ),
        ],
        if (!titled || _open)
          for (final section in widget.group.sections) ...[
            const SizedBox(height: 16),
            _SpotCard(
              section: section,
              gutter: widget.gutter,
              onPhotoMore: widget.onPhotoMore,
            ),
          ],
      ],
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({
    required this.title,
    required this.open,
    required this.onTap,
  });

  final String title;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.postPurple,
                    fontSize: 18,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.postPurpleWell,
                ),
                child: Icon(
                  open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  size: 18,
                  color: AppColors.postPurple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.line),
        ],
      ),
    );
  }
}

/// One spot: its photos, what it is called, where, the story, and the notes
/// beside it.
class _SpotCard extends ConsumerStatefulWidget {
  const _SpotCard({
    required this.section,
    required this.gutter,
    this.onPhotoMore,
  });

  final TripContent section;
  final double gutter;
  final PhotoMore? onPhotoMore;

  @override
  ConsumerState<_SpotCard> createState() => _SpotCardState();
}

class _SpotCardState extends ConsumerState<_SpotCard> {
  /// Collapsed by default, as Figma 2532-82227 draws it: a reader skims the
  /// places first and opens the one they care about.
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final gutter = widget.gutter;
    // A suggested pin is the assistant's guess and the server hides it from a
    // public read; only a place the writer confirmed is theirs to publish.
    final location = section.location;
    final confirmed =
        location != null && location.status == ContentLocationStatus.confirmed;
    final place = confirmed ? _placeLabel(location) : null;

    // One of our own places — fetched automatically so a reader sees its
    // phone/website/hours whenever Google actually has them, with no tap
    // required. Null for anything else: a suggested pin, a hand-typed name
    // with no placeId, or a lookup that came back with nothing.
    final placeId = confirmed ? location.placeId?.trim() : null;
    final live = placeId == null || placeId.isEmpty
        ? null
        : ref.watch(placeDetailsProvider(placeId)).valueOrNull;

    final time = _timeLine(live);
    final transport =
        transportText(section.transportModes, section.transportCost);
    final contact = section.contactInfo?.trim() ?? '';
    // The national form is what the design prints ("085 809 0835"); the
    // international one dials from anywhere, so it is what the link calls.
    final phone = live?.nationalPhoneNumber ?? live?.internationalPhoneNumber;
    final dial = live?.internationalPhoneNumber ?? live?.nationalPhoneNumber;
    final website = live?.websiteUri?.trim();
    final hack = section.tripHack?.trim() ?? '';
    final photos = _photos;

    return ColoredBox(
      color: AppColors.screen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photos.isNotEmpty)
            _SpotCarousel(
              photos: [for (final photo in photos) photo.url],
              mediaIds: [for (final photo in photos) photo.mediaId],
              onPhotoMore: widget.onPhotoMore,
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The place, not the title. The design's purple heading is the
                // category ("ร้านอาหารที่ต้องแวะ") and the card's name is the
                // spot itself ("On Lok Yun") — printing `title` here as well
                // would say the same thing twice under its own heading.
                if (place != null)
                  Text(
                    place,
                    style: const TextStyle(
                      color: AppColors.foreground,
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                // The purple street line. A stored `ContentLocation` has no
                // address of its own, so it is Google's, through the place;
                // the row opens Google Maps either way.
                if (place != null) ...[
                  const SizedBox(height: 6),
                  SpotMapLink(
                    name: place,
                    address: live?.address,
                    latitude: location?.latitude,
                    longitude: location?.longitude,
                    // A pin often carries Google's id itself (`ChIJ…`).
                    googlePlaceId: live?.externalRef ??
                        (placeId != null && placeId.startsWith('ChIJ')
                            ? placeId
                            : null),
                    googleMapsUri: live?.googleMapsUri,
                  ),
                ],
                if (section.content.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    section.content,
                    style: const TextStyle(
                      color: Color(0xFF3F4642),
                      fontSize: 14,
                      height: 1.55,
                    ),
                  ),
                ],
                if (_open) ...[
                  if (time.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SpotInfoRow(icon: Icons.schedule, text: time),
                  ],
                  if (transport.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SpotInfoRow(
                      icon: Icons.directions_bus_filled_outlined,
                      text: transport,
                    ),
                  ],
                  // Not in the Figma frame, which shows no contact row at all —
                  // kept because the writer's own `contactInfo` would otherwise
                  // be collected and never read back.
                  if (contact.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SpotInfoRow(icon: Icons.call_outlined, text: contact),
                  ],
                  // Google's own phone and website for this place, on one row of
                  // links — "085 809 0835 · เว็บร้าน". Automatic, and only shown when
                  // Google actually has them; separate from `contact` above, which
                  // is what the writer typed.
                  if (_hasText(phone) || _hasText(website)) ...[
                    const SizedBox(height: 8),
                    SpotLinkRow(
                      phone: _hasText(phone) ? phone!.trim() : null,
                      dial: dial,
                      website: _hasText(website) ? website : null,
                    ),
                  ],
                  if (hack.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    SpotTripHackRow(text: hack),
                  ],
                ],
                // Only offered when there is something behind it — a spot
                // with no hours, no way there and no tip has nothing to
                // show, and an empty drawer is worse than none.
                if (_hasDetails(
                    time, transport, contact, phone, website, hack)) ...[
                  const SizedBox(height: 12),
                  SpotDetailsToggle(
                    open: _open,
                    onTap: () => setState(() => _open = !_open),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _hasText(String? value) =>
      value != null && value.trim().isNotEmpty;

  static bool _hasDetails(String time, String transport, String contact,
          String? phone, String? website, String hack) =>
      time.isNotEmpty ||
      transport.isNotEmpty ||
      contact.isNotEmpty ||
      (phone != null && phone.trim().isNotEmpty) ||
      (website != null && website.isNotEmpty) ||
      hack.isNotEmpty;

  /// "ไปตอน 06.00 น. | เปิด/ปิด 06.00 - 14.30 น."
  ///
  /// The design prints **both** halves, unlike the composer's chip, which has
  /// room for one and prefers the hour the writer went.
  ///
  /// [live] only ever fills the second half, and only when the spot carries
  /// no hours of its own — the writer's (or the assistant's) own answer is
  /// never second-guessed by Google's.
  String _timeLine(PlaceDetails? live) {
    final section = widget.section;
    final ownHours = hoursRangeText(section.opensAt, section.closesAt);
    // `regular` is the standing week; `current` can carry a holiday override
    // for the next seven days only, so it is the fallback, not the source.
    final week = live?.regularOpeningHours?.weekdayDescriptions ??
        live?.currentOpeningHours?.weekdayDescriptions ??
        const <String>[];
    final openNow = live?.currentOpeningHours?.openNow ??
        live?.regularOpeningHours?.openNow;

    final opens = section.opensAt;
    final closes = section.closesAt;
    final String? hours;
    if (ownHours != null) {
      // The writer's hours stand; Google only lends them the days it agrees
      // on — "จ - อา : 06.00 - 14.30 น." — and none if it disagrees.
      final days = opens != null && closes != null
          ? weeklyHoursText(week, only: (opens, closes))
          : null;
      hours = days ?? 'เปิด/ปิด $ownHours';
    } else {
      hours = weeklyHoursText(week) ??
          switch (openNow) {
            true => 'เปิดอยู่ตอนนี้',
            false => 'ปิดอยู่ตอนนี้',
            null => null,
          };
    }

    final parts = <String>[
      if (section.visitedAt != null)
        'ไปตอน ${section.visitedAt!.replaceAll(':', '.')} น.',
      if (hours != null) hours,
    ];
    return parts.join(' | ');
  }

  /// Photos, preferring uploaded media over the legacy URL-only sections,
  /// minus any the viewer has reported.
  List<({String? url, String? mediaId})> get _photos {
    final section = widget.section;
    if (section.mediaIds != null) {
      final filter = ref.watch(contentFilterProvider);
      return [
        for (final image in section.images)
          if (!filter.hides(ReportTargetType.media, image.mediaId))
            (
              url: image.unavailable ? null : image.urls?.full,
              mediaId: image.mediaId,
            ),
      ];
    }
    return [for (final url in section.imageUrls) (url: url, mediaId: null)];
  }

  /// A confirmed pin carries a name almost always; coordinates are the last
  /// resort so a pin never renders as an empty row.
  static String? _placeLabel(ContentLocation location) {
    final name = location.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    final id = location.placeId?.trim();
    if (id != null && id.isNotEmpty) return id;
    if (location.latitude != null && location.longitude != null) {
      return '${location.latitude}, ${location.longitude}';
    }
    return null;
  }
}

/// "ดูรายละเอียด" — opens the spot's hours, the way there and its tip.
class SpotDetailsToggle extends StatelessWidget {
  const SpotDetailsToggle({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            open ? 'ย่อรายละเอียด' : 'ดูรายละเอียด',
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            size: 18,
            color: AppColors.foreground,
          ),
        ],
      ),
    );
  }
}

/// The spot's photos, swiped through in place.
///
/// Tapping one opens it full-size — the card crops to a fixed ratio so the
/// spots read evenly, and this is where the whole picture is.
class _SpotCarousel extends StatefulWidget {
  const _SpotCarousel({
    required this.photos,
    required this.mediaIds,
    this.onPhotoMore,
  });

  /// In order; null where the upload is gone.
  final List<String?> photos;

  /// Beside [photos]; null for a legacy URL-only picture.
  final List<String?> mediaIds;
  final PhotoMore? onPhotoMore;

  @override
  State<_SpotCarousel> createState() => _SpotCarouselState();
}

class _SpotCarouselState extends State<_SpotCarousel> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Only loadable photos can open, so tapping the third of four opens the
  /// third one the reader can actually see.
  List<String> get _gallery => [
        for (final url in widget.photos)
          if (url != null) url
      ];

  /// The viewer's ⋯, translated from a gallery index to that photo's id.
  void Function(BuildContext, int)? _moreFor() {
    final onPhotoMore = widget.onPhotoMore;
    if (onPhotoMore == null) return null;
    final ids = [
      for (var i = 0; i < widget.photos.length; i++)
        if (widget.photos[i] != null) widget.mediaIds[i],
    ];
    return (viewerContext, index) =>
        onPhotoMore(viewerContext, index < ids.length ? ids[index] : null);
  }

  int _galleryIndexOf(int index) {
    var seen = 0;
    for (var i = 0; i < widget.photos.length; i++) {
      if (widget.photos[i] == null) continue;
      if (i == index) return seen;
      seen++;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photos.length;

    return Column(
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: PageView.builder(
                controller: _pages,
                itemCount: total,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (_, index) {
                  final url = widget.photos[index];
                  if (url == null) return const _MissingPhoto();
                  return Semantics(
                    button: true,
                    label: 'ดูรูปเต็ม',
                    child: GestureDetector(
                      onTap: () => showFullImages(
                        context,
                        urls: _gallery,
                        initialIndex: _galleryIndexOf(index),
                        onMore: _moreFor(),
                      ),
                      child: CoverImage(source: url),
                    ),
                  );
                },
              ),
            ),
            if (total > 1)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${_index + 1}/$total',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (total > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < total; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == _index
                        ? AppColors.postPurple
                        : AppColors.chipBorder,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _MissingPhoto extends StatelessWidget {
  const _MissingPhoto();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.line,
      child: Center(
        child: Text(
          'รูปนี้ไม่พร้อมใช้งาน',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
      ),
    );
  }
}

/// A note beside the story: an icon in the post's purple, then plain text.
///
/// Rows rather than the chips an earlier pass used — the values run long
/// (a whole sentence of directions, a name and a phone number), and a chip
/// clips what a reader came for.
class SpotInfoRow extends StatelessWidget {
  const SpotInfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 14, color: AppColors.postPurple),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF3F4642),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}

/// The place's phone and website as links on one row.
///
/// A phone opens the dialler and the website opens in the browser. A link
/// that cannot open stays where it is rather than failing loudly — there is
/// nothing the reader could do about it.
/// Google Maps opened at a **place**, not a bare pin.
///
/// Coordinates alone make Google draw an unnamed dropped pin ("13°44'47"N …")
/// with no listing, hours or reviews — so they are the last resort, used only
/// when there is no name at all. In order:
/// 1. [googleMapsUri], Google's own link for the place, when it gave one;
/// 2. a search for the name, pinned to [googlePlaceId] when known so the exact
///    listing opens;
/// 3. a search for the name with [address] (or else [area], the trip's
///    destination) beside it, which Google resolves to the place;
/// 4. the coordinates, then the bare name.
Uri placeMapsUri({
  required String name,
  String? address,
  String? area,
  double? latitude,
  double? longitude,
  String? googlePlaceId,
  String? googleMapsUri,
}) {
  final direct = googleMapsUri?.trim();
  if (direct != null && direct.isNotEmpty) {
    final parsed = Uri.tryParse(direct);
    if (parsed != null && parsed.hasScheme) return parsed;
  }
  String? clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  final title = clean(name);
  final placeId = clean(googlePlaceId);
  final where = clean(address) ?? clean(area);
  final String query;
  if (title != null && placeId != null) {
    query = title;
  } else if (title != null) {
    query = where == null || where.contains(title) ? title : '$title $where';
  } else if (latitude != null && longitude != null) {
    query = '$latitude,$longitude';
  } else {
    query = where ?? '';
  }
  return Uri.https('www.google.com', '/maps/search/', <String, String>{
    'api': '1',
    'query': query,
    if (placeId != null) 'query_place_id': placeId,
  });
}

/// The spot's location as a link: a pin and its address in purple, underlined,
/// opening Google Maps at the place.
///
/// Google's own link for the place wins when it gave one; otherwise a search
/// pinned to the coordinates (and to Google's id for the place when known, so
/// the right listing opens rather than a bare pin), and failing those, the
/// name.
class SpotMapLink extends StatelessWidget {
  const SpotMapLink({
    super.key,
    required this.name,
    this.address,
    this.latitude,
    this.longitude,
    this.googlePlaceId,
    this.googleMapsUri,
  });

  final String name;

  /// Printed when known; otherwise the row reads "เปิดในแผนที่".
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? googlePlaceId;
  final String? googleMapsUri;

  /// Where the tap goes — see [placeMapsUri].
  Uri get uri => placeMapsUri(
        name: name,
        address: address,
        latitude: latitude,
        longitude: longitude,
        googlePlaceId: googlePlaceId,
        googleMapsUri: googleMapsUri,
      );

  Future<void> _open(BuildContext context) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened || !context.mounted) return;
    } catch (_) {
      if (!context.mounted) return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('เปิดแผนที่ไม่สำเร็จ')));
  }

  @override
  Widget build(BuildContext context) {
    final line = address?.trim();
    final label = line == null || line.isEmpty ? 'เปิดในแผนที่' : line;

    return Semantics(
      link: true,
      label: 'เปิด $name ในแผนที่',
      child: GestureDetector(
        key: const Key('spot-map-link'),
        onTap: () => _open(context),
        behavior: HitTestBehavior.opaque,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.location_on_outlined,
                size: 15,
                color: AppColors.postPurple,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.postPurple,
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.postPurple,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SpotLinkRow extends StatelessWidget {
  const SpotLinkRow({this.phone, this.dial, this.website});

  /// As printed.
  final String? phone;

  /// As dialled; spaces and dashes are dropped before it becomes `tel:`.
  final String? dial;
  final String? website;

  Future<void> _open(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No handler on this device (a simulator has no dialler) — nothing the
      // reader could act on.
    }
  }

  @override
  Widget build(BuildContext context) {
    final number = phone;
    final site = website;
    final siteUri = site == null ? null : Uri.tryParse(site);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            Icons.phone_in_talk_outlined,
            size: 14,
            color: AppColors.postPurple,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (number != null)
                _Link(
                  text: number,
                  onTap: () => _open(Uri(
                    scheme: 'tel',
                    path: (dial ?? number).replaceAll(RegExp(r'[\s-]'), ''),
                  )),
                ),
              if (number != null && siteUri != null)
                const Text(
                  '·',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              if (siteUri != null)
                _Link(text: 'เว็บร้าน', onTap: () => _open(siteUri)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.postPurple,
          fontSize: 13,
          height: 1.45,
          decoration: TextDecoration.underline,
          decorationColor: AppColors.postPurple,
        ),
      ),
    );
  }
}

/// The one tip worth passing on, with its label on the left the way the
/// design sets it.
class SpotTripHackRow extends StatelessWidget {
  const SpotTripHackRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.softScreen,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.handleChip,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.handleChipRing),
            ),
            child: const Text(
              'Trip Hack',
              style: TextStyle(
                color: Color(0xFF3F4642),
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF3F4642),
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContentGroup {
  _ContentGroup(this.title, this.sections);

  final String title;
  final List<TripContent> sections;
}
