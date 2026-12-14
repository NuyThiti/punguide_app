import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Home's cap (reference shot 2026-12-14): the greeting, the bell, and the
/// glass plate holding where the traveller is standing and the box that takes
/// them to search.
///
/// The backdrop is a bundled dawn-over-the-hills photo, not a fetched one —
/// it is part of the design rather than content, so the header draws the same
/// whether or not the media bucket is reachable, and never flashes empty.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.address,
    required this.onLocation,
    required this.onSearch,
    required this.onNotifications,
  });

  /// Where "near me" is measured from — the same origin the ไปกัน board reads,
  /// so the two screens can never disagree about where the traveller is.
  final String address;

  /// Tapping the address: opens the map picker to move the origin.
  final VoidCallback onLocation;

  /// Tapping the search box or its arrow. The box is a target rather than a
  /// live field: the search page owns the only editable one in the app, and a
  /// second copy here would need its own controller, its own history and its
  /// own idea of what had been submitted.
  final VoidCallback onSearch;

  final VoidCallback onNotifications;

  /// The plate's own inset, which is also the header's bottom padding — the
  /// mock leaves the same margin under the plate as beside it.
  static const double _margin = 14;

  /// Every height below is the mock's own measurement taken down to this.
  ///
  /// Only the header's *own* run shrinks: the status bar's inset is the
  /// system's and cannot be given back, so the bar on screen loses a little
  /// less than three tenths on a tall phone. The type sizes are rounded up a
  /// point or two from the exact multiple — Thai carries marks above and
  /// below the line, and the headline at 16.8 was reading thin.
  static const double _scale = 0.7;

  /// The greeting row, which the bell sits in.
  static const double _titleRow = 27;

  /// Under the greeting, before the plate.
  static const double _titleGap = 11;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
      child: Stack(
        children: [
          const Positioned.fill(child: _Backdrop()),
          Padding(
            padding: EdgeInsets.fromLTRB(
              _margin,
              topInset + 6,
              _margin,
              _margin * _scale,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _titleRow,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Text(
                        'อยากไปไหน บอกเรามาเลย',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: _BellButton(onTap: onNotifications),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: _titleGap),
                _SearchPlate(
                  address: address,
                  onLocation: onLocation,
                  onSearch: onSearch,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The header's colour.
///
/// The artwork is a mesh gradient, which Flutter cannot draw: the corners run
/// deep violet (top left), pink (top right), plum (bottom left) and a warm red
/// (bottom right). Two linear sweeps on opposite diagonals get within a few
/// points of all four — one carrying the violet→red run, the other washing
/// pink back across the top right.
/// Photo, with the sweep kept underneath it and a scrim laid over it.
///
/// The sweep is not dead weight: it is what shows in the frame before the
/// image decodes, so the cap is never a white hole on a cold start. The scrim
/// is what the white greeting needs — the photo's right-hand third is a bright
/// sunrise, and 18pt white type on it alone does not hold.
class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      fit: StackFit.expand,
      children: [
        _Sweep(),
        Image(
          image: AssetImage('assets/images/home_hero.webp'),
          fit: BoxFit.cover,
          // The ridgeline and the glow sit above the photo's middle; the
          // bottom is dark forest the plate would hide anyway.
          alignment: Alignment(0, -0.25),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x59000000), Color(0x1A000000)],
            ),
          ),
        ),
      ],
    );
  }
}

class _Sweep extends StatelessWidget {
  const _Sweep();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.heroSweepStart,
            AppColors.heroSweepMid,
            AppColors.heroSweepEnd,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [
              AppColors.heroSweepStart.withValues(alpha: 0.35),
              Colors.transparent,
              AppColors.heroWash.withValues(alpha: 0.55),
            ],
          ),
        ),
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 27,
        height: 27,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.24),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
        ),
        child: const Icon(
          Icons.notifications_rounded,
          color: Colors.white,
          size: 15,
        ),
      ),
    );
  }
}

/// The frosted plate: the origin on top, the search box under it.
///
/// Translucent white over the sweep rather than a colour of its own, the same
/// way the ไปกัน board's plate sits over its photo.
class _SearchPlate extends StatelessWidget {
  const _SearchPlate({
    required this.address,
    required this.onLocation,
    required this.onSearch,
  });

  final String address;
  final VoidCallback onLocation;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLocation,
              child: Row(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.location_on,
                      size: 10,
                      color: AppColors.brandOrange,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          _SearchBox(onTap: onSearch),
        ],
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.onTap});

  final VoidCallback onTap;

  /// The hint the mock prints, left unfinished on purpose — it reads as the
  /// start of a sentence the traveller finishes.
  static const String hint = 'ฉันอยากไป..';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.fromLTRB(10, 0, 5, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search,
              size: 15,
              color: AppColors.heroSearchIcon,
            ),
            const SizedBox(width: 7),
            const Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.postFieldHint,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: AppColors.searchButton,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
