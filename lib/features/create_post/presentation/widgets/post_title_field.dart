import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/api/api_providers.dart';
import '../../../../core/api/pluno_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/cover_image.dart';
import '../../../auth/domain/auth_session.dart';
import '../../../create_trip/domain/plan_labels.dart';
import '../../domain/models/post_draft.dart';
import 'place_pin_picker.dart';
import 'post_about_trip.dart';
import 'post_audience_chip.dart';
import 'title_suggestion_chips.dart';
import '../providers/title_suggestion_providers.dart';
import '../../domain/services/title_category_resolver.dart';
import '../../domain/services/title_suggestion_engine.dart';

/// The card at the top of the page: what the post is called, what kind of
/// trip it was, and — only when [audience] is given — who is posting and
/// who will see it.
///
/// The composer (step 1/2) leaves [audience] null: the author is always the
/// signed-in traveller and that row would say nothing new there, and the
/// audience is this card's second user, `PostShareSettingsScreen` (step
/// 2/2), to set instead. That screen passes [audience] and the rest, so the
/// row still shows exactly where the pick is actually made.
class PostIdentityCard extends StatelessWidget {
  const PostIdentityCard({
    super.key,
    required this.title,
    required this.styles,
    required this.customStyles,
    required this.onEditTitle,
    required this.about,
    required this.onEditAbout,
    this.place,
    this.suggestedPlace,
    this.onConfirmSuggestedPlace,
    this.onDismissSuggestedPlace,
    this.session,
    this.audience,
    this.onChangeAudience,
  });

  final String title;
  final List<TravelStyle> styles;
  final List<String> customStyles;
  final VoidCallback onEditTitle;

  /// About trip is set in the Title sheet now, so the card only reads it back.
  final PostAboutTrip about;
  final VoidCallback onEditAbout;

  /// Where the post is about, when the Title sheet has been given one.
  final PostPlace? place;

  /// A place near the traveller, offered while [place] is still empty — shown
  /// with ยืนยัน, and only ever set by [onConfirmSuggestedPlace].
  final PostPlace? suggestedPlace;
  final VoidCallback? onConfirmSuggestedPlace;
  final VoidCallback? onDismissSuggestedPlace;

  /// Null while signed out, and null on the composer, which does not show
  /// this row at all.
  final AuthSession? session;

  /// Null hides the author/audience row entirely — the composer's own case.
  final PostAudience? audience;
  final VoidCallback? onChangeAudience;

  @override
  Widget build(BuildContext context) {
    final written = title.trim().isNotEmpty;
    final audience = this.audience;
    final avatar = session?.avatarImage;
    final chosen = [
      for (final style in styles)
        (styleLabel(style) ?? style.name, styleIcon(style)),
      for (final label in customStyles) (label, Icons.local_activity_outlined),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.screen,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.chipBorder),
        // The same lift the feed's cards use, so this reads as one object on
        // the page's off-white rather than a box drawn on it.
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (audience != null) ...[
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: AppColors.postField,
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: avatar == null || avatar.isEmpty
                      ? const Icon(Icons.person,
                          size: 18, color: AppColors.muted)
                      : CoverImage(source: avatar),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    session?.displayName ?? 'ผู้ใช้ PunGuide',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PostAudienceChip(audience: audience, onTap: onChangeAudience!),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.chipBorder),
            const SizedBox(height: 12),
          ],
          InkWell(
            onTap: onEditTitle,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    written ? title.trim() : 'Title..',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: written
                          ? AppColors.foreground
                          : AppColors.postFieldHint,
                      fontSize: 16,
                      fontWeight: written ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.edit_outlined,
                    size: 20, color: AppColors.postPurple),
              ],
            ),
          ),
          if (place != null) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: onEditTitle,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  const Icon(Icons.location_on_outlined,
                      size: 15, color: AppColors.postPurple),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      // The locality is what the trip stores; the place's own
                      // name is what the traveller recognises, so both show.
                      place!.area?.trim().isNotEmpty == true &&
                              place!.area!.trim() != place!.name.trim()
                          ? '${place!.name} · ${place!.area!.trim()}'
                          : place!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (place == null && suggestedPlace != null) ...[
            const SizedBox(height: 10),
            _NearMeOffer(
              place: suggestedPlace!,
              onConfirm: onConfirmSuggestedPlace,
              onDismiss: onDismissSuggestedPlace,
            ),
          ],
          if (chosen.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Only the chosen activities: the Title sheet opens from the title
            // row itself, so an add chip would be a second door onto it.
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (label, icon) in chosen)
                  _ChosenActivityChip(label: label, icon: icon),
              ],
            ),
          ],
          if (!about.isEmpty)
            PostAboutTripRow(about: about, onTap: onEditAbout),
        ],
      ),
    );
  }
}

class _ChosenActivityChip extends StatelessWidget {
  const _ChosenActivityChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.postPurpleSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.postPurple),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.postPurple,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// The Title sheet's ตกลง. Named so a test can reach it without depending on
/// where the sheet's footer happens to land.
const postTitleConfirmKey = Key('post-title-confirm');

/// What the Title sheet came back with.
class PostTitleResult {
  const PostTitleResult({
    required this.title,
    required this.styles,
    this.customStyles = const [],
    this.about = const PostAboutTrip(),
    this.place,
    this.clearedPlace = false,
  });

  final String title;

  /// The chosen Trip Activity chips, as the travel styles `POST /trips` and
  /// `PATCH /trips/:id` take.
  final List<TravelStyle> styles;

  /// Anything the traveller typed under "+ เพิ่ม", which goes up as
  /// `customStyles` on the same two calls.
  final List<String> customStyles;

  /// The overview and the budget, set in the same sheet — they describe the
  /// post just as its name and its activities do.
  final PostAboutTrip about;

  /// Where the post is about as a whole. Null when none was set; publishing
  /// then falls back to the linked plan, and then to the first pinned spot.
  final PostPlace? place;

  /// True when the traveller took the place off here, which is a different
  /// answer from never having set one.
  final bool clearedPlace;
}

/// Names the post and says what kind of trip it was.
///
/// The activities are the same ten the plan wizard offers, and go up as
/// `travelStyles`; anything typed under "+ เพิ่ม" goes up as `customStyles`.
Future<PostTitleResult?> showPostTitleSheet(
  BuildContext context, {
  required String title,
  required List<TravelStyle> styles,
  List<String> customStyles = const [],
  PostAboutTrip about = const PostAboutTrip(),
  PostPlace? place,
  UserLocation? accountFix,
  List<PostPlace> spotPlaces = const [],
}) {
  return showModalBottomSheet<PostTitleResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (_) => _PostTitleSheet(
      title: title,
      styles: styles,
      customStyles: customStyles,
      about: about,
      place: place,
      accountFix: accountFix,
      spotPlaces: spotPlaces,
    ),
  );
}

class _PostTitleSheet extends ConsumerStatefulWidget {
  const _PostTitleSheet({
    required this.title,
    required this.styles,
    required this.customStyles,
    required this.about,
    required this.place,
    this.accountFix,
    this.spotPlaces = const [],
  });

  /// The places pinned on the post's spots. With the post's own place they
  /// decide which kind of rule-based title chips to show.
  final List<PostPlace> spotPlaces;

  final String title;
  final List<TravelStyle> styles;
  final List<String> customStyles;
  final PostAboutTrip about;
  final PostPlace? place;

  /// The account's stored place, shown by name only as a hint under the row
  /// while nothing has been picked yet; it is never written into the post
  /// itself, and never overrides `place`.
  final UserLocation? accountFix;

  @override
  ConsumerState<_PostTitleSheet> createState() => _PostTitleSheetState();
}

class _PostTitleSheetState extends ConsumerState<_PostTitleSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.title);
  late final Set<TravelStyle> _picked = {...widget.styles};
  late final List<String> _custom = [...widget.customStyles];

  late final TextEditingController _overview =
      TextEditingController(text: widget.about.overview);
  late final TextEditingController _budget = TextEditingController(
    text: widget.about.budget == null ? '' : _plainAmount(widget.about.budget!),
  );
  late String _currency = widget.about.currency;

  late PostPlace? _place = widget.place;
  bool _clearedPlace = false;

  Future<void> _pickPlace() async {
    final picked = await showPlacePinPicker(context, hasPlace: _place != null);
    if (picked == null || !mounted) return;
    setState(() {
      // The picker answers with a cleared pin rather than null when the
      // traveller took it off, so the two stay apart.
      final removed = picked == clearedPlacePin;
      _place = removed ? null : picked;
      _clearedPlace = removed;
      _suggestError = null;
    });
  }

  static String _plainAmount(double value) =>
      value == value.roundToDouble() ? value.round().toString() : '$value';

  double? get _typedBudget {
    final parsed = double.tryParse(_budget.text.trim().replaceAll(',', ''));
    return parsed != null && parsed > 0 ? parsed : null;
  }

  Future<void> _addCustom() async {
    final added = await showDialog<String>(
      context: context,
      builder: (_) => const _AddActivityDialog(),
    );
    final value = added?.trim() ?? '';
    if (value.isEmpty || _custom.contains(value)) return;
    setState(() => _custom.add(value));
  }

  static const _resolver = TitleCategoryResolver();

  /// Every place the post names, without repeats: the sheet's own place
  /// (which follows the picker live) and then the spots'.
  List<PostPlace> get _postPlaces {
    final seen = <String>{};
    return [
      if (_place != null) _place!,
      ...widget.spotPlaces,
    ].where((p) => p.name.trim().isNotEmpty && seen.add(p.name.trim())).toList();
  }

  /// Rule-based chips, recomputed on every build so they follow the place
  /// picker; the title itself is only ever changed by a tap.
  List<String> get _ruleSuggestions {
    final engine = ref.watch(titleSuggestionEngineProvider).valueOrNull;
    if (engine == null) return const [];
    final places = _postPlaces;
    return engine.suggest(
      _resolver.ofPost(places),
      context: TitleSuggestionContext.fromPlaces(places),
    );
  }

  /// What `POST /ai/title-suggestions` last answered; empty until asked.
  List<String> _suggestions = const [];
  bool _suggesting = false;
  String? _suggestError;

  /// Set by a 429. The limit is per account per hour, so the button stays
  /// off for a while rather than letting every tap fail the same way.
  DateTime? _suggestPausedUntil;
  static const _suggestPause = Duration(minutes: 10);

  bool get _suggestPaused =>
      _suggestPausedUntil != null &&
      DateTime.now().isBefore(_suggestPausedUntil!);

  /// The location the names are about: the post's own place. The account's
  /// fix is only a hint and the post may be about somewhere else entirely.
  String? get _suggestLocation {
    final name = _place?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    final area = _place?.area?.trim() ?? '';
    return area.isEmpty ? null : area;
  }

  /// Asks for names once per tap — never while typing, since every call
  /// counts against the hourly limit (60 per account).
  Future<void> _suggestTitles() async {
    final location = _suggestLocation;
    if (_suggesting || location == null || _suggestPaused) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final category = _picked.isNotEmpty
        ? styleByLabel.entries
            .firstWhere((e) => e.value == _picked.first,
                orElse: () => styleByLabel.entries.first)
            .key
        : (_custom.isNotEmpty ? _custom.first : null);
    setState(() {
      _suggesting = true;
      _suggestError = null;
    });
    try {
      final api = await ref.read(plunoApiProvider.future);
      final result = await api.ai.titleSuggestions(
        location: location,
        category: category,
        description: _overview.text,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = result.suggestions;
        if (result.suggestions.isEmpty) {
          _suggestError = 'ยังคิดชื่อไม่ออก ลองใหม่อีกครั้ง';
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.statusCode == 429) {
          _suggestPausedUntil = DateTime.now().add(_suggestPause);
          _suggestError = 'ขอชื่อบ่อยเกินไป ลองใหม่ภายหลัง';
        } else {
          _suggestError = 'แนะนำชื่อไม่สำเร็จ ลองใหม่อีกครั้ง';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _suggestError = 'แนะนำชื่อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  void _useSuggestion(String title) {
    _controller.value = TextEditingValue(
      text: title,
      selection: TextSelection.collapsed(offset: title.length),
    );
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    _overview.dispose();
    _budget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: AppColors.screen,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            // The fields scroll; ตกลง does not. A primary action that can
            // scroll out of reach is a sheet you cannot finish on a short
            // screen.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD9D6D1),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const SizedBox(width: 34),
                            const Expanded(
                              child: Text(
                                'Title',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.foreground,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Material(
                              color: AppColors.postDraftBg,
                              shape: const CircleBorder(),
                              child: InkWell(
                                onTap: () => Navigator.of(context).pop(),
                                customBorder: const CircleBorder(),
                                child: const SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: Icon(Icons.close,
                                      size: 19, color: AppColors.foreground),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          onChanged: (_) {
                            if (_suggestions.isNotEmpty) setState(() {});
                          },
                          controller: _controller,
                          maxLength: 200,
                          autofocus: widget.title.trim().isEmpty,
                          textInputAction: TextInputAction.done,
                          style: const TextStyle(
                            color: AppColors.foreground,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'Title',
                            hintStyle: const TextStyle(
                              color: AppColors.postFieldHint,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                            suffixIcon: const Icon(Icons.edit_outlined,
                                size: 20, color: AppColors.postPurple),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 15),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide:
                                  const BorderSide(color: AppColors.chipBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide:
                                  const BorderSide(color: AppColors.chipBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: const BorderSide(
                                  color: AppColors.postPurple, width: 1.3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _TitleSuggestions(
                          suggestions: _suggestions,
                          loading: _suggesting,
                          // Off until there is a location to name the post
                          // after, and for a while after a 429.
                          enabled: _suggestLocation != null && !_suggestPaused,
                          ruleSuggestions: _ruleSuggestions,
                          error: _suggestError,
                          current: _controller.text.trim(),
                          onAsk: _suggestTitles,
                          onPick: _useSuggestion,
                        ),
                        const SizedBox(height: 14),
                        InkWell(
                          onTap: _pickPlace,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.chipBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.location_on_outlined,
                                    size: 18, color: AppColors.postPurple),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    _place?.name ?? 'Add Location',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _place == null
                                          ? AppColors.postFieldHint
                                          : AppColors.foreground,
                                      fontSize: 14,
                                      fontWeight: _place == null
                                          ? FontWeight.w500
                                          : FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right,
                                    size: 20, color: AppColors.muted),
                              ],
                            ),
                          ),
                        ),
                        if (_place == null && widget.accountFix != null) ...[
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.my_location,
                                    size: 12, color: AppColors.muted),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'ตำแหน่งของคุณตอนนี้: '
                                    '${widget.accountFix!.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Trip Activity',
                            style: TextStyle(
                              color: AppColors.foreground,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Only the chosen activities: the Title sheet is opened from the
                        // title row itself, so a "+ Trip activity" chip would be a second
                        // door onto the same sheet.
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final entry in styleByLabel.entries)
                              _ActivityChip(
                                label: entry.key,
                                icon: styleIcon(entry.value),
                                selected: _picked.contains(entry.value),
                                onTap: () => setState(() =>
                                    _picked.contains(entry.value)
                                        ? _picked.remove(entry.value)
                                        : _picked.add(entry.value)),
                              ),
                            for (final label in _custom)
                              _ActivityChip(
                                label: label,
                                icon: Icons.close,
                                selected: true,
                                onTap: () =>
                                    setState(() => _custom.remove(label)),
                              ),
                            _ActivityChip(
                              label: 'เพิ่ม',
                              icon: Icons.add,
                              outlined: true,
                              selected: false,
                              onTap: _addCustom,
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const _SheetSection('About trip'),
                        const SizedBox(height: 10),
                        Container(
                          height: 96,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.chipBorder),
                          ),
                          child: TextField(
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            controller: _overview,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: 'ภาพรวมของทริป',
                              hintStyle:
                                  TextStyle(color: AppColors.postFieldHint),
                            ),
                            style: const TextStyle(fontSize: 14, height: 1.45),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.chipBorder),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onTapOutside: (_) => FocusManager
                                      .instance.primaryFocus
                                      ?.unfocus(),
                                  controller: _budget,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                        RegExp(r'[0-9.,]')),
                                  ],
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: InputBorder.none,
                                    hintText: '0.00',
                                    hintStyle: TextStyle(
                                        color: AppColors.postFieldHint),
                                  ),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Text(
                                'ต่อคน',
                                style: TextStyle(
                                    color: AppColors.postFieldHint,
                                    fontSize: 12),
                              ),
                              const SizedBox(width: 10),
                              PopupMenuButton<String>(
                                tooltip: 'สกุลเงิน',
                                initialValue: _currency,
                                position: PopupMenuPosition.under,
                                onSelected: (value) =>
                                    setState(() => _currency = value),
                                itemBuilder: (context) => [
                                  for (final code in aboutTripCurrencies)
                                    PopupMenuItem<String>(
                                        value: code, child: Text(code)),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border:
                                        Border.all(color: AppColors.chipBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _currency,
                                        style: const TextStyle(
                                          color: AppColors.foreground,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const Icon(Icons.keyboard_arrow_down,
                                          size: 16, color: AppColors.muted),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      key: postTitleConfirmKey,
                      onPressed: () =>
                          Navigator.of(context).pop(PostTitleResult(
                        title: _controller.text.trim(),
                        styles: _picked.toList(growable: false),
                        customStyles: List<String>.unmodifiable(_custom),
                        about: PostAboutTrip(
                          overview: _overview.text.trim(),
                          budget: _typedBudget,
                          currency: _currency,
                        ),
                        place: _place,
                        clearedPlace: _clearedPlace,
                      )),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.postShare,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(27)),
                      ),
                      child: const Text(
                        'ตกลง',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The shortcuts under the title: the AI "แนะนำชื่อ" pill leads one
/// sideways row, then whatever it answered, then the rule-based names for
/// this kind of post. Picking one fills the title, which stays editable.
class _TitleSuggestions extends StatelessWidget {
  const _TitleSuggestions({
    required this.suggestions,
    required this.ruleSuggestions,
    required this.loading,
    required this.enabled,
    required this.error,
    required this.current,
    required this.onAsk,
    required this.onPick,
  });

  /// What the AI answered; empty until asked.
  final List<String> suggestions;

  /// From [TitleSuggestionEngine] — always there, even with no title.
  final List<String> ruleSuggestions;
  final bool loading;
  final bool enabled;
  final String? error;
  final String current;
  final VoidCallback onAsk;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final titles = <String>[
      ...suggestions,
      for (final title in ruleSuggestions)
        if (!suggestions.contains(title)) title,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitleSuggestionChips(
          suggestions: titles,
          current: current,
          onPick: onPick,
          leading: _aiPill(),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error!,
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ],
    );
  }

  Widget _aiPill() {
    return Material(
        color: enabled || loading
            ? AppColors.postPurpleSoft
            : AppColors.line,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: loading || !enabled ? null : onAsk,
          borderRadius: BorderRadius.circular(99),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.postPurple),
                  )
                else
                  Opacity(
                    opacity: enabled ? 1 : 0.4,
                    child: SvgPicture.asset('assets/icons/ai_sparkle.svg',
                        width: 16, height: 16),
                  ),
                const SizedBox(width: 6),
                Text(
                  loading
                      ? 'กำลังคิดชื่อ…'
                      : suggestions.isEmpty
                          ? 'แนะนำชื่อ'
                          : 'แนะนำใหม่',
                  style: TextStyle(
                    color: enabled || loading
                        ? AppColors.postPurple
                        : AppColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}

class _ActivityChip extends StatelessWidget {
  const _ActivityChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.outlined = false,
  });

  final String label;
  final IconData icon;
  final bool selected;

  /// The "+ เพิ่ม" chip, which is an action rather than a choice.
  final bool outlined;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = outlined
        ? AppColors.postPurple
        : selected
            ? AppColors.postPurple
            : AppColors.chipBorder;

    return Material(
      color: selected ? AppColors.postPurpleWell : AppColors.screen,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 16,
                  color: selected || outlined
                      ? AppColors.postPurple
                      : AppColors.muted),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: selected || outlined
                      ? AppColors.postPurple
                      : AppColors.foreground,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A heading inside the Title sheet, the same weight as "Trip Activity".
class _SheetSection extends StatelessWidget {
  const _SheetSection(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.foreground,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Owns its controller so the field survives the dialog's exit animation.
class _AddActivityDialog extends StatefulWidget {
  const _AddActivityDialog();

  @override
  State<_AddActivityDialog> createState() => _AddActivityDialogState();
}

class _AddActivityDialogState extends State<_AddActivityDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('เพิ่มกิจกรรม'),
      content: TextField(
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        controller: _controller,
        autofocus: true,
        maxLength: 100,
        decoration: const InputDecoration(hintText: 'เช่น ดำน้ำ'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ยกเลิก'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('เพิ่ม'),
        ),
      ],
    );
  }
}

/// "สถานที่ใกล้คุณ" on the identity card: the place, a ยืนยัน, and an ×.
class _NearMeOffer extends StatelessWidget {
  const _NearMeOffer({
    required this.place,
    required this.onConfirm,
    required this.onDismiss,
  });

  final PostPlace place;
  final VoidCallback? onConfirm;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final area = place.area?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.postDraftBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.near_me_outlined,
              size: 18, color: AppColors.postPurple),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'สถานที่ใกล้คุณ',
                  style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600),
                ),
                Text(
                  area.isNotEmpty && area != place.name.trim()
                      ? '${place.name} · $area'
                      : place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: onConfirm,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.postPurple,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 30),
              visualDensity: VisualDensity.compact,
              textStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            child: const Text('ยืนยัน'),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: 'ไม่ใช่ที่นี่',
            icon: const Icon(Icons.close, size: 16),
            color: AppColors.muted,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
