import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/config/feature_flags.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';

/// Bottom navigation: a flat-topped white bar with the create button standing
/// proud of it, and five Thai-labelled slots drawn from the brand's own
/// coral-to-violet icon set.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.active,
    required this.onTap,
    required this.onCreate,
    required this.onPunGuide,
  });

  final AppRoute active;
  final ValueChanged<AppRoute> onTap;
  final VoidCallback onCreate;

  /// The ปันไกด์ slot. A callback rather than a route because writing a
  /// ปันไกด์ starts at the photo picker, which needs the caller's `ref`.
  final VoidCallback onPunGuide;

  /// The whole bar, drawn at four fifths of the `background_bottom_bar`
  /// artwork. The shape, the hump and the create button all take this, so the
  /// nav keeps its proportions while giving the feed back a fifth of the room
  /// it used to eat.
  static const double artworkScale = 0.8;

  /// How far the hump rises above the bar's own top edge: the artwork's
  /// 21.906, scaled.
  static const double humpHeight = 21.906 * artworkScale;

  /// Tall enough that the labels clear the create button's lower edge.
  static const double barHeight = 56;
  static const double fabSize = 36;

  /// Lets a test take hold of the create button, which is artwork rather than
  /// an icon the framework knows by name.
  static const createButtonKey = Key('nav-create');

  /// The icon's own box. The arrow glyphs are taller than they are wide, so
  /// the slot is sized and the artwork sits on its floor.
  static const double _iconBox = 23;

  /// Drawn width of a tab glyph; its own aspect sets the height.
  static const double _iconWidth = 19;

  /// Height the nav occupies, so scroll views can reserve room for it.
  static double heightOf(BuildContext context) =>
      humpHeight + barHeight + MediaQuery.of(context).padding.bottom;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: humpHeight + barHeight + bottomInset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: const _HumpedBarPainter()),
          ),
          Positioned(
            top: humpHeight,
            left: 0,
            right: 0,
            height: barHeight,
            child: Row(
              children: [
                _NavItem(
                  asset: 'assets/icons/nav_home.svg',
                  label: 'หน้าหลัก',
                  selected: active == AppRoute.home,
                  onTap: () => onTap(AppRoute.home),
                ),
                _NavItem(
                  asset: 'assets/icons/nav_paigun.svg',
                  label: 'ไปกัน',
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
                    asset: 'assets/icons/nav_punguide.svg',
                    label: 'ปันไกด์',
                    selected: active == AppRoute.puntok ||
                        active == AppRoute.discover,
                    onTap: () => onTap(AppRoute.puntok),
                  )
                else
                  // With Puntok off, the slot is the way in to *writing* a
                  // ปันไกด์ rather than a feed to read one. Nothing lights
                  // it: the composer is a screen the nav does not follow the
                  // traveller into.
                  _NavItem(
                    asset: 'assets/icons/nav_punguide.svg',
                    label: 'ปันไกด์',
                    selected: false,
                    onTap: onPunGuide,
                  ),
                _NavItem(
                  asset: 'assets/icons/nav_profile.svg',
                  label: 'โปรไฟล์',
                  selected: active == AppRoute.profile,
                  onTap: () => onTap(AppRoute.profile),
                ),
              ],
            ),
          ),
          Positioned(
            // Cradled by the hump rather than standing on the bar: the white
            // arc passes over the button's crown, and only its glow spills
            // out past the shape.
            top: 12.8,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: onCreate,
                child: Container(
                  key: createButtonKey,
                  width: fabSize,
                  height: fabSize,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    // The artwork's own two drop shadows, which are a Figma
                    // filter the SVG renderer cannot paint: violet lifted
                    // above the disc, coral pooled under it.
                    boxShadow: [
                      BoxShadow(
                        color: Color(0xBF7035E0),
                        offset: Offset(0, -1.49),
                        blurRadius: 7,
                      ),
                      BoxShadow(
                        color: Color(0x66FF8569),
                        offset: Offset(0, 3.32),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  // Disc and glyph in one: the gradient belongs to the
                  // artwork, so nothing here repaints it.
                  child: SvgPicture.asset(
                    'assets/icons/nav_create.svg',
                    width: fabSize,
                    height: fabSize,
                  ),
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
/// its label under it, level with the other four.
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
        width: AppBottomNav.fabSize + 28,
        child: const _NavColumn(
          icon: SizedBox(height: AppBottomNav._iconBox),
          label: 'สร้างทริป',
          selected: false,
        ),
      ),
    );
  }
}

/// Icon over label, sitting on the bar's floor so every slot shares a
/// baseline whatever the artwork's own height.
class _NavColumn extends StatelessWidget {
  const _NavColumn({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final Widget icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: selected ? AppColors.navActive : AppColors.navLabelIdle,
        fontSize: 11,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        height: 1.45,
      ),
    );

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        icon,
        const SizedBox(height: 3),
        // Lit, the word carries the same sweep as the glyphs — violet at the
        // head of the word running to coral at its tail.
        if (selected)
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [AppColors.brandViolet, AppColors.navActive],
            ).createShader(bounds),
            child: text,
          )
        else
          text,
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.asset,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool selected;

  /// Null for a slot the design shows but nothing yet answers.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The artwork carries the brand gradient itself, so nothing is tinted:
    // an idle tab is the same glyph held back, not a grey one.
    final glyph = Opacity(
      opacity: selected ? 1 : 0.6,
      child: SvgPicture.asset(asset, width: AppBottomNav._iconWidth),
    );

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _NavColumn(
          label: label,
          selected: selected,
          icon: SizedBox(
            height: AppBottomNav._iconBox,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                glyph,
                // The lit tab's own mark, floating clear of the glyph so the
                // row does not shift when it appears.
                if (selected)
                  const Positioned(
                    top: -11,
                    child: _ActiveDot(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveDot extends StatelessWidget {
  const _ActiveDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: const BoxDecoration(
        color: AppColors.navActive,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Paints the bar body: the `background_bottom_bar` shape, point for point —
/// rounded shoulders and a hump in the middle that cradles the create button.
///
/// Only the straight runs stretch with the screen; the hump and the corners
/// keep the sizes the artwork gives them. The foot is left square because the
/// bar is flush with the bottom of the screen, where the artwork's own
/// rounded corners would fall off the edge.
class _HumpedBarPainter extends CustomPainter {
  const _HumpedBarPainter();

  /// Every length below is the artwork's own, taken through [_s].
  static const double _cornerRadius = 30;
  static const double _humpReach = 54.089;
  static const double _shoulderY = 51.906;
  static const double _shoulderPull = 35.338;
  static const double _shoulderReach = 13.432;

  /// The artwork's measurement at the size the nav is drawn.
  static double _s(double artwork) => artwork * AppBottomNav.artworkScale;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath(size);

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.35), 12, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  Path _buildPath(Size size) {
    const top = AppBottomNav.humpHeight;
    final width = size.width;
    final cx = width / 2;
    final reach = _s(_humpReach);
    final corner = _s(_cornerRadius);

    return Path()
      ..moveTo(cx, 0)
      // Off the crest and down the right flank, in the artwork's own two
      // curves: a slow shoulder, then a quick fall to the bar's top edge.
      ..cubicTo(cx + _s(8.974), 0, cx + _s(17.257), _s(2.955), cx + _s(23.931),
          _s(7.946))
      ..cubicTo(
          cx + _s(32.975), _s(14.710), cx + _s(42.796), top, cx + reach, top)
      ..lineTo(width - corner, top)
      ..cubicTo(width - _s(_shoulderReach), top, width, _s(_shoulderPull),
          width, _s(_shoulderY))
      ..lineTo(width, size.height)
      ..lineTo(0, size.height)
      ..lineTo(0, _s(_shoulderY))
      ..cubicTo(0, _s(_shoulderPull), _s(_shoulderReach), top, corner, top)
      ..lineTo(cx - reach, top)
      ..cubicTo(cx - _s(42.796), top, cx - _s(32.975), _s(14.710),
          cx - _s(23.931), _s(7.946))
      ..cubicTo(cx - _s(17.257), _s(2.955), cx - _s(8.974), 0, cx, 0)
      ..close();
  }

  @override
  bool shouldRepaint(_HumpedBarPainter oldDelegate) => false;
}
