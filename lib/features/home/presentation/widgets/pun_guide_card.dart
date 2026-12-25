import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/pluno_api.dart';
import '../../../../core/config/feature_flags.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/trip_facts.dart';
import '../../../../shared/widgets/ai_badges.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../create_trip/domain/plan_labels.dart';

/// Two-per-row trip card, redrawn 2026-12-15 from references 15 / 16.
///
/// The photo now carries almost nothing: a disc in the corner saying what the
/// trip is, and a band of facts laid across its foot. Everything else moved
/// down into the card's own white — who wrote it and what it is about on one
/// line, the title under that, then how far away it is, where it goes and how
/// many people have remixed it.
///
/// What changed, and why it is worth knowing when reading this file:
///
///  * the creator left the cover for a row of their own, with their style
///    tags opposite them as round chips;
///  * the duration and the price left the text block for the band, which is
///    the card's one strong colour;
///  * a plan's palette is no longer solid violet but a cool blue that runs
///    into lavender — the corner disc stays violet, so the two types are
///    still told apart where the eye lands first.
///
/// [distanceLabel] and [featured] are passed in already resolved so the card
/// stays a pure view: Home and the ไปกัน board work them out from the same
/// feed, and Search leaves both off.
class PunGuideCard extends StatelessWidget {
  /// Lets a test take hold of the corner disc that says what the trip is.
  /// It carries a glyph and no words, so there is no label to find it by.
  static const typeBadgeKey = Key('trip-type-badge');

  /// The band of facts across the foot of the photo.
  static const factsBandKey = Key('trip-facts-band');

  /// The "Ai" disc beside the type, on a post an AI Influencer wrote.
  static const aiDiscKey = Key('trip-ai-disc');

  const PunGuideCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.onSave,
    this.onLike,
    this.distanceLabel,
    this.featured = false,
    this.saved,
    this.liked,
    this.onDelete,
    this.onMore,
    this.isMine = false,
  });

  final TripListItem trip;
  final VoidCallback onTap;

  /// Null leaves the bookmark inert — a readout rather than a button. A wall
  /// of the traveller's own trips passes null, because you cannot bookmark
  /// your own trip; say so with [isMine] as well, which is what the card
  /// reads for the rest of its decisions.
  final VoidCallback? onSave;

  /// Null leaves the heart inert, the same way [onSave] does for the
  /// bookmark. A wall of the traveller's own trips passes null: the likes are
  /// other people's, so the heart there is a readout.
  final VoidCallback? onLike;

  /// "2.3 Km", or null when the destination has no coordinates.
  final String? distanceLabel;

  /// Whether this row wears the Top PunGuide badge.
  final bool featured;

  /// The bookmark as it stands now, when something outside the row is keeping
  /// track — the board flips one on a card that sits in two walls at once.
  /// Null falls back to what the row itself came back with.
  final bool? saved;

  /// The heart as it stands now, when something outside the row is keeping
  /// track — same reason as [saved]. Null falls back to the row's own
  /// `isLiked`.
  final bool? liked;

  /// Turns the corner button into a delete. Only a wall of the traveller's
  /// *own* trips passes this: bookmarking your own trip does nothing, so the
  /// slot is better spent on the one action that belongs there.
  final VoidCallback? onDelete;

  /// Report the post or block its creator, on a long press anywhere on the
  /// card. Walls of other people's trips pass it; it gives way to [onDelete]
  /// on a wall of the traveller's own.
  final VoidCallback? onMore;

  /// Whether this row belongs to the traveller looking at it.
  ///
  /// A wall of their own trips says so once, for the whole wall. Two things
  /// turn on it: the creator row goes (they know whose these are), and a
  /// tally nobody has added to disappears instead of leaving a bare icon they
  /// cannot act on.
  final bool isMine;

  /// Only the cover has a fixed shape; the card is as tall as its own text.
  ///
  /// Taller than the 1.09 the reference was drawn at — the photo was given
  /// back 30% of its height, which puts it a little taller than it is wide
  /// again. The band and the three lines under it are unchanged, so the
  /// whole card grows by exactly what the photo took.
  static const double coverAspectRatio = 1.09 / 1.3;

  /// Shared with [PuntokCard], which sits in the same walls — two radii on
  /// one wall reads as a mistake.
  static const double cornerRadius = 8;

  /// Breathing room round the creator row, the title and the place line. The
  /// cover and its band have none: they run to the card's own edge.
  static const double contentPadding = 5;

  /// What this trip's four surfaces are painted in.
  _CardPalette get _palette =>
      trip.type.isPost ? _CardPalette.guide : _CardPalette.plan;

  /// The cover's corner holds delete, or the Top PunGuide badge.
  ///
  /// Never both: a wall of the traveller's own trips is the only one that
  /// passes [onDelete], and it does not mark anything featured.
  Widget? _corner() {
    if (onDelete case final onDelete?) {
      return _CornerButton(
        icon: Icons.delete_outline,
        tooltip: 'ลบทริป',
        color: AppColors.brandOrangeDeep,
        onTap: onDelete,
      );
    }
    return featured ? const _FeaturedBadge() : null;
  }

  @override
  Widget build(BuildContext context) {
    final cover = trip.coverImage?.urls.large;
    final palette = _palette;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onDelete == null ? onMore : null,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(cornerRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: coverAspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover != null)
                    CoverImage(source: cover, fit: BoxFit.cover)
                  else
                    const _MissingCover(),
                  // No scrim any more: nothing on the photo is bare type.
                  // Every mark up here carries its own fill.
                  Positioned(
                    top: 7,
                    left: 7,
                    // Room kept for whatever took the opposite corner.
                    right: _corner() == null ? 7 : 44,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _TypeDisc(guide: trip.type.isPost, palette: palette),
                        // An AI Influencer wrote this. The words that used to
                        // ride here ("สร้างโดย AI") do not fit a card half a
                        // phone wide beside everything else the corner now
                        // holds; the open post still spells it out in full.
                        if (trip.isAiGenerated) ...[
                          const SizedBox(width: 5),
                          const _AiDisc(),
                        ],
                        // A real traveller's own plan, laid out by the
                        // wizard. Last, and Flexible, so it is what gives way
                        // on the rare card wearing all three. Hidden for now
                        // behind [kAiPlanChipEnabled]: it reads too close to
                        // the "Ai ทริป" tab, which is about who posted.
                        if (kAiPlanChipEnabled && trip.planMode == PlanMode.ai) ...[
                          const SizedBox(width: 5),
                          const Flexible(child: AiPlanChip()),
                        ],
                      ],
                    ),
                  ),
                  if (_corner() case final corner?)
                    Positioned(top: 7, right: 7, child: corner),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _FactsBand(trip: trip, palette: palette),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                contentPadding,
                7,
                contentPadding,
                10,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Whose trip this is only tells the traveller something on
                  // someone else's wall. On their own the row goes entirely,
                  // style chips included — they are the creator's shorthand,
                  // not the trip's.
                  if (!isMine) ...[
                    _CreatorLine(trip: trip, palette: palette),
                    const SizedBox(height: 9),
                  ],
                  Text(
                    trip.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.cardTitle,
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 11),
                  _PlaceLine(
                    destination: trip.destination,
                    distanceLabel: distanceLabel,
                    palette: palette,
                    tallies: _Tallies(
                      trip: trip,
                      saved: saved ?? trip.isSaved,
                      liked: liked ?? trip.isLiked,
                      onSave: onSave,
                      onLike: onLike,
                      isMine: isMine,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The four surfaces a card paints, in the one type's colours.
///
/// Held as a value rather than read off [AppColors] at each use so a widget
/// deep in the card cannot pick the lime band and the blue pill by mistake.
@immutable
class _CardPalette {
  const _CardPalette({
    required this.disc,
    required this.band,
    required this.bandEnd,
    required this.chip,
    required this.pill,
    required this.ink,
    required this.creator,
  });

  static const guide = _CardPalette(
    disc: AppColors.cardGuideDisc,
    band: AppColors.cardGuideBand,
    // Flat: only a plan's band moves across the card.
    bandEnd: AppColors.cardGuideBand,
    chip: AppColors.cardGuideChip,
    pill: AppColors.cardGuidePill,
    ink: AppColors.cardGuideInk,
    creator: AppColors.cardCreatorGuide,
  );

  static const plan = _CardPalette(
    disc: AppColors.cardPlanDisc,
    band: AppColors.cardPlanBandStart,
    bandEnd: AppColors.cardPlanBandEnd,
    chip: AppColors.cardPlanChip,
    pill: AppColors.cardPlanPill,
    ink: AppColors.cardPlanInk,
    creator: AppColors.cardCreatorPlan,
  );

  /// The corner disc, and the only place a plan is still solid violet.
  final Color disc;

  /// The band across the foot of the photo, left edge to right edge.
  final Color band;
  final Color bandEnd;

  /// The round style chips beside the creator's name.
  final Color chip;

  /// The distance pill on the place line.
  final Color pill;

  /// Every word written on [band], [chip] and [pill], and the style glyphs.
  final Color ink;

  /// The creator's name, which is on the card's own white rather than on one
  /// of the four surfaces, and so is not [ink].
  final Color creator;

  /// What a glyph drawn on [disc] is painted in: the lime wants the violet
  /// back, the violet wants white.
  Color get onDisc => disc == AppColors.cardGuideDisc ? ink : Colors.white;
}

/// "3.5K" — compact enough for a card half a phone wide.
///
/// A round thousand loses its decimal: the design prints "2K", not "2.0K".
String compactCount(int value) {
  if (value < 1000) return '$value';
  final thousands = value / 1000;
  if (thousands >= 10) return '${thousands.round()}K';

  final text = thousands.toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}K';
}

class _MissingCover extends StatelessWidget {
  const _MissingCover();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFFEDEAE6),
      child: Center(
        child: Icon(Icons.photo_outlined, color: Color(0xFFB4ADA6), size: 26),
      ),
    );
  }
}

class _FeaturedBadge extends StatelessWidget {
  const _FeaturedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 9, 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Text(
        'Top PunGuide',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A white disc in the cover's corner.
class _CornerButton extends StatelessWidget {
  const _CornerButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}

/// What the trip is, in the cover's top-left corner: a disc in the type's
/// own colour carrying its glyph and nothing else.
class _TypeDisc extends StatelessWidget {
  const _TypeDisc({required this.guide, required this.palette});

  final bool guide;
  final _CardPalette palette;

  static const double _size = 22;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: PunGuideCard.typeBadgeKey,
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: palette.disc, shape: BoxShape.circle),
      child: SvgPicture.asset(
        guide ? 'assets/icons/trip_guide.svg' : 'assets/icons/trip_plan.svg',
        width: 12,
        height: 12,
        colorFilter: ColorFilter.mode(palette.onDisc, BlendMode.srcIn),
      ),
    );
  }
}

/// The "Ai" disc: an AI Influencer wrote this post.
///
/// Its own gradient rather than either type's palette, because it says
/// something about who is speaking, not about what the trip is.
class _AiDisc extends StatelessWidget {
  const _AiDisc();

  static const double _size = 22;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: PunGuideCard.aiDiscKey,
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [AppColors.cardAiDiscStart, AppColors.cardAiDiscEnd],
        ),
      ),
      child: SvgPicture.asset(
        'assets/icons/ai_wordmark.svg',
        width: 12,
        height: 11,
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      ),
    );
  }
}

/// How long the trip is and what it costs, laid across the foot of the photo.
///
/// The card's one strong colour. A plan's runs blue into lavender from edge
/// to edge; a guide's is flat lime.
///
/// A trip with nothing to say — a post with no located sections, a plan with
/// neither dates nor a price — leaves the band off rather than drawing an
/// empty strip of colour over the photo.
class _FactsBand extends StatelessWidget {
  const _FactsBand({required this.trip, required this.palette});

  final TripListItem trip;
  final _CardPalette palette;

  static const double height = 27;

  @override
  Widget build(BuildContext context) {
    final parts = tripFactsParts(trip);
    if (parts.isEmpty) return const SizedBox.shrink();

    return Container(
      key: PunGuideCard.factsBandKey,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [palette.band, palette.bandEnd],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 15,
            height: 15,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.payments_outlined, size: 10, color: palette.ink),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  for (final (index, fact) in parts.indexed) ...[
                    if (index > 0) const TextSpan(text: '  •  '),
                    TextSpan(text: fact),
                  ],
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.ink,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who wrote it on the left, what they travel for on the right.
class _CreatorLine extends StatelessWidget {
  const _CreatorLine({required this.trip, required this.palette});

  final TripListItem trip;
  final _CardPalette palette;

  static const double _avatar = 18;

  /// At most two chips: a trip can carry half a dozen tags and the line has
  /// room for two without crowding the name off it.
  static const int _maxStyles = 2;

  /// The styles that ship with artwork. `adventure` has a label but no file,
  /// so it is dropped rather than thrown at the asset bundle.
  static const _drawn = <TravelStyle>{
    TravelStyle.beach,
    TravelStyle.mountain,
    TravelStyle.nature,
    TravelStyle.local,
    TravelStyle.culture,
    TravelStyle.food,
    TravelStyle.cafe,
    TravelStyle.nightlife,
    TravelStyle.shopping,
  };

  /// The trip's tags, as far as they are styles the app has a glyph for.
  ///
  /// `tags` is styles and custom styles already merged, and the feed sends
  /// them as the **Thai labels** the chips were picked by ("วัฒนธรรม"), not
  /// as the wire values. So this reads [styleByLabel] first and only falls
  /// back to [TravelStyle.from] — a tag that is neither (anything typed into
  /// "+ เพิ่ม") simply has no glyph and drops out.
  List<TravelStyle> get _styles {
    final seen = <TravelStyle>{};
    for (final tag in trip.tags) {
      final style = styleByLabel[tag.trim()] ?? TravelStyle.from(tag);
      if (style != null && _drawn.contains(style)) seen.add(style);
      if (seen.length == _maxStyles) break;
    }
    return seen.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final creator = trip.creator;
    final avatar = creator?.avatarUrl;
    final face = Container(
      width: _avatar,
      height: _avatar,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFFE6E2DC),
        shape: BoxShape.circle,
      ),
      child: avatar != null
          ? CoverImage(source: avatar, fit: BoxFit.cover)
          : const Icon(Icons.person, size: 11, color: Colors.white),
    );

    return Row(
      children: [
        if (creator?.isAiCreator != true)
          face
        else
          // Low and to the right, overlapping the rim — the same corner the
          // ครีเอเตอร์ rail puts it on, so the mark means one thing wherever
          // a face appears.
          Stack(
            clipBehavior: Clip.none,
            children: [
              face,
              const Positioned(
                right: -2,
                bottom: -1,
                child: AiCreatorMark(size: 10),
              ),
            ],
          ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            creator?.name ?? 'ผู้ใช้ที่ถูกลบ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.creator,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (final style in _styles) ...[
          const SizedBox(width: 4),
          _StyleChip(style: style, palette: palette),
        ],
      ],
    );
  }
}

/// One round chip carrying a travel style's glyph and no words.
class _StyleChip extends StatelessWidget {
  const _StyleChip({required this.style, required this.palette});

  final TravelStyle style;
  final _CardPalette palette;

  static const double _size = 18;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: palette.chip, shape: BoxShape.circle),
      child: SvgPicture.asset(
        'assets/icons/styles/${style.wire}.svg',
        width: 10,
        height: 10,
        colorFilter: ColorFilter.mode(palette.ink, BlendMode.srcIn),
      ),
    );
  }
}

/// How far away, where it goes, and the tallies — the card's last line.
class _PlaceLine extends StatelessWidget {
  const _PlaceLine({
    required this.destination,
    required this.palette,
    required this.tallies,
    this.distanceLabel,
  });

  final String destination;
  final _CardPalette palette;
  final Widget tallies;
  final String? distanceLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (distanceLabel case final label?) ...[
          // Sized to its own text, never squeezed: a clipped "9,4…" says less
          // than nothing, while a clipped place name still reads. The place
          // below is [Expanded], so it is the one that gives way when this
          // line runs out of room.
          Container(
            height: 16,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: palette.pill,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: palette.ink,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 5),
        ],
        const Icon(Icons.location_on_outlined,
            size: 11, color: AppColors.cardFacts),
        const SizedBox(width: 2),
        // Loose rather than [Expanded]: on a narrow card this and the tallies
        // share what the distance leaves, and a half-written place name still
        // reads where a half-written distance does not.
        Flexible(
          child: Text(
            destination,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.cardFacts,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 4),
        // Scaled down, never clipped: the tallies are buttons, so losing the
        // end of the row would take the save and the like with it.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: tallies,
          ),
        ),
      ],
    );
  }
}

/// Remixes, hearts and the bookmark, right-aligned on the place line.
///
/// The reference draws the remix tally alone. The heart and the bookmark are
/// kept because dropping them would take the only way to save or like a trip
/// from the wall — they are buttons, not decoration. Each carries its own
/// count, and the heart and the bookmark move theirs by one for the
/// traveller's own unsent tap.
class _Tallies extends StatelessWidget {
  const _Tallies({
    required this.trip,
    required this.saved,
    required this.liked,
    required this.isMine,
    this.onSave,
    this.onLike,
  });

  final TripListItem trip;
  final bool saved;
  final bool liked;
  final bool isMine;

  /// Null leaves the bookmark a readout rather than a button.
  final VoidCallback? onSave;

  /// Null leaves the heart a readout rather than a button.
  final VoidCallback? onLike;

  /// A tally nobody has added to yet is still worth an icon on someone else's
  /// card — it is the affordance. On the traveller's own card there is nothing
  /// to do with it, so a zero leaves no trace at all.
  bool _shows(int count) => count > 0 || !isMine;

  /// What the heart should read, with the traveller's own unsent tap counted.
  int get _likeCount {
    if (liked == trip.isLiked) return trip.likeCount;
    return liked ? trip.likeCount + 1 : math.max(0, trip.likeCount - 1);
  }

  /// [_likeCount] for the bookmark.
  int get _saveCount {
    if (saved == trip.isSaved) return trip.saveCount;
    return saved ? trip.saveCount + 1 : math.max(0, trip.saveCount - 1);
  }

  List<Widget> get _tallies {
    return <Widget>[
      if (_shows(trip.remixCount))
        _Stat(icon: Icons.shuffle, count: trip.remixCount),
      if (_shows(_likeCount))
        _Stat(
          icon: liked ? Icons.favorite : Icons.favorite_border,
          count: _likeCount,
          activeColor: liked ? AppColors.cardLiked : null,
          onTap: onLike,
        ),
      if (_shows(_saveCount))
        _Stat(
          icon: saved ? Icons.bookmark : Icons.bookmark_border,
          count: _saveCount,
          activeColor: saved ? AppColors.cardPlanAccent : null,
          onTap: isMine ? null : onSave,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      // Capped so a long place name can never push the counts off a 320pt
      // phone, and so the counts can never crush the place name either.
      constraints: const BoxConstraints(maxWidth: 98),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, tally) in _tallies.indexed) ...[
              if (index > 0) const SizedBox(width: 7),
              tally,
            ],
          ],
        ),
      ),
    );
  }
}

/// One tally. The count is dropped at zero — the icon alone reads as "none
/// yet" without the noise of a 0 on every fresh card — and a null count means
/// there is no number to print at all.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    this.count,
    this.activeColor,
    this.onTap,
  });

  final IconData icon;

  /// Null prints no number.
  final int? count;

  /// What the icon wears once the traveller has tapped it. Null leaves it the
  /// card's own violet, which is how every untapped tally reads.
  final Color? activeColor;

  /// Null leaves the tally inert, which is the case for every one but the
  /// heart and the bookmark on someone else's card.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: activeColor ?? AppColors.cardPlanAccent),
        if (count != null && count > 0) ...[
          const SizedBox(width: 3),
          Text(
            compactCount(count),
            style: const TextStyle(
              color: AppColors.cardFacts,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );

    if (onTap case final onTap?) {
      return GestureDetector(
        onTap: onTap,
        // Opaque, so the tap stops here instead of opening the trip behind it,
        // and so the padding counts as part of the target.
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
          child: row,
        ),
      );
    }
    return row;
  }
}
