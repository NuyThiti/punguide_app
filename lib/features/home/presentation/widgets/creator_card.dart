import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/pluno_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../create_trip/domain/plan_labels.dart';
import '../../domain/creator.dart';

/// One plate on the "Ai ครีเอเตอร์" rail: a photo from their trips, their
/// face ringed in the brand sweep, their name, and what they mostly post
/// about.
class CreatorCard extends StatelessWidget {
  const CreatorCard({
    super.key,
    required this.creator,
    required this.onTap,
  });

  final Creator creator;
  final VoidCallback onTap;

  /// Same width as a destination plate, so the two rails line up column for
  /// column as the traveller scrolls past them.
  static const double width = 154;

  /// A fifth shorter than the 168 it was drawn at. The width is untouched, so
  /// the two rails still line up column for column.
  ///
  /// Nothing inside it shrank: what gave way is the room round the parts.
  /// The face, the name and the pill add up to 131 of the 134, which is why
  /// the padding below is tighter than a card this size would otherwise want
  /// — see [_StylePill.height] before taking any of it back.
  static const double height = 134;

  static const double _avatar = 62;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (creator.coverImage case final image?)
                CoverImage(source: image, fit: BoxFit.cover)
              else
                const ColoredBox(color: Color(0xFFE6E2DC)),
              // Enough scrim to carry white text over whatever photo lands
              // here, without turning the card into a black tile.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.45, 1],
                    colors: [
                      Colors.black.withValues(alpha: 0.18),
                      Colors.black.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.45),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    _RingedAvatar(avatarUrl: creator.avatarUrl),
                    const SizedBox(height: 6),
                    Text(
                      creator.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        // Down from the 18 this was drawn at: halved, then
                        // taken back up 30%.
                        color: Colors.white,
                        fontSize: 12,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (creator.style case final style?) _StylePill(style),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The face, inside the ring, with the assistant's mark on its shoulder.
class _RingedAvatar extends StatelessWidget {
  const _RingedAvatar({required this.avatarUrl});

  final String? avatarUrl;

  /// The ring's own weight. Thin enough to read as a rim rather than a second
  /// circle, which is what the mock draws.
  static const double _ring = 2.5;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: CreatorCard._avatar,
      height: CreatorCard._avatar,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: CreatorCard._avatar,
            height: CreatorCard._avatar,
            padding: const EdgeInsets.all(_ring),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  AppColors.creatorRingStart,
                  AppColors.creatorRingEnd,
                ],
              ),
            ),
            child: ClipOval(
              child: avatarUrl == null
                  ? const ColoredBox(
                      color: Colors.white24,
                      child: Icon(
                        Icons.person,
                        size: 28,
                        color: Colors.white,
                      ),
                    )
                  : CoverImage(source: avatarUrl!, fit: BoxFit.cover),
            ),
          ),
          // Low and to the right, overlapping the rim the way a badge on a
          // chat avatar does.
          Positioned(
            right: -2,
            bottom: 2,
            // The badge carries its own radial gradient and white sparkles,
            // so it is drawn whole — no container, no tint.
            child: SvgPicture.asset(
              'assets/icons/ai_badge.svg',
              width: 24,
              height: 25,
            ),
          ),
        ],
      ),
    );
  }
}

/// "สายอาหาร", "สายภูเขา" — their most-used style tag, read as a sentence.
class _StylePill extends StatelessWidget {
  const _StylePill(this.style);

  /// Four shorter than the 32 it was drawn at, which is part of how the card
  /// lost a fifth of its height without the face losing any of its size.
  static const double height = 23;

  final TravelStyle style;

  /// The styles that ship with artwork. `adventure` has a label but no file,
  /// so a pill for it draws its text alone rather than throwing at the asset
  /// bundle.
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

  @override
  Widget build(BuildContext context) {
    final label = styleLabel(style);
    if (label == null) return const SizedBox.shrink();

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_drawn.contains(style)) ...[
            SvgPicture.asset(
              'assets/icons/styles/${style.wire}.svg',
              width: 15,
              height: 15,
              colorFilter: const ColorFilter.mode(
                AppColors.foreground,
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              'สาย$label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                // Down from the 13 this was drawn at: halved, then taken
                // back up 30%. Still small for a 32pt pill, but it is the
                // supporting line on the card, not its name.
                color: AppColors.foreground,
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
