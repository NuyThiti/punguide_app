import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// One sideways-scrolling row of title chips under a title field, with no
/// scrollbar and no label of its own. [leading] (the AI pill) goes first
/// when given. A chip that equals [current] is drawn as picked — the same
/// look as a picked Trip Activity — so the row never picks anything itself.
class TitleSuggestionChips extends StatelessWidget {
  const TitleSuggestionChips({
    super.key,
    required this.suggestions,
    required this.current,
    required this.onPick,
    this.leading,
  });

  final List<String> suggestions;
  final String current;
  final ValueChanged<String> onPick;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty && leading == null) return const SizedBox.shrink();
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            for (final title in suggestions) ...[
              TitleSuggestionChip(
                label: title,
                selected: title == current,
                onTap: () => onPick(title),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class TitleSuggestionChip extends StatelessWidget {
  const TitleSuggestionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const _idle = Color(0xFFF1F0EE);
  static const _idleText = Color(0xFF55524E);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.postPurpleWell : _idle,
        shape: StadiumBorder(
          side: BorderSide(
              color: selected ? AppColors.postPurple : Colors.transparent),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.postPurple : _idleText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
