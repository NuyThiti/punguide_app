import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/post_draft.dart';
import '../../domain/services/title_category_resolver.dart';
import '../../domain/services/title_suggestion_engine.dart';
import '../providers/title_suggestion_providers.dart';
import 'composer_sheet.dart';
import 'title_suggestion_chips.dart';

/// Quick picks under "หมวดหมู่ (ไม่บังคับ)". A content section has no
/// category field of its own, so a pick simply becomes the heading's name —
/// still editable before เพิ่ม.
const headingCategories = <String>[
  'ร้านห้ามพลาด',
  'คาเฟ่',
  'อาหาร',
  'ที่พัก',
  'ที่เที่ยว',
  'จุดถ่ายรูป',
  'ของฝาก',
  'ช้อปปิ้ง',
];

/// Which kind of title chips each category pill asks for.
const _pillCategory = <String, TitleSuggestionCategory>{
  'ร้านห้ามพลาด': TitleSuggestionCategory.restaurant,
  'คาเฟ่': TitleSuggestionCategory.cafe,
  'อาหาร': TitleSuggestionCategory.restaurant,
  'ที่พัก': TitleSuggestionCategory.hotel,
  'ที่เที่ยว': TitleSuggestionCategory.attraction,
  'จุดถ่ายรูป': TitleSuggestionCategory.attraction,
  'ของฝาก': TitleSuggestionCategory.shopping,
  'ช้อปปิ้ง': TitleSuggestionCategory.shopping,
};

/// The confirm button, for tests.
const addHeadingConfirmKey = ValueKey('add-heading-confirm');

/// "เพิ่มหัวข้อ": names a spot's heading. Answers the trimmed name, or null
/// when dismissed — and an empty name can't be confirmed, since a heading
/// with nothing in it is the same as no heading.
///
/// [places] are the spot's own places; with no category pill picked they
/// decide which title chips show under the name.
Future<String?> showAddHeadingSheet(BuildContext context,
    {String initial = '', List<PostPlace> places = const []}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (_) => _AddHeadingSheet(initial: initial, places: places),
  );
}

class _AddHeadingSheet extends ConsumerStatefulWidget {
  const _AddHeadingSheet({required this.initial, required this.places});

  final String initial;
  final List<PostPlace> places;

  @override
  ConsumerState<_AddHeadingSheet> createState() => _AddHeadingSheetState();
}

class _AddHeadingSheetState extends ConsumerState<_AddHeadingSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial);

  /// The picked category pill, kept apart from the name so a title chip can
  /// replace the name without unpicking it.
  String? _category;

  List<String> get _titleChips {
    final engine = ref.watch(titleSuggestionEngineProvider).valueOrNull;
    if (engine == null) return const [];
    final kind = _pillCategory[_category] ??
        const TitleCategoryResolver().ofPost(widget.places);
    return engine.suggest(kind,
        context: TitleSuggestionContext.fromPlaces(widget.places));
  }

  void _useTitle(String title) {
    _name.value = TextEditingValue(
      text: title,
      selection: TextSelection.collapsed(offset: title.length),
    );
    setState(() {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _pick(String category) {
    final unpick = _category == category;
    final typed = _name.text.trim();
    // The pill names the heading only while the name is empty or is still
    // just the previous pill — never over something the traveller typed or
    // a title chip they chose.
    final namedByPill = typed.isEmpty || typed == _category;
    setState(() => _category = unpick ? null : category);
    if (namedByPill) _useTitle(unpick ? '' : category);
  }

  void _confirm() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    return ComposerSheet(
      title: 'เพิ่มหัวข้อ',
      onClose: () => Navigator.of(context).pop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 100,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _confirm(),
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'ชื่อหัวข้อ เช่น รวมร้านอาหาร, จุดห้ามพลาด',
              hintStyle: const TextStyle(
                  color: AppColors.postFieldHint,
                  fontSize: 14,
                  fontWeight: FontWeight.w500),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.chipBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:
                    const BorderSide(color: AppColors.postPurple, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TitleSuggestionChips(
            suggestions: _titleChips,
            current: name,
            onPick: _useTitle,
          ),
          const SizedBox(height: 14),
          _CategoryCard(selected: _category ?? '', onPick: _pick),
          const SizedBox(height: 18),
          SizedBox(
            height: 54,
            child: FilledButton(
              key: addHeadingConfirmKey,
              onPressed: name.isEmpty ? null : _confirm,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.postShare,
                disabledBackgroundColor: AppColors.postActionIdle,
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27)),
              ),
              child: const Text(
                'เพิ่ม',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The white card from the design: a muted "หมวดหมู่ (ไม่บังคับ)" label over
/// one sideways-scrolling row of pills.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.selected, required this.onPick});

  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 0, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'หมวดหมู่ (ไม่บังคับ)',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 14),
            child: Row(
              children: [
                for (final category in headingCategories) ...[
                  _CategoryPill(
                    label: category,
                    selected: category == selected,
                    onTap: () => onPick(category),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const _border = Color(0xFFE8D9B8);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.postTagChip : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? AppColors.postTagChip : _border),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.brandOrange : AppColors.foreground,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
