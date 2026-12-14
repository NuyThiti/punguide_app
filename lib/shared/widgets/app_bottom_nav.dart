import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/config/feature_flags.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';

/// Bottom navigation drawn from the `Union` shape in Figma: a rounded bar with
/// a bump in the middle that cradles the create-trip button.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.active,
    required this.onTap,
    required this.onCreate,
  });

  final AppRoute active;
  final ValueChanged<AppRoute> onTap;
  final VoidCallback onCreate;

  static const double bumpHeight = 14;

  /// Eight taller than it was, so the hump can arc *over* the create button
  /// the way the reference draws it instead of the button standing proud of
  /// the bar — the label underneath needs that room back.
  static const double barHeight = 55;
  static const double fabSize = 40;

  /// Height the nav occupies, so scroll views can reserve room for it.
  static double heightOf(BuildContext context) =>
      bumpHeight + barHeight + MediaQuery.of(context).padding.bottom;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: bumpHeight + barHeight + bottomInset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: const _NotchedBarPainter()),
          ),
          Positioned(
            top: bumpHeight,
            left: 0,
            right: 0,
            height: barHeight,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset > 0 ? 0 : 6),
              child: Row(
                children: [
                  _NavItem(
                    asset: active == AppRoute.home
                        ? 'assets/icons/nav_home_filled.svg'
                        : 'assets/icons/nav_home.svg',
                    label: 'Home',
                    selected: active == AppRoute.home,
                    onTap: () => onTap(AppRoute.home),
                  ),
                  _NavItem(
                    asset: 'assets/icons/nav_paigun.svg',
                    label: 'Paigun',
                    // Search is the ไปกัน board's own filter surface, so the tab
                    // stays lit while the traveller is over there.
                    selected:
                        active == AppRoute.paigun || active == AppRoute.search,
                    onTap: () => onTap(AppRoute.paigun),
                  ),
                  // The create button is painted above, in the Stack; this
                  // holds its slot in the row and gives it the label the
                  // other four have, on the same baseline.
                  _CreateLabel(onTap: onCreate),
                  if (kPuntokEnabled)
                    _NavItem(
                      asset: 'assets/icons/nav_puntok.svg',
                      label: 'Puntok',
                      selected: active == AppRoute.puntok ||
                          active == AppRoute.discover,
                      onTap: () => onTap(AppRoute.puntok),
                    ),
                  _NavItem(
                    asset: 'assets/icons/nav_profile.svg',
                    label: 'Profile',
                    // With Puntok hidden, Profile takes both right-hand slots
                    // so the create button stays dead centre.
                    flex: kPuntokEnabled ? 1 : 2,
                    selected: active == AppRoute.profile,
                    onTap: () => onTap(AppRoute.profile),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            // Sits inside the hump rather than on top of it: the white arc
            // passes over the button's crown, and only the glow spills out.
            top: 8,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: onCreate,
                child: Container(
                  width: fabSize,
                  height: fabSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // Radial, not corner-to-corner: the reference lights the
                    // button from its middle — amber at the core going coral
                    // at the rim — which the old diagonal sweep of the two
                    // darker brand oranges never did.
                    gradient: const RadialGradient(
                      colors: [AppColors.createBottom, AppColors.createTop],
                    ),
                    boxShadow: [
                      BoxShadow(
                        // Centred, so the button glows rather than casts.
                        color: AppColors.createTop.withValues(alpha: 0.5),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 20),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The create button's share of the row: the FAB's own width kept clear, and
/// "Create" under it, level with the other four labels.
///
/// Tappable itself, so the word is not a dead caption under a live button.
class _CreateLabel extends StatelessWidget {
  const _CreateLabel({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: AppBottomNav.fabSize + 24,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Stands in for an icon, so this label lands on the same line as
            // the others instead of centring on its own.
            const SizedBox(height: 22),
            const SizedBox(height: 6),
            Text(
              'Create',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.navLabelIdle,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.asset,
    required this.label,
    required this.selected,
    required this.onTap,
    this.flex = 1,
  });

  final String asset;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int flex;

  @override
  Widget build(BuildContext context) {
    // Idle, the glyph is near-black and only the word under it is grey —
    // one flat muted tone for both read as a disabled row.
    final iconColor = selected ? AppColors.navActive : AppColors.navIconIdle;
    final labelColor = selected ? AppColors.navActive : AppColors.navLabelIdle;

    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              asset,
              width: 22,
              height: 22,
              colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: labelColor,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints the bar body plus the outward bump that the FAB sits in.
class _NotchedBarPainter extends CustomPainter {
  const _NotchedBarPainter();

  static const double _cornerRadius = 26;
  static const double _bumpSpan = 70;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.35), 12, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  Path _buildPath(Size size) {
    const bump = AppBottomNav.bumpHeight;
    final width = size.width;
    final centerX = width / 2;
    final left = centerX - _bumpSpan / 2;
    final right = centerX + _bumpSpan / 2;

    return Path()
      ..moveTo(0, size.height)
      ..lineTo(0, bump + _cornerRadius)
      ..quadraticBezierTo(0, bump, _cornerRadius, bump)
      ..lineTo(left, bump)
      // Fillet into the bump, over the crest, and back down the other side.
      ..cubicTo(left + 14, bump, left + 12, 0, centerX, 0)
      ..cubicTo(right - 12, 0, right - 14, bump, right, bump)
      ..lineTo(width - _cornerRadius, bump)
      ..quadraticBezierTo(width, bump, width, bump + _cornerRadius)
      ..lineTo(width, size.height)
      ..close();
  }

  @override
  bool shouldRepaint(_NotchedBarPainter oldDelegate) => false;
}
