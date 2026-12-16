import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/models/place.dart';

/// The create wizard's own furniture: the progress bar, the step headings,
/// the picture and option cards, the chips, and the footer that counts what
/// has been picked.
///
/// They live here rather than in the screen because every one of them is
/// drawn to the design's measurements and has no business knowing about the
/// wizard's state.

/// The design's coral, used for every lit edge, label and glyph below.
const wizardCoral = Color(0xFFFF8569);

/// The two ends of the progress bar's gradient, which runs across the whole
/// lit stretch rather than repeating inside each pill.
const _runStart = Color(0xFFF6C46E);
const _runEnd = Color(0xFFEE7B7E);

/// Five pills and an "n/5", as the header's own measure of how far along the
/// traveller is.
class WizardProgress extends StatelessWidget {
  const WizardProgress({super.key, required this.step, required this.total});

  /// 1-based: the step being shown.
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++) ...[
          if (i < step)
            Container(
              width: 28,
              height: 7,
              decoration: BoxDecoration(
                // Each pill carries its own slice of the run, so the lit
                // stretch reads as one gradient with gaps cut out of it.
                gradient: LinearGradient(
                  colors: [
                    Color.lerp(_runStart, _runEnd, i / step)!,
                    Color.lerp(_runStart, _runEnd, (i + 1) / step)!,
                  ],
                ),
                borderRadius: BorderRadius.circular(99),
              ),
            )
          else
            const SizedBox(
              width: 28,
              child: Center(
                child: CircleAvatar(
                  radius: 3.5,
                  backgroundColor: Color(0xFFD6D3DC),
                ),
              ),
            ),
          const SizedBox(width: 7),
        ],
        Text(
          '$step/$total',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: wizardCoral,
          ),
        ),
      ],
    );
  }
}

/// A step's own heading: the big question, and the line under it that says
/// how to answer.
class WizardStepTitle extends StatelessWidget {
  const WizardStepTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleAccent = false,
  });

  final String title;
  final String? subtitle;

  /// A note in the design's coral rather than grey — used where the line is a
  /// caveat about the numbers, not an instruction.
  final bool subtitleAccent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: Color(0xFF1E1E1E),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 14,
              color: subtitleAccent ? wizardCoral : const Color(0xFF6B6862),
            ),
          ),
        ],
      ],
    );
  }
}

/// One สไตล์การเที่ยว: a photo with the style's name on it and a tick in the
/// corner.
class StyleCard extends StatelessWidget {
  const StyleCard({
    super.key,
    required this.label,
    required this.image,
    required this.selected,
    required this.onTap,
  });

  final String label;

  /// An `assets/images/styles` path, or null for a style with no picture yet.
  final String? image;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 1.3,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? wizardCoral : Colors.transparent,
              width: 2,
            ),
          ),
          child: ClipRRect(
            // Inside the border, so the photo never paints over it.
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image != null)
                  Image.asset(image!, fit: BoxFit.cover)
                else
                  const ColoredBox(color: Color(0xFFE8E1D5)),
                // The name sits on the photo, so it needs its own floor to
                // stay legible whatever the picture is doing down there.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x8C000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: _Tick(selected: selected),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The corner mark a picture card carries: an empty glass disc until it is
/// picked, the coral tick after.
class _Tick extends StatelessWidget {
  const _Tick({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: selected ? wizardCoral : Colors.white.withValues(alpha: 0.30),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? wizardCoral : Colors.white.withValues(alpha: 0.85),
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 19, color: Colors.white)
          : null,
    );
  }
}

/// One ความเข้มข้นของทริป: a full-width card that turns peach when chosen.
class PaceOptionCard extends StatelessWidget {
  const PaceOptionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFFEDE4) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            // The chosen card carries its colour instead of an edge; the rest
            // are outlined so the list still reads as a list.
            border: Border.all(
              color: selected ? Colors.transparent : const Color(0xFFEFE8DC),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: selected ? wizardCoral : const Color(0xFF1E1E1E),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 14,
                  color: selected ? wizardCoral : const Color(0xFF85827D),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A choice chip in the redesign's measure: taller, rounder and wordier than
/// the old outline chip, with no icon.
class WizardChip extends StatelessWidget {
  const WizardChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFFEDE4) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? Colors.transparent : const Color(0xFFE8D7B8),
            ),
          ),
          // widthFactor, or the chip takes the whole line it is wrapped on:
          // a bare Center fills whatever width the Wrap allows.
          child: Align(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? wizardCoral : const Color(0xFF3D3A35),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The "+ เพิ่มเติม" chip, and — stretched — the "+ เพิ่มความเข้มข้น" button
/// under the pace list. Coral outline either way.
class WizardAddButton extends StatelessWidget {
  const WizardAddButton({
    super.key,
    required this.label,
    required this.onTap,
    this.stretch = false,
  });

  final String label;
  final VoidCallback onTap;

  /// Full width rather than hugging its label.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: stretch ? 56 : 44,
          width: stretch ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: wizardCoral),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SvgPicture.asset('assets/icons/plus.svg', width: 14, height: 14),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: wizardCoral,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The strip above the action bar on the two steps that pick many things: how
/// many are picked, and the way to drop them all.
class WizardSelectionCount extends StatelessWidget {
  const WizardSelectionCount({
    super.key,
    required this.label,
    required this.onClear,
  });

  /// Already counted and worded, e.g. "3 สไตล์".
  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          GestureDetector(
            onTap: onClear,
            child: const Text(
              'ล้างที่เลือก',
              style: TextStyle(
                fontSize: 14,
                color: wizardCoral,
                decoration: TextDecoration.underline,
                decorationColor: wizardCoral,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One สถานที่แนะนำ: the photo with its badges, then the name and what it is.
class SuggestedPlaceCard extends StatelessWidget {
  const SuggestedPlaceCard({
    super.key,
    required this.place,
    required this.selected,
    required this.onTap,
  });

  final Place place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          // A picked card greys its body as well as taking the coral edge, so
          // the difference survives a glance down a long grid.
          color: selected ? const Color(0xFFE6E4E1) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? wizardCoral : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: AspectRatio(
                aspectRatio: 1.32,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (place.imageUrl != null)
                      Image.network(
                        place.imageUrl!,
                        fit: BoxFit.cover,
                        // Sand while it loads as well as when it fails: on
                        // white the idle tick is invisible, so a card with a
                        // slow photo looked like it could not be picked.
                        loadingBuilder: (_, child, progress) => progress == null
                            ? child
                            : const ColoredBox(color: Color(0xFFE8E1D5)),
                        errorBuilder: (_, __, ___) =>
                            const ColoredBox(color: Color(0xFFE8E1D5)),
                      )
                    else
                      const ColoredBox(color: Color(0xFFE8E1D5)),
                    const Positioned(
                      left: 8,
                      bottom: 8,
                      child: _RecommendedBadge(),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _Tick(selected: selected),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    place.address ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF85827D),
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

class _RecommendedBadge extends StatelessWidget {
  const _RecommendedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(99),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 13, color: Colors.white),
          SizedBox(width: 4),
          Text(
            'แนะนำ',
            style: TextStyle(
              fontSize: 11,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
