/// The three marks that say an AI had a hand in what is on screen.
///
/// They answer three different questions and are deliberately not one widget
/// with a flag, because they are not interchangeable:
///
///  * [AiPostBadge] — `isAiGenerated`: an AI Influencer wrote this post.
///    Nobody went anywhere. **This one is not optional**: wherever the field
///    is true, the badge shows.
///  * [AiCreatorMark] — `isAiCreator`: the *account* is an AI Influencer.
///    A small sparkle on the avatar, the same one the "Ai ครีเอเตอร์" rail
///    already wears.
///  * [AiPlanChip] — `planMode == PlanMode.ai`: a real traveller used the AI
///    wizard to lay their own trip out. The least of the three — it says
///    something about a tool, not about who is speaking. **Hidden on cards**
///    behind `kAiPlanChipEnabled`, which is off: beside the "Ai ทริป" tab it
///    was read as "this is an AI trip", which is the other question.
///
/// All three read false/absent as "not AI", so a server that has not grown
/// the columns yet simply shows nothing rather than guessing.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_colors.dart';

/// "✨ สร้างโดย AI" — the post was written by an AI Influencer.
///
/// Dark and translucent, because it lives over a photo: a card's cover, and
/// the hero on the open post. The glyph is the tintable sparkle, drawn white.
class AiPostBadge extends StatelessWidget {
  const AiPostBadge({super.key, this.compact = false});

  /// Lets a test find the badge without matching its Thai label.
  static const badgeKey = Key('ai-post-badge');

  /// The card's version: smaller type and tighter padding, for a cover half
  /// a phone wide that is already carrying a type disc and a creator pill.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fontSize = compact ? 9.0 : 11.0;
    final glyph = compact ? 10.0 : 13.0;

    return Container(
      key: badgeKey,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 9,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/icons/ai_glyph.svg',
            width: glyph,
            height: glyph,
            colorFilter: const ColorFilter.mode(
              Colors.white,
              BlendMode.srcIn,
            ),
          ),
          SizedBox(width: compact ? 3 : 5),
          Flexible(
            child: Text(
              'สร้างโดย AI',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The sparkle that marks an account as an AI Influencer, sized to sit on the
/// corner of an avatar.
///
/// The art carries its own radial gradient and white sparkles, so it is drawn
/// whole — no container behind it and no tint over it.
class AiCreatorMark extends StatelessWidget {
  const AiCreatorMark({super.key, this.size = 14});

  /// Lets a test find the mark on an avatar it cannot read a label off.
  static const markKey = Key('ai-creator-mark');

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/ai_badge.svg',
      key: markKey,
      width: size,
      height: size,
    );
  }
}

/// "✨ AI แผนทริป" — a person's own plan, laid out by the wizard.
///
/// Solid violet with white type, so it sits on a cover beside [AiPostBadge]
/// and still reads as a different kind of thing: the black pill is about who
/// wrote the post, this one is about the tool the owner planned with.
///
/// It started under the cover, next to "N สถานที่" as the API note suggests.
/// On a wall two cards wide there is no room there — the label ellipsised to
/// "AI…", which says nothing — so it moved up to the photo, where the type
/// disc already is.
class AiPlanChip extends StatelessWidget {
  const AiPlanChip({super.key});

  /// Lets a test find the chip without matching its label.
  static const chipKey = Key('ai-plan-chip');

  @override
  Widget build(BuildContext context) {
    return Container(
      key: chipKey,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.cardPlanAccent,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/icons/ai_glyph.svg',
            width: 10,
            height: 10,
            colorFilter: const ColorFilter.mode(
              Colors.white,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 3),
          // Flexible, because this sits on the same line as the trip's facts
          // on a card half a phone wide: the label gives way rather than
          // pushing the row off its own edge.
          const Flexible(
            child: Text(
              'AI แผนทริป',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
