import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/pluno_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/trip_facts.dart';
import '../../../../shared/widgets/cover_image.dart';

/// Two-per-row trip card, from Figma node 2480-48940.
///
/// The type and the creator ride on the cover; the row beneath the title
/// leads with how far away the trip is. Every optional field the feed may
/// omit — cover, distance, schedule, creator — drops out of the layout rather
/// than blanking the card.
///
/// [distanceLabel] and [featured] are passed in already resolved so the card
/// stays a pure view: Home and the ไปกัน board work them out from the same
/// feed, and Search leaves both off.
class PunGuideCard extends StatelessWidget {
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
  ///
  /// Deliberately no ⋯ on the cover any more: two cards per row leaves the
  /// photo little enough room without a disc sitting on it, and the menu is
  /// something a traveller reaches for rarely and on purpose. Long press is
  /// the whole affordance now — [onDelete] still gets its own button, because
  /// that one is reached often and there is no undo behind it.
  final VoidCallback? onMore;

  /// Whether this row belongs to the traveller looking at it.
  ///
  /// A wall of their own trips says so once, for the whole wall. Two things
  /// turn on it: the creator pill goes (they know whose these are, and the
  /// cover has better uses for the width), and a tally nobody has added to
  /// disappears instead of leaving a bare icon they cannot act on.
  final bool isMine;

  /// Only the cover has a fixed shape; the card is as tall as its own text.
  ///
  /// A tenth taller than the 0.97 square it used to be — the photo is what
  /// the wall is read for, so it takes the extra height, not the text.
  static const double coverAspectRatio = 0.88;

  /// Shared with [PuntokCard], which sits in the same walls — two radii on
  /// one wall reads as a mistake.
  static const double cornerRadius = 6;

  /// Breathing room round the title, the place line and the counts. The
  /// cover has none: it runs to the card's own edge.
  static const double contentPadding = 3.8;

  /// The cover's corner holds delete and nothing else.
  ///
  /// Bookmarking moved down to the counts row, where the save tally already
  /// sits — one place to read the number and one place to change it, instead
  /// of a button up here that said the same thing twice. ⋯ left the corner
  /// too; see [onMore].
  Widget? _corner(BuildContext context) {
    if (onDelete case final onDelete?) {
      return _CornerButton(
        icon: Icons.delete_outline,
        tooltip: 'ลบทริป',
        color: AppColors.brandOrangeDeep,
        onTap: onDelete,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cover = trip.coverImage?.urls.large;
    final guide = trip.type.isPost;
    // One accent per card: the chip in front of the type label and the
    // distance pill are the same colour, so the type reads at a glance.
    final accent = guide ? AppColors.cardGuideAccent : AppColors.cardPlanAccent;
    // What reads on top of that accent, in the type pill and again in the
    // distance chip: the lime wants the violet back, the violet wants white.
    final onAccent = guide ? AppColors.cardPlanAccent : Colors.white;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onDelete == null ? onMore : null,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          // Seventy per cent off the 20 it wore: the reference's cards are
          // all but square-cornered, and the cover fills more of them for it.
          borderRadius: BorderRadius.circular(PunGuideCard.cornerRadius),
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
                  // Keeps the pills legible over a bright sky or a beach.
                  const _CoverScrim(),
                  // The type is the first thing to read, so it takes the
                  // corner the eye starts in and wears the accent solid
                  // rather than hiding inside the dark pill it used to share
                  // with the creator.
                  Positioned(
                    top: 10,
                    left: 10,
                    // Room kept for the delete disc opposite, nothing more:
                    // the Top PunGuide badge moved to the bottom corner so a
                    // type word never has to share this line with it.
                    right: onDelete == null ? 10 : 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _TypePill(
                        guide: guide,
                        accent: accent,
                        onAccent: onAccent,
                      ),
                    ),
                  ),
                  if (_corner(context) case final corner?)
                    Positioned(top: 10, right: 10, child: corner),
                  // The bottom line: who made it on the left, and the badge
                  // on the right. The badge sat up top until the type pill
                  // took that corner, and two pills there left neither room
                  // to say its whole word on a card half a phone wide.
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Row(
                      children: [
                        // Whose trip this is only tells the traveller
                        // something on someone else's wall. Expanded rather
                        // than Flexible so the badge is pushed to the far
                        // end even when the name beside it bows out — see
                        // [_CreatorPill], which decides that for itself.
                        if (!isMine)
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _CreatorPill(creator: trip.creator),
                            ),
                          )
                        else
                          const Spacer(),
                        if (featured) ...[
                          const SizedBox(width: 6),
                          // Flexible, because on the narrowest phone the
                          // badge is wider than the half-card line it sits
                          // on. It never truncates at a real width; this is
                          // what keeps the bottom of the cover from
                          // overflowing when one does not fit.
                          const Flexible(child: _FeaturedBadge()),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                contentPadding,
                contentPadding,
                contentPadding,
                contentPadding + 2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.cardTitle,
                      fontSize: 14,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _PlaceLine(
                    destination: trip.destination,
                    distanceLabel: distanceLabel,
                    accent: accent,
                    onAccent: onAccent,
                  ),
                  const SizedBox(height: 6),
                  _StatsLine(
                    trip: trip,
                    saved: saved ?? trip.isSaved,
                    liked: liked ?? trip.isLiked,
                    onSave: onSave,
                    onLike: onLike,
                    isMine: isMine,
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

class _CoverScrim extends StatelessWidget {
  const _CoverScrim();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          stops: const [0, 0.38, 1],
          colors: [
            Colors.black.withValues(alpha: 0.55),
            Colors.black.withValues(alpha: 0.12),
            Colors.transparent,
          ],
        ),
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

/// The dark pill the cover's two labels share.
class _CoverPill extends StatelessWidget {
  const _CoverPill({required this.leading, required this.label});

  final Widget leading;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(3, 3, 9, 3),
      decoration: BoxDecoration(
        color: AppColors.cardCoverPill.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(99),
      ),
      // ClipRect so a pill squeezed below even its badge width trims rather
      // than painting outside itself — two pills on one cover can get that
      // tight at 320pt.
      child: ClipRect(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [leading, const SizedBox(width: 5), Flexible(child: label)],
        ),
      ),
    );
  }
}

/// "คู่มือ" or "แผนทริป", behind a badge in the card's accent.
/// What the trip is, in the cover's top-left corner.
///
/// Solid accent rather than the dark pill it used to share with the creator:
/// up here it is the one label that has to carry across a thumbnail, and the
/// colour says as much as the word does — lime is a guide, violet is a plan.
class _TypePill extends StatelessWidget {
  const _TypePill({
    required this.guide,
    required this.accent,
    required this.onAccent,
  });

  final bool guide;
  final Color accent;

  /// The glyph and the label both take this — one colour, so the pill reads
  /// as a single object rather than an icon sitting next to a word.
  final Color onAccent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5.75, 2.3, 6.9, 2.3),
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            guide
                ? 'assets/icons/trip_guide.svg'
                : 'assets/icons/trip_plan.svg',
            width: 10.35,
            height: 10.35,
            colorFilter: ColorFilter.mode(onAccent, BlendMode.srcIn),
          ),
          const SizedBox(width: 3.45),
          Flexible(
            child: Text(
              guide ? 'คู่มือ' : 'แผนทริป',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: onAccent,
                // Every metric on this pill is the halved set grown back by
                // 15%: the label was legible but the pill had shrunk past
                // what the cover's top-left corner can carry.
                fontSize: 10.35,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar and name, on the same pill as the type.
class _CreatorPill extends StatelessWidget {
  const _CreatorPill({required this.creator});

  /// Absent once the owner deletes their account.
  final TripCreator? creator;

  /// Under this the pill is an avatar and an ellipsis, which says less than
  /// nothing. A narrow card that is also wearing the Top PunGuide badge runs
  /// out of line here, and drops the name rather than crushing it: the badge
  /// is the rarer thing to say, so it keeps the room.
  static const double _minWidth = 56;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < _minWidth
          ? const SizedBox.shrink()
          : _pill(),
    );
  }

  Widget _pill() {
    final avatar = creator?.avatarUrl;

    return _CoverPill(
      leading: Container(
        width: 18,
        height: 18,
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Colors.white24,
          shape: BoxShape.circle,
        ),
        child: avatar != null
            ? CoverImage(source: avatar, fit: BoxFit.cover)
            : const Icon(Icons.person, size: 11, color: Colors.white),
      ),
      label: Text(
        creator?.name ?? 'ผู้ใช้ที่ถูกลบ',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// The distance chip in the card's accent, then where the trip goes.
class _PlaceLine extends StatelessWidget {
  const _PlaceLine({
    required this.destination,
    required this.accent,
    required this.onAccent,
    this.distanceLabel,
  });

  final String destination;
  final Color accent;
  final Color onAccent;
  final String? distanceLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (distanceLabel case final label?) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: onAccent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        const Icon(
          Icons.location_on,
          size: 12,
          color: AppColors.cardPlanAccent,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Text(
            destination,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.cardPlanAccent,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// What the trip is made of on the left, remixes, hearts and the bookmark on
/// the right.
///
/// The left half is [tripFactsLine], so a post prints its places where a plan
/// prints its days and budget rather than leaving the line blank.
///
/// The right half is three tallies in one row, in the order the traveller is
/// likeliest to reach for them: how many people have remixed the trip, how
/// many have hearted it, and how many have bookmarked it. Each carries its own
/// count — `remixCount`, `likeCount`, `saveCount` — and the heart and the
/// bookmark move theirs by one for the traveller's own unsent tap.
class _StatsLine extends StatelessWidget {
  const _StatsLine({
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
  ///
  /// The row was fetched with `likeCount`/`isLiked` as they stood then; a tap
  /// since is held outside the row, so the number has to be moved here or it
  /// would sit still while the heart fills.
  int get _likeCount {
    if (liked == trip.isLiked) return trip.likeCount;
    return liked ? trip.likeCount + 1 : math.max(0, trip.likeCount - 1);
  }

  /// [_likeCount] for the bookmark.
  int get _saveCount {
    if (saved == trip.isSaved) return trip.saveCount;
    return saved ? trip.saveCount + 1 : math.max(0, trip.saveCount - 1);
  }

  /// The tallies this card actually shows, left to right. Built as a list so
  /// the gaps between them do not have to restate which ones are present.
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
      // On their own card the bookmark is a readout like the others: there is
      // nothing to save, but how many people did is still worth seeing.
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
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                for (final (index, fact) in tripFactsParts(trip).indexed) ...[
                  if (index > 0)
                    const TextSpan(
                      text: ' • ',
                      style: TextStyle(color: AppColors.cardPlanAccent),
                    ),
                  TextSpan(text: fact),
                ],
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.cardFacts,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 6),
        ConstrainedBox(
          // Capped so a long duration + budget run can never push the counts
          // off a 320pt phone. Wider than it was, for the third tally.
          constraints: const BoxConstraints(maxWidth: 104),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, tally) in _tallies.indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  tally,
                ],
              ],
            ),
          ),
        ),
      ],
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
  /// card's own accent, which is how every untapped tally reads.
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
        Icon(icon, size: 13, color: activeColor ?? AppColors.cardPlanAccent),
        if (count != null && count > 0) ...[
          const SizedBox(width: 3),
          Text(
            compactCount(count),
            style: const TextStyle(
              color: AppColors.cardFacts,
              fontSize: 11,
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
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: row,
        ),
      );
    }
    return row;
  }
}
