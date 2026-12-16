import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// The horizontally scrolling category chips under Home's header.
///
/// The round search button that used to lead this row is gone: search moved
/// into the header's own box, and two ways to reach the same page a thumb's
/// width apart was one too many.
class HomeFilterBar extends StatelessWidget {
  const HomeFilterBar({
    super.key,
    required this.categories,
    required this.activeIndex,
    required this.onSelected,
  });

  final List<String> categories;
  final int activeIndex;
  final ValueChanged<int> onSelected;

  /// What every row on Home is set in from the edge of the screen. The mock
  /// runs the content much closer to the edge than the 16 the app used to
  /// use — the cards are the page, and the margin was eating a card.
  static const double margin = 8;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: margin),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final active = index == activeIndex;
          return GestureDetector(
            onTap: () => onSelected(index),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  // The chip in force is filled and loses its outline; the
                  // rest are white with a warm hairline. Weight alone used to
                  // carry it, which read as two shades of the same chip
                  // rather than on and off.
                  color: active ? AppColors.homeChipFill : Colors.white,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: active
                        ? AppColors.homeChipFill
                        : AppColors.homeChipBorder,
                  ),
                ),
                child: Text(
                  categories[index],
                  style: TextStyle(
                    color: active ? AppColors.foreground : AppColors.muted,
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A section heading with the ดูทั้งหมด link.
class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
  });

  final String title;

  /// Null on a section that has nowhere further to go — the heading then
  /// stands on its own rather than offering a link that leads back to a
  /// longer version of what is already on screen.
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: HomeFilterBar.margin),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.foreground,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (onSeeAll case final seeAll?)
            GestureDetector(
              onTap: seeAll,
              behavior: HitTestBehavior.opaque,
              child: const Row(
                children: [
                  Text(
                    'ดูทั้งหมด',
                    style: TextStyle(
                      color: AppColors.seeAll,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right,
                    size: 17,
                    color: AppColors.seeAll,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
