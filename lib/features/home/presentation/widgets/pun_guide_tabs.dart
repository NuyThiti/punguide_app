import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/pluno_api.dart';
import '../../../../core/theme/app_colors.dart';

/// Which face of the ปันไกด์ยอดนิยม wall is up.
enum PunGuideTab {
  /// Write-ups — a trip of `type: content`.
  guideBook('ไกด์บุ๊ก', 'assets/icons/trip_guide.svg'),

  /// Itineraries — a trip of `type: plan_trip`.
  planTrip('แผนทริป', 'assets/icons/trip_plan.svg'),

  /// Itineraries the traveller built with the AI wizard — `planMode: "ai"`,
  /// which `GET /trips` has carried on the card since 2026-12-14.
  ///
  /// Not the same thing as an AI influencer's post, which the wire marks with
  /// `isAiGenerated` and the app does not read yet.
  aiPlanTrip('Ai แผนทริป', 'assets/icons/ai_glyph.svg');

  const PunGuideTab(this.label, this.icon);

  final String label;
  final String icon;

  /// Whether this tab shows [trip].
  ///
  /// The three are deliberately exclusive: a plan made by the wizard belongs
  /// under Ai แผนทริป and nowhere else, or the last tab would be a second
  /// copy of the middle one rather than a cut of it.
  ///
  /// A plan stored before the server grew the column has no `planMode` at
  /// all. Unknown is not "by hand" in general — but แผนทริป is the only tab
  /// that can show it, so that is where it goes.
  bool matches(TripListItem trip) => switch (this) {
        PunGuideTab.guideBook => trip.type == TripType.content,
        PunGuideTab.planTrip =>
          trip.type == TripType.planTrip && trip.planMode != PlanMode.ai,
        PunGuideTab.aiPlanTrip =>
          trip.type == TripType.planTrip && trip.planMode == PlanMode.ai,
      };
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
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Container(
        height: 50,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            for (final tab in PunGuideTab.values)
              Expanded(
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

  @override
  Widget build(BuildContext context) {
    final colour = active ? AppColors.foreground : AppColors.muted;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.homeChipFill : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              tab.icon,
              width: 16,
              height: 16,
              colorFilter: ColorFilter.mode(colour, BlendMode.srcIn),
            ),
            const SizedBox(width: 6),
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
