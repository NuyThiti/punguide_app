import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/pluno_api.dart';
import '../../../../core/theme/app_colors.dart';

/// Which face of the ปันไกด์ยอดนิยม wall is up.
enum PunGuideTab {
  /// No filter at all — the wall as the feed hands it over.
  all('ทั้งหมด', null),

  /// Itineraries — a trip of `type: plan_trip`.
  planTrip('ทริป', 'assets/icons/trip_plan.svg'),

  /// Plans an AI had a hand in, either way round: the traveller built it
  /// with the wizard (`planMode: "ai"`) **or** an AI Influencer wrote it
  /// (`isAiGenerated`).
  ///
  /// Both, rather than only the wizard, because to a reader the two are the
  /// same question — was a person doing the planning? Keyed on the wizard
  /// alone the split did not land: nearly every plan on the live wall is an
  /// Influencer's, so they all sat under แผนทริป wearing an "Ai" disc and
  /// this tab held one card.
  ///
  /// No glyph: the design writes the "Ai" into the label itself rather than
  /// standing a sparkle in front of it, and the full row has no room for
  /// both on a narrow phone.
  aiPlanTrip('Ai ทริป', null),

  /// Write-ups — a trip of `type: content`. Last in the row.
  guideBook('ไกด์บุ๊ก', 'assets/icons/trip_guide.svg');

  const PunGuideTab(this.label, this.icon);

  final String label;

  /// Null on the tabs the design leaves as words alone.
  final String? icon;

  /// How the API spells this tab: the `category` all three of Home's
  /// requests carry.
  ///
  /// **The server's Ai ทริป is narrower than [matches] was.** `ai_trip` is
  /// `planMode: ai` and nothing else — a person who used the wizard. A plan
  /// an AI Influencer wrote is `isAiGenerated`, a different question, and it
  /// sits under [planTrip] with every other plan. [matches] counted both,
  /// which is why the two now disagree; the server's reading is the one on
  /// screen, because the server is what builds all three sections.
  TripCategory get category => switch (this) {
        PunGuideTab.all => TripCategory.all,
        PunGuideTab.planTrip => TripCategory.trip,
        PunGuideTab.aiPlanTrip => TripCategory.aiTrip,
        PunGuideTab.guideBook => TripCategory.guidebook,
      };

  /// Whether this tab shows [trip].
  ///
  /// The two plan tabs are deliberately exclusive and together cover every
  /// plan: a plan with any AI in it belongs under Ai แผนทริป and nowhere
  /// else, or แผนทริป would be the whole wall again rather than a cut of it.
  ///
  /// A plan stored before the server grew `planMode` has none at all.
  /// Unknown is not "by hand" in general — but แผนทริป is the only tab that
  /// can show it, so that is where it goes.
  bool matches(TripListItem trip) => switch (this) {
        PunGuideTab.all => true,
        PunGuideTab.guideBook => trip.type == TripType.content,
        PunGuideTab.planTrip =>
          trip.type == TripType.planTrip && !_touchedByAi(trip),
        PunGuideTab.aiPlanTrip =>
          trip.type == TripType.planTrip && _touchedByAi(trip),
      };

  /// Whether an AI had a hand in this plan, either as the planner or as the
  /// author. The one question the two plan tabs are split on.
  static bool _touchedByAi(TripListItem trip) =>
      trip.planMode == PlanMode.ai || trip.isAiGenerated;
}

/// The segmented control over the ปันไกด์ยอดนิยม wall: a white track on the
/// section's band, with the tab in force wearing the same cream the category
/// chips use.
class PunGuideTabs extends StatelessWidget {
  const PunGuideTabs({
    super.key,
    required this.active,
    required this.onSelected,
  });

  final PunGuideTab active;
  final ValueChanged<PunGuideTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        height: 50,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
        ),
        // Each tab takes the width its own label needs and the slack is
        // shared out between them, rather than every tab taking a rigid
        // quarter: "แผนทริป" with its glyph does not fit a quarter of a
        // 393pt phone, and a quarter would make it ellipsise.
        // Loose rather than free-standing: a tab is capped at a quarter of
        // the track, so a font or a text scale wider than the one this was
        // drawn for makes a label ellipsise instead of overflowing the row.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final tab in PunGuideTab.values)
              Flexible(
                child: _Tab(
                  tab: tab,
                  active: tab == active,
                  onTap: () => onSelected(tab),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.active, required this.onTap});

  final PunGuideTab tab;
  final bool active;
  final VoidCallback onTap;

  /// Breathing room either side of the label inside the lit pill. Ten, not
  /// the reference's fifteen: at fifteen the widest tab wants more than a
  /// quarter of the track on a 393pt phone and has to give up a character.
  static const double _pillPadding = 10;

  @override
  Widget build(BuildContext context) {
    final colour = active ? AppColors.foreground : AppColors.muted;
    final icon = tab.icon;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      // The pill wraps its own label, so the lit one sits as an island the
      // way the design draws it.
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        // The track's own inner height: centring alone would let the pill
        // shrink-wrap the text and sit as a thin bar in a 50pt track.
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: _pillPadding),
        decoration: BoxDecoration(
          color: active ? AppColors.homeChipFill : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              // Height alone, so each glyph keeps its own proportions (the
              // book is taller than it is wide) at the size of the text's
              // x-height rather than towering over the label.
              SvgPicture.asset(
                icon,
                height: 9,
                colorFilter: ColorFilter.mode(colour, BlendMode.srcIn),
              ),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colour,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
