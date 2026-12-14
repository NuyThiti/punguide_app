import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/api/pluno_api.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/presentation/providers/home_feed_providers.dart';
import '../domain/plan_labels.dart';
import '../../trips/domain/models/trip.dart';
import '../domain/plan_request.dart';
import 'providers/destination_search_providers.dart';
import 'widgets/plan_review_sheet.dart';
import 'widgets/suggest_places_sheet.dart';
import '../../trips/presentation/providers/trip_providers.dart';

class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({super.key, this.trip});

  final Trip? trip;

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _destinationController;
  late final TextEditingController _budgetController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _coverImageController;

  DateTime? _startDate;
  DateTime? _endDate;
  String _transport = '';

  /// Step one: how many stops a day the traveller wants.
  String _paceTier = '';

  /// Step two.
  String _budgetTier = '';
  String _lodging = '';
  final List<String> _constraints = <String>[];

  /// The resolved place behind the destination text, when the type-ahead
  /// found one. `POST /trips` takes it under `destinationPlace`.
  DestinationPlace? _destinationPlace;

  /// Places picked out of แนะนำสถานที่, in the order they were tapped. They
  /// go up as `selectedPlaceIds`, which the planner must fit into the days;
  /// anything it cannot fit comes back as a warning on the draft.
  final List<Place> _picks = <Place>[];

  /// True while the destination's coordinates are being looked up for the
  /// sheet, so the banner cannot be tapped twice into two sheets.
  bool _exploring = false;

  /// 0 until the traveller picks something. Kept beside the dates because
  /// "จำนวนคืน" sets a length with no dates attached.
  int _nights = 0;

  int _travelers = 1;

  /// The guest row starts on the default party, so it reads as a suggestion
  /// until the sheet comes back with an answer.
  bool _guestsChosen = false;
  int _children = 0;
  bool _aiShown = false;
  final String _draftCreationKey = uuidV4();

  /// One key per attempt at a plan. Held so a retry after a timeout returns
  /// the plan already made instead of paying the model twice; a fresh ask
  /// mints a new one.
  String? _generateKey;

  /// The body [_generateKey] was minted for. A different ask is a different
  /// plan, so it must not replay the old key and get the old plan back.
  String? _generateAsk;

  /// Drives the full-screen wait: the planner takes 10–30 seconds.
  bool _generating = false;
  bool _isSaving = false;

  /// 0 = preferences, 1 = budget and constraints. The header and the mode
  /// switch stay put; only the body and the action bar change.
  int _step = 0;

  final List<String> _selectedVibes = <String>[];
  final _scrollController = ScrollController();
  final _headerKey = GlobalKey();

  /// 0 while the top bar still sits over the hero, 1 once the hero has gone
  /// by and the bar stands on the page's own background.
  final _topBarT = ValueNotifier<double>(0);

  bool get _isEditing => widget.trip != null;
  bool get _canCreate => _destinationController.text.trim().isNotEmpty;

  BudgetTier? get _tier => BudgetTier.from(_budgetTier);

  /// What "ระบุเอง" holds wins over the bracket, so a traveller can pick a
  /// tier for the feel of it and then be exact.
  double get _perPersonPerDay {
    final typed =
        double.tryParse(_budgetController.text.trim().replaceAll(',', ''));
    if (typed != null && typed > 0) return typed;

    // The middle of the chosen bracket, straight off the enum so the figures
    // on screen and the ones sent up cannot drift apart. Luxury has no
    // ceiling, so its floor is the estimate.
    final tier = _tier;
    if (tier == null) return 0;
    final min = tier.minPerPersonPerDay ?? 0;
    final max = tier.maxPerPersonPerDay;
    return max == null ? min : (min + max) / 2;
  }

  /// The bracket to send. An amount typed with no bracket tapped still lands
  /// in one, rather than going up unlabelled.
  BudgetTier? get _tierToSave {
    final chosen = _tier;
    if (chosen != null) return chosen;

    final amount = _perPersonPerDay;
    if (amount <= 0) return null;
    return BudgetTier.values.firstWhere(
      (tier) =>
          tier != BudgetTier.custom &&
          amount >= (tier.minPerPersonPerDay ?? 0) &&
          (tier.maxPerPersonPerDay == null ||
              amount < tier.maxPerPersonPerDay!),
      orElse: () => BudgetTier.luxury,
    );
  }

  List<TravelStyle> get _wireStyles => _selectedVibes
      .map((label) => styleByLabel[label])
      .whereType<TravelStyle>()
      .toList(growable: false);

  List<TripConstraint> get _wireConstraints => _constraints
      .map((label) => constraintByLabel[label])
      .whereType<TripConstraint>()
      .toList(growable: false);

  /// The constraint chips with no enum behind them — dietary rather than
  /// accessibility. They go up as `customConstraints`, which the brief keeps
  /// and echoes back, so the plan editor can show and edit them; sent as
  /// `constraints` they would 400.
  List<String> get _customConstraints => _constraints
      .where((label) => !constraintByLabel.containsKey(label))
      .toList(growable: false);

  /// Days the trip runs, counted inclusively: three nights is four days, and
  /// a single date is one. Null while no length has been chosen — a new trip
  /// has none until the dates sheet answers, and guessing one would inflate
  /// or shrink the total below.
  int? get _days {
    if (_startDate != null || _nights > 0) return _nights + 1;
    final stored = widget.trip?.duration ?? 0;
    return stored > 0 ? stored : null;
  }

  /// The trip total the API stores. The section is headed "งบต่อคน / วัน", so
  /// the figure on screen has to be multiplied back up by heads and days.
  /// With no length there is no total to give, and the tier goes up alone.
  double get _displayBudget =>
      _perPersonPerDay * (_travelers + _children) * (_days ?? 0);

  /// Leaving step two untouched must not wipe the budget off a trip being
  /// edited, so the stored total stands until something is actually chosen.
  double get _budgetToSave {
    final computed = _displayBudget;
    return computed > 0 ? computed : (widget.trip?.budget ?? 0);
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    final trip = widget.trip;
    _titleController = TextEditingController(text: trip?.title ?? '');
    _destinationController =
        TextEditingController(text: trip?.destination ?? '');
    // Empty, not '0': this is the "ระบุเอง" box, and a seeded zero hid its ฿
    // hint. An existing trip's stored total is a whole-trip figure, which does
    // not belong in a per-person-per-day field either.
    _budgetController = TextEditingController();
    _descriptionController =
        TextEditingController(text: trip?.description ?? '');
    _coverImageController = TextEditingController(
      text: trip?.coverImage ?? AppConstants.defaultCoverImage,
    );
    _destinationController.addListener(_syncGeneratedFields);
    _budgetController.addListener(_refresh);
  }

  @override
  void dispose() {
    _destinationController.removeListener(_syncGeneratedFields);
    _budgetController.removeListener(_refresh);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _topBarT.dispose();
    _titleController.dispose();
    _destinationController.dispose();
    _budgetController.dispose();
    _descriptionController.dispose();
    _coverImageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF9),
      body: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final framed = constraints.maxWidth > 430;
            return Container(
              width: constraints.maxWidth < 430 ? constraints.maxWidth : 430,
              height: framed && constraints.maxHeight > 900
                  ? 900
                  : constraints.maxHeight,
              color: const Color(0xFFFDFCF9),
              child: Form(
                key: _formKey,
                child: Stack(
                  children: [
                    ListView(
                      controller: _scrollController,
                      physics: const BouncingScrollPhysics(),
                      // Clears the pinned action bar, which is now taller by
                      // the home-indicator inset it absorbs.
                      padding: EdgeInsets.only(
                        bottom: 92 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        _CreateTripHeader(
                          key: _headerKey,
                          destinationController: _destinationController,
                          startDate: _startDate,
                          endDate: _endDate,
                          nights: _nights,
                          travelers: _travelers,
                          guestsChosen: _guestsChosen,
                          children: _children,
                          onDestinationTap: _showDestinationSearch,
                          onPickDate: _showDatesDialog,
                          onGuestTap: _showGuestSheet,
                        ),
                        _CreateModeSwitch(
                          aiSelected: _aiShown,
                          onChanged: (value) =>
                              setState(() => _aiShown = value),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...(_step == 0
                                  ? _preferenceStep()
                                  : _budgetStep()),
                              const SizedBox(height: 24),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _PageIndicator(step: _step),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _topBarT,
                        builder: (context, t, _) => _StickyTopBar(
                          t: t,
                          onBack: _close,
                        ),
                      ),
                    ),
                    if (_generating) const Positioned.fill(child: _Thinking()),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      // No SafeArea here — the bar takes the inset into its own
                      // padding, so its background reaches the screen edge
                      // instead of floating above a strip of scrolled content.
                      child: Builder(
                        builder: (context) => _step == 0
                            ? _BottomActionBar(
                                enabled: _canCreate && !_isSaving,
                                saving: false,
                                secondaryLabel: 'ข้ามไปก่อน',
                                primaryLabel: 'ถัดไป',
                                onSecondary: _skipPreferences,
                                onTap: () => _goToStep(1),
                              )
                            : _BottomActionBar(
                                enabled: _canCreate && !_isSaving,
                                saving: _isSaving,
                                secondaryLabel: 'ย้อนกลับ',
                                primaryLabel:
                                    _isEditing ? 'บันทึก' : 'สร้างแผน',
                                showArrow: true,
                                onSecondary: () => _goToStep(0),
                                onTap: _submit,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Step one: how the traveller likes to travel.
  List<Widget> _preferenceStep() {
    return [
      const TripSectionTitle(title: 'สไตล์การเที่ยว'),
      TripChoiceWrap(
        // One list, shared with the composer's Trip Activity sheet.
        items: [
          for (final entry in styleByLabel.entries)
            [entry.key, styleIcon(entry.value)],
        ],
        selected: _selectedVibes,
        onTap: _toggleVibe,
        showMore: true,
      ),
      const SizedBox(height: 22),
      const TripSectionTitle(
        title: 'ความเข้มข้นของทริป',
        subtitle: '*จำนวนจุดท่องเที่ยว / วัน',
      ),
      TripTierGrid(
        // Keyed by the wire value of TripIntensity, so the selection goes
        // straight up as `pace` with nothing to translate.
        items: tripPaceTiers,
        selected: _paceTier,
        onTap: _setPace,
      ),
      const SizedBox(height: 22),
      const TripSectionTitle(title: 'การเดินทาง'),
      TripChoiceWrap(
        items: const [
          ['เครื่องบิน', Icons.flight_outlined],
          ['รถส่วนตัว', Icons.directions_car_outlined],
          ['เช่ารถขับ', Icons.car_rental_outlined],
          ['มอเตอร์ไซค์', Icons.two_wheeler_outlined],
          ['รถสาธารณะท้องถิ่น', Icons.directions_bus_outlined],
          ['แบบประหยัด', Icons.directions_walk_outlined],
        ],
        selected: [_transport],
        onTap: (value) => setState(() => _transport = value),
        showMore: true,
      ),
    ];
  }

  /// Step two: what it may cost, where they are sleeping, and what the plan
  /// has to work around.
  List<Widget> _budgetStep() {
    return [
      _ExploreBanner(busy: _exploring, onTap: _explorePlaces),
      if (_picks.isNotEmpty) ...[
        const SizedBox(height: 12),
        _PickedPlaces(
          places: _picks,
          onRemove: (place) => setState(
            () => _picks.removeWhere((p) => p.id == place.id),
          ),
        ),
      ],
      const SizedBox(height: 20),
      const TripSectionTitle(
        title: 'งบต่อคน / วัน',
        subtitle: '* ยังไม่รวมค่าที่พัก',
      ),
      TripTierGrid(
        items: const [
          ['economy', 'Economy', '<1,000฿'],
          ['comfort', 'Comfort', '฿1,000 - ฿5,000'],
          ['premium', 'Premium', '฿5,000 - ฿10,000'],
          ['luxury', 'Luxury', '฿10,000+'],
        ],
        selected: _budgetTier,
        onTap: _setBudgetTier,
      ),
      const SizedBox(height: 10),
      _CustomBudgetCard(controller: _budgetController),
      const SizedBox(height: 22),
      const TripSectionTitle(title: 'ที่พัก / โรงแรม'),
      _LodgingChoice(selected: _lodging, onTap: _setLodging),
      const SizedBox(height: 22),
      const TripSectionTitle(title: 'เงื่อนไข / ข้อจำกัด'),
      TripChoiceWrap(
        items: [
          for (final label in tripConstraintChips) [label]
        ],
        selected: _constraints,
        onTap: _toggleConstraint,
        showMore: true,
        moreLabel: '+ เพิ่มเติม',
      ),
    ];
  }

  void _onScroll() {
    final box = _headerKey.currentContext?.findRenderObject() as RenderBox?;
    final headerHeight = box?.size.height ?? 300;
    final barHeight = MediaQuery.paddingOf(context).top + 54;
    // Turn solid as the hero's last stretch passes under the bar.
    final start = (headerHeight - barHeight - 40).clamp(0.0, double.infinity);
    final t = ((_scrollController.offset - start) / 60).clamp(0.0, 1.0);
    if ((_topBarT.value - t).abs() > 0.01) _topBarT.value = t;
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _syncGeneratedFields() {
    final destination = _destinationController.text.trim();
    if (!_isEditing) {
      _titleController.text = destination.isEmpty ? '' : '$destination Trip';
      _descriptionController.text = destination.isEmpty
          ? ''
          : 'A personalized Pluno plan for $destination with saved places, budget notes, and flexible daily ideas.';
    }
    setState(() {});
  }

  void _toggleVibe(String vibe) {
    setState(() {
      if (_selectedVibes.contains(vibe)) {
        _selectedVibes.remove(vibe);
      } else {
        _selectedVibes.add(vibe);
      }
    });
  }

  void _setPace(String tier) => setState(() => _paceTier = tier);

  /// Picking a bracket clears anything typed under "ระบุเอง", otherwise the
  /// old figure would silently keep overriding the tier just chosen.
  void _setBudgetTier(String tier) {
    setState(() {
      _budgetTier = tier;
      _budgetController.clear();
    });
  }

  void _setLodging(String value) => setState(() => _lodging = value);

  void _toggleConstraint(String label) {
    setState(() {
      if (!_constraints.remove(label)) _constraints.add(label);
    });
  }

  /// No destination guard here: `_canCreate` already disables the button that
  /// calls this, the same way it gates submitting.
  void _goToStep(int step) {
    setState(() => _step = step);
    // The two steps are one scroll view, so without this the traveller lands
    // partway down the next step.
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  /// ข้ามไปก่อน skips step one, not the wizard: whatever was tapped there is
  /// cleared so it goes up absent, which the planner reads as "choose for me".
  void _skipPreferences() {
    setState(() {
      _selectedVibes.clear();
      _paceTier = '';
      _transport = '';
    });
    _goToStep(1);
  }

  Future<void> _showDatesDialog() async {
    final picked = await pickTripDates(
      context,
      start: _startDate,
      end: _endDate,
      nights: _nights,
    );
    if (picked == null || !mounted) return;

    setState(() {
      _startDate = picked.start;
      _endDate = picked.end;
      _nights = picked.nights;
    });
  }

  Future<void> _showDestinationSearch() async {
    final selected = await pickTripDestination(context);
    if (selected == null || !mounted) return;

    setState(() {
      final changed = selected.place?.placeId != _destinationPlace?.placeId ||
          selected.value != _destinationController.text;
      _destinationController.text = selected.value;
      _destinationPlace = selected.place;
      // The picks were suggested around the old destination; keeping them
      // would send the planner places nowhere near the new one.
      if (changed) _picks.clear();
    });
  }

  /// Opens แนะนำสถานที่ around the chosen destination and keeps what comes
  /// back. Nothing is written: the ids ride along with the next ask.
  Future<void> _explorePlaces() async {
    if (_exploring) return;
    if (!_canCreate) {
      _showError('เลือกจุดหมายก่อนสำรวจสถานที่');
      _formKey.currentState?.validate();
      return;
    }

    setState(() => _exploring = true);
    DestinationPlace? place;
    try {
      final api = await ref.read(plunoApiProvider.future);
      place = await _plannerDestinationPlace(api);
      // A destination typed by hand carries no place id, so the lookup above
      // has nothing to resolve. The suggestions still need a point: find one
      // by name, the same way the type-ahead would have.
      place ??= await _destinationByName(api);
    } catch (error) {
      debugPrint('Explore lookup failed: $error');
    }
    if (!mounted) return;
    setState(() => _exploring = false);

    if (place == null || !place.hasCoordinates) {
      _showError('ยังหาพิกัดของจุดหมายนี้ไม่ได้ ลองเลือกจุดหมายอีกครั้ง');
      return;
    }

    final picked = await pickSuggestedPlaces(
      context,
      latitude: place.latitude!,
      longitude: place.longitude!,
      initial: _picks,
    );
    // Null is a dismissed sheet, which leaves the earlier picks alone.
    if (picked == null || !mounted) return;
    setState(() {
      _picks
        ..clear()
        ..addAll(picked);
    });
  }

  Future<void> _showGuestSheet() async {
    final result = await pickTripGuests(
      context,
      adults: _travelers,
      children: _children,
    );

    if (result != null && mounted) {
      setState(() {
        _travelers = result.$1;
        _children = result.$2;
        _guestsChosen = true;
      });
    }
  }

  void _close() {
    if (Navigator.of(context).canPop()) {
      context.pop();
      return;
    }

    context.goNamed(AppRoute.home.name);
  }

  Future<void> _submit() async {
    if (_isSaving || _generating) return;
    if (_aiShown && widget.trip == null) {
      await _generatePlan();
      return;
    }
    if (!_canCreate) {
      _showError('เลือกจุดหมายก่อนสร้างแผน');
      _formKey.currentState?.validate();
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    // The id the server gives the new draft, so the editor can be opened on it.
    String? createdTripId;
    final destination = _destinationController.text.trim();
    final title = _titleController.text.trim().isEmpty
        ? destination
        : _titleController.text.trim();

    try {
      final existing = widget.trip;
      if (existing != null) {
        // Editing still goes through the local store; PATCH /trips/:id is a
        // separate job from this wizard.
        await ref.read(tripActionsProvider).saveTrip(
              existing.copyWith(
                title: title,
                destination: destination,
                coverImage: _coverImageController.text.trim(),
                budget: _budgetToSave,
                duration: _days ?? existing.duration,
                updatedAt: DateTime.now(),
                isSaved: true,
              ),
            );
      } else {
        final api = await ref.read(plunoApiProvider.future);
        // POST /trips — the manual-mode draft. `status` is never sent: the
        // backend always creates a draft and rejects the field outright.
        final created = await api.trips.createDraft(
          type: TripType.planTrip,
          idempotencyKey: _draftCreationKey, title: title,
          destination: destination,
          destinationPlace: _destinationPlace,
          startDate: _startDate,
          endDate: _endDate,
          guestCount: (_travelers + _children).clamp(1, 50),
          // Only read while the trip has no real dates; with dates the server
          // derives them and ignores these, so they can always be sent.
          durationDays: _nights > 0 ? _nights + 1 : null,
          durationNights: _nights > 0 ? _nights : null,
          planMode: PlanMode.manual,
          travelStyles: _wireStyles,
          pace: TripIntensity.from(_paceTier),
          constraints: _wireConstraints,
          budgetLimit: _budgetToSave > 0 ? _budgetToSave : null,
          budgetTier: _tierToSave,
          customConstraints:
              _customConstraints.isEmpty ? null : _customConstraints,
        );
        createdTripId = created.id;
        // The new draft belongs in the feed the rest of the app reads.
        ref.invalidate(homeFeedProvider);
      }
    } on ApiException catch (failure) {
      _showError(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนสร้างแผน'
          : 'สร้างแผนไม่สำเร็จ: ${failure.message}');
      return;
    } catch (error, stackTrace) {
      debugPrint('Trip submit failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showError('สร้างแผนไม่สำเร็จ: $error');
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }

    if (!mounted) return;
    // A brand-new plan is empty, so the traveller lands in the editor to fill
    // it in. Editing an existing trip has nowhere new to go.
    if (createdTripId == null) {
      context.goNamed(AppRoute.home.name);
      return;
    }
    context.goNamed(
      AppRoute.editTrip.name,
      params: {'tripId': createdTripId},
    );
  }

  /// "AI จัดแผนให้": ask the planner, show what came back, and only write it
  /// down if the traveller keeps it.
  Future<void> _generatePlan() async {
    if (!_canCreate) {
      _showError('เลือกจุดหมายก่อนสร้างแผน');
      _formKey.currentState?.validate();
      return;
    }

    setState(() => _generating = true);
    final PlanGenerationResult result;
    try {
      final api = await ref.read(plunoApiProvider.future);
      final request = buildPlanRequest(
        destination: _destinationController.text.trim(),
        destinationPlace: await _plannerDestinationPlace(api),
        startDate: _startDate,
        endDate: _endDate,
        nights: _nights,
        adults: _travelers,
        children: _children,
        styleLabels: _selectedVibes,
        paceTier: _paceTier,
        transportLabel: _transport,
        budgetTier: _tierToSave,
        perPersonPerDay: _perPersonPerDay,
        lodging: _lodging,
        constraintLabels: _constraints,
        selectedPlaceIds: [for (final place in _picks) place.id],
      );
      // The same ask retried keeps its key; anything changed mints a new one.
      final ask = jsonEncode(request.toJson());
      if (ask != _generateAsk) {
        _generateAsk = ask;
        _generateKey = uuidV4();
      }
      result = await api.trips.generatePlan(
        request,
        idempotencyKey: _generateKey,
      );
    } on ApiException catch (failure) {
      _showError(_planError(failure));
      if (mounted) setState(() => _generating = false);
      return;
    } catch (error, stackTrace) {
      debugPrint('Plan generation failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showError('สร้างแผนไม่สำเร็จ: $error');
      if (mounted) setState(() => _generating = false);
      return;
    }

    if (!mounted) return;
    setState(() => _generating = false);

    final keep = await showPlanReviewSheet(context, result);
    if (!keep) {
      // Thrown away: asking again, even unchanged, wants a new plan rather
      // than this one replayed.
      _generateAsk = null;
      _generateKey = null;
      return;
    }
    if (!mounted) return;
    await _savePlan(result.draft);
  }

  /// The destination as `POST /trips/plan/generate` will take it.
  ///
  /// Unlike `POST /trips`, the planner rejects a `destinationPlace` without
  /// coordinates, and an autocomplete pick carries only its place id — so the
  /// coordinates are looked up once and kept on [_destinationPlace]. When the
  /// lookup fails or finds none, the place is left out: the free-text
  /// `destination` alone is a valid ask, a half-filled place is a 400.
  Future<DestinationPlace?> _plannerDestinationPlace(PlunoApi api) async {
    final place = _destinationPlace;
    if (place == null || place.hasCoordinates) return place;
    final placeId = place.placeId;
    if (placeId == null) return null;
    try {
      final lookup = await api.places.details(placeId);
      if (!lookup.hasCoordinates) return null;
      final resolved = DestinationPlace(
        name: place.name,
        placeId: placeId,
        country: place.country,
        countryCode: place.countryCode,
        latitude: lookup.latitude,
        longitude: lookup.longitude,
      );
      // Only if the traveller has not picked somewhere else meanwhile.
      if (identical(_destinationPlace, place)) _destinationPlace = resolved;
      return resolved;
    } catch (error) {
      debugPrint('Destination lookup failed: $error');
      return null;
    }
  }

  /// Coordinates for a destination that was typed rather than picked.
  ///
  /// `/places/autocomplete` answers with cities and regions only, so its top
  /// hit for what is in the field is the same place the traveller would have
  /// tapped. The result is kept on [_destinationPlace], so the planner gets
  /// it too and a second tap on สำรวจ costs nothing.
  Future<DestinationPlace?> _destinationByName(PlunoApi api) async {
    final typed = _destinationController.text.trim();
    if (typed.isEmpty) return null;
    try {
      final session = ref.read(placesSessionProvider).token;
      final hits = await api.places.autocomplete(typed, sessionToken: session);
      if (hits.isEmpty) return null;
      final lookup = await api.places.details(
        hits.first.externalRef,
        sessionToken: session,
      );
      if (!lookup.hasCoordinates) return null;
      final resolved = DestinationPlace(
        name: hits.first.mainText,
        placeId: hits.first.externalRef,
        country:
            hits.first.secondaryText.isEmpty ? null : hits.first.secondaryText,
        latitude: lookup.latitude,
        longitude: lookup.longitude,
      );
      // Only while the field still reads what was looked up.
      if (_destinationController.text.trim() == typed) {
        _destinationPlace = resolved;
      }
      return resolved;
    } catch (error) {
      debugPrint('Destination name lookup failed: $error');
      return null;
    }
  }

  /// `POST /trips/create` — the only call in this flow that writes anything.
  Future<void> _savePlan(TripDraft draft) async {
    setState(() => _isSaving = true);
    try {
      final api = await ref.read(plunoApiProvider.future);
      final trip = await api.trips.createFromDraft(
        draft,
        // A fresh key per save, so a double tap or a retry lands one trip.
        idempotencyKey: uuidV4(),
      );
      ref.invalidate(homeFeedProvider);
      if (!mounted) return;
      context.goNamed(
        AppRoute.editTrip.name,
        params: {'tripId': trip.id},
      );
    } on ApiException catch (failure) {
      _showError(_planError(failure));
    } catch (error) {
      _showError('บันทึกแผนไม่สำเร็จ: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The planner's own failures, in the traveller's words.
  String _planError(ApiException failure) => switch (failure.statusCode) {
        401 => 'เข้าสู่ระบบก่อนสร้างแผน',
        429 => 'ขอแผนจาก AI ครบโควตาชั่วโมงนี้แล้ว ลองใหม่ภายหลัง',
        502 => 'AI ตอบกลับไม่สมบูรณ์ กดลองใหม่ได้เลย',
        503 => 'ระบบ AI ยังไม่พร้อมใช้งาน',
        _ => 'สร้างแผนไม่สำเร็จ: ${failure.message}',
      };

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _GuestPickerSheet extends StatefulWidget {
  const _GuestPickerSheet({
    required this.initialAdults,
    required this.initialChildren,
  });

  final int initialAdults;
  final int initialChildren;

  @override
  State<_GuestPickerSheet> createState() => _GuestPickerSheetState();
}

class _GuestPickerSheetState extends State<_GuestPickerSheet> {
  late int _adults;
  late int _children;

  @override
  void initState() {
    super.initState();
    _adults = widget.initialAdults;
    _children = widget.initialChildren;
  }

  @override
  Widget build(BuildContext context) {
    // The inset lives in the padding, not in a SafeArea around the sheet:
    // wrapping the outside lifts the white panel clear of the bottom edge and
    // leaves a strip of the dimmed page showing beneath it.
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(28, 24, 28, 26 + bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFFFDFDFD),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _GuestCountRow(
            title: 'ผู้ใหญ่',
            subtitle: 'อายุ 18 ปีขึ้นไป',
            value: _adults,
            canDecrease: _adults > 1,
            onDecrease: () => setState(() => _adults--),
            onIncrease: () => setState(() => _adults++),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1, color: Color(0xFFE8D8B6)),
          ),
          _GuestCountRow(
            title: 'เด็ก',
            subtitle: 'อายุ 0-17 ปี',
            value: _children,
            canDecrease: _children > 0,
            onDecrease: () => setState(() => _children--),
            onIncrease: () => setState(() => _children++),
          ),
          const SizedBox(height: 36),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(58),
                    foregroundColor: const Color(0xFF202020),
                    side: const BorderSide(
                      color: Color(0xFFE5D2A5),
                      width: 1.5,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('ยกเลิก'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop((_adults, _children)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58),
                    backgroundColor: const Color(0xFFFF765E),
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('ยืนยัน'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GuestCountRow extends StatelessWidget {
  const _GuestCountRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.canDecrease,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String title;
  final String subtitle;
  final int value;
  final bool canDecrease;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF191919),
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF89918D),
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
        _GuestStepperButton(
          icon: Icons.remove,
          enabled: canDecrease,
          onTap: onDecrease,
        ),
        SizedBox(
          width: 54,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF1E1E1E),
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _GuestStepperButton(
          icon: Icons.add,
          enabled: true,
          onTap: onIncrease,
        ),
      ],
    );
  }
}

class _GuestStepperButton extends StatelessWidget {
  const _GuestStepperButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: CircleBorder(
        side: BorderSide(
          color: enabled ? const Color(0xFFE5D2A5) : const Color(0xFFEAE6DC),
          width: 1.5,
        ),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            icon,
            size: 24,
            color: enabled ? const Color(0xFF202020) : const Color(0xFFBEBEB8),
          ),
        ),
      ),
    );
  }
}

/// What the date dialog hands back: either an exact range, or a night count
/// with no dates attached.
/// ความเข้มข้นของทริป, as `[TripIntensity wire value, title, subtitle]` —
/// keyed by the wire value so a pick goes up as `pace` untranslated.
const tripPaceTiers = <List<String>>[
  ['slow_life', 'Slow Life', '3 - 4 สถานที่/วัน'],
  ['chill', 'Chill', '5 - 6 สถานที่/วัน'],
  ['balance', 'Balance', '8 สถานที่/วัน'],
  ['active', 'Active', '9 - 11 สถานที่/วัน'],
  ['hardcore', 'Hardcore', '12+ สถานที่/วัน'],
];

/// เงื่อนไข / ข้อจำกัด, in the order the design lists them. Four have a
/// `TripConstraint`; the dietary two do not and go up as `customConstraints`.
const tripConstraintChips = <String>[
  'มีผู้สูงอายุ',
  'ผู้ใช้รถเข็น',
  'อิสลาม',
  'มังสวิรัติ',
  'เดินเยอะไม่ได้',
  'มีเด็กเล็ก',
];

/// The pickers behind the wizard's header, for any page that edits the same
/// facts — the plan editor's ข้อมูลทริป sheet opens these very ones.
Future<DestinationOption?> pickTripDestination(BuildContext context) =>
    Navigator.of(context).push<DestinationOption>(
      MaterialPageRoute(builder: (_) => const _DestinationSearchPage()),
    );

Future<TripDates?> pickTripDates(
  BuildContext context, {
  DateTime? start,
  DateTime? end,
  int nights = 0,
}) =>
    showModalBottomSheet<TripDates>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (_) => _TripDatesSheet(start: start, end: end, nights: nights),
    );

/// Adults and children, in that order.
Future<(int, int)?> pickTripGuests(
  BuildContext context, {
  required int adults,
  int children = 0,
}) =>
    showModalBottomSheet<(int, int)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (_) => _GuestPickerSheet(
        initialAdults: adults,
        initialChildren: children,
      ),
    );

/// What the dates sheet answers: a range, or a length with no dates.
class TripDates {
  const TripDates({this.start, this.end, required this.nights});

  final DateTime? start;
  final DateTime? end;
  final int nights;
}

const _thaiMonths = [
  'มกราคม',
  'กุมภาพันธ์',
  'มีนาคม',
  'เมษายน',
  'พฤษภาคม',
  'มิถุนายน',
  'กรกฎาคม',
  'สิงหาคม',
  'กันยายน',
  'ตุลาคม',
  'พฤศจิกายน',
  'ธันวาคม',
];

/// Sunday first, matching the grid.
const _thaiWeekdays = ['อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส'];

const _pickerPrimary = Color(0xFFFF765E);

/// The primary at rest behind a disabled confirm, matching the action bar.
const _pickerPrimaryMuted = Color(0xFFFFC9BD);

/// The band drawn under the days between the two endpoints.
const _pickerRangeBand = Color(0xFFFFEDE8);
const _pickerOutline = Color(0xFFE5D2A5);

/// "ระบุวันที่ / จำนวนคืน" — pick the exact days, or just say how many
/// nights. Shown as a bottom sheet, like the guest picker.
class _TripDatesSheet extends StatefulWidget {
  const _TripDatesSheet({this.start, this.end, this.nights = 0});

  final DateTime? start;
  final DateTime? end;
  final int nights;

  @override
  State<_TripDatesSheet> createState() => _TripDatesSheetState();
}

class _TripDatesSheetState extends State<_TripDatesSheet> {
  late bool _byDate;
  late DateTime _month;
  late DateTime? _start;
  late DateTime? _end;
  late int _nights;

  /// Midnight today: everything before it is unpickable.
  late final DateTime _today;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _start = widget.start;
    _end = widget.end;
    _nights = widget.nights > 0 ? widget.nights : 1;
    // Reopening on a chosen range should show it, not this month.
    _byDate = widget.start != null || widget.nights == 0;
    _month = DateTime(
      (_start ?? _today).year,
      (_start ?? _today).month,
    );
  }

  bool get _canConfirm => _byDate ? _start != null : _nights > 0;

  void _shiftMonth(int by) {
    final next = DateTime(_month.year, _month.month + by);
    // Nothing to pick in a month that has already gone.
    if (next.isBefore(DateTime(_today.year, _today.month))) return;
    setState(() => _month = next);
  }

  void _pick(DateTime day) {
    setState(() {
      // A third tap starts a new range rather than extending the old one.
      if (_start == null || _end != null || day.isBefore(_start!)) {
        _start = day;
        _end = null;
      } else {
        _end = day;
      }
    });
  }

  void _confirm() {
    if (!_canConfirm) return;
    if (_byDate) {
      final start = _start!;
      final end = _end ?? start;
      Navigator.of(context).pop(
        TripDates(
          start: start,
          end: end,
          nights: end.difference(start).inDays,
        ),
      );
      return;
    }
    // Nights only: the traveller has not committed to dates yet.
    Navigator.of(context).pop(TripDates(nights: _nights));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      // Never taller than the screen: a long month plus a large text scale
      // would otherwise push the buttons off the bottom.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      // The inset goes in the padding, not a SafeArea around the sheet.
      padding: EdgeInsets.fromLTRB(
        16,
        18,
        16,
        18 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeToggle(
            byDate: _byDate,
            onChanged: (value) => setState(() => _byDate = value),
          ),
          const SizedBox(height: 18),
          Flexible(
            child: SingleChildScrollView(
              child: _byDate ? _calendar() : _nightsPicker(),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: const Color(0xFF202020),
                    side: const BorderSide(color: _pickerOutline, width: 1.5),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('ยกเลิก'),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FilledButton(
                  onPressed: _canConfirm ? _confirm : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: _pickerPrimary,
                    disabledBackgroundColor: _pickerPrimaryMuted,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('ยืนยัน'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _calendar() {
    final firstOfMonth = DateTime(_month.year, _month.month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    // DateTime.sunday is 7; the grid starts on Sunday.
    final leading = firstOfMonth.weekday % 7;
    final atFirstMonth =
        _month.year == _today.year && _month.month == _today.month;

    return Column(
      children: [
        Row(
          children: [
            _MonthArrow(
              icon: Icons.chevron_left,
              enabled: !atFirstMonth,
              onTap: () => _shiftMonth(-1),
            ),
            Expanded(
              child: Text(
                // Thai dates are written in the Buddhist era.
                '${_thaiMonths[_month.month - 1]} ${_month.year + 543}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1B1B1B),
                ),
              ),
            ),
            _MonthArrow(
              icon: Icons.chevron_right,
              enabled: true,
              onTap: () => _shiftMonth(1),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final label in _thaiWeekdays)
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF8E8B84),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.05,
          children: [
            for (var i = 0; i < leading; i++) const SizedBox.shrink(),
            for (var day = 1; day <= daysInMonth; day++)
              _DayCell(
                date: DateTime(_month.year, _month.month, day),
                start: _start,
                end: _end,
                today: _today,
                onTap: _pick,
              ),
          ],
        ),
      ],
    );
  }

  Widget _nightsPicker() {
    return Column(
      children: [
        const SizedBox(height: 14),
        const Text(
          'เลือกจำนวนคืนที่ต้องการพัก',
          style: TextStyle(fontSize: 15, color: Color(0xFF9C988F)),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _GuestStepperButton(
              icon: Icons.remove,
              enabled: _nights > 1,
              onTap: () => setState(() => _nights--),
            ),
            SizedBox(
              width: 130,
              child: Text(
                '$_nights คืน',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: _pickerPrimary,
                ),
              ),
            ),
            _GuestStepperButton(
              icon: Icons.add,
              enabled: true,
              onTap: () => setState(() => _nights++),
            ),
          ],
        ),
        const SizedBox(height: 26),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.byDate, required this.onChanged});

  final bool byDate;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: _pickerOutline, width: 1.5),
      ),
      child: Row(
        children: [
          _ModeToggleHalf(
            label: 'ระบุวันที่',
            active: byDate,
            onTap: () => onChanged(true),
          ),
          _ModeToggleHalf(
            label: 'จำนวนคืน',
            active: !byDate,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _ModeToggleHalf extends StatelessWidget {
  const _ModeToggleHalf({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? _pickerPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : const Color(0xFF1F1F1F),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onTap : null,
      icon: Icon(icon),
      iconSize: 26,
      color: const Color(0xFF1B1B1B),
      disabledColor: const Color(0xFFD3D0C9),
      splashRadius: 22,
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.start,
    required this.end,
    required this.today,
    required this.onTap,
  });

  final DateTime date;
  final DateTime? start;
  final DateTime? end;
  final DateTime today;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final past = date.isBefore(today);
    final isStart = start != null && _sameDay(date, start!);
    final isEnd = end != null && _sameDay(date, end!);
    final inRange = start != null &&
        end != null &&
        date.isAfter(start!) &&
        date.isBefore(end!);

    return Stack(
      children: [
        // The connecting band sits behind the endpoints so a range reads as one
        // run rather than two circles.
        if (inRange || (isStart && end != null) || isEnd)
          Positioned.fill(
            child: Align(
              alignment: Alignment.center,
              child: Container(
                height: 38,
                margin: EdgeInsets.only(
                  left: isStart && end != null ? 14 : 0,
                  right: isEnd ? 14 : 0,
                ),
                color: _pickerRangeBand,
              ),
            ),
          ),
        Positioned.fill(
          child: Center(
            child: GestureDetector(
              onTap: past ? null : () => onTap(date),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isStart || isEnd ? _pickerPrimary : Colors.transparent,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 17,
                    color: isStart || isEnd
                        ? Colors.white
                        : past
                            ? const Color(0xFFC7C4BD)
                            : const Color(0xFF1B1B1B),
                    fontWeight:
                        isStart || isEnd ? FontWeight.w800 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _DestinationSearchPage extends ConsumerStatefulWidget {
  const _DestinationSearchPage();

  @override
  ConsumerState<_DestinationSearchPage> createState() =>
      _DestinationSearchPageState();
}

class _DestinationSearchPageState
    extends ConsumerState<_DestinationSearchPage> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Hands [option] back to the create-plan form, remembering it on the way.
  ///
  /// The whole option travels, not just its text: `POST /trips` wants the
  /// resolved `placeId` under `destinationPlace`, and only a type-ahead hit
  /// carries one.
  void _select(DestinationOption option) {
    final trimmed = option.value.trim();
    if (trimmed.isEmpty) return;

    ref.read(recentDestinationsProvider.notifier).record(trimmed);
    // The autocomplete session ends with the picker: popping drops the last
    // listener on `placesSessionProvider`, which auto-disposes.
    Navigator.of(context).pop(option);
  }

  /// Enter accepts what was typed even when the type-ahead found nothing —
  /// the API knows cities, and a traveller may be heading somewhere vaguer.
  void _submitTyped() {
    final typed = _searchController.text.trim();
    if (typed.isEmpty) return;
    // Free text the type-ahead did not match: a name with no place behind it.
    _select(DestinationOption(label: typed, sublabel: '', value: typed));
  }

  @override
  Widget build(BuildContext context) {
    // Watched, not read: `placesSessionProvider` auto-disposes, so without a
    // listener holding it open every lookup would mint a fresh token — which
    // is the per-keystroke billing the session exists to avoid.
    ref.watch(placesSessionProvider);

    final query = ref.watch(destinationQueryProvider).trim();
    final searching = query.length >= minDestinationQueryLength;
    final suggestions = ref.watch(destinationSuggestionsProvider);
    final recents = ref.watch(recentDestinationsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFFDFCF9),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _SearchHeader(
              controller: _searchController,
              loading: searching && suggestions.isLoading,
              onChanged: (value) =>
                  ref.read(destinationQueryProvider.notifier).state = value,
              onSubmit: _submitTyped,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
                children: [
                  if (recents.isNotEmpty) ...[
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'ค้นล่าสุด',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111827),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => ref
                              .read(recentDestinationsProvider.notifier)
                              .clear(),
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              'ล้าง',
                              style: TextStyle(
                                color: Color(0xFFA5A5A1),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: recents.map((label) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              onPressed: () => _select(DestinationOption(
                                label: label,
                                sublabel: '',
                                value: label,
                              )),
                              avatar: const Icon(Icons.history,
                                  size: 14, color: Color(0xFF8C928E)),
                              label: Text(label),
                              labelStyle: const TextStyle(
                                color: Color(0xFF4F5652),
                                fontSize: 11,
                              ),
                              side: const BorderSide(color: Color(0xFFE0E0DB)),
                              backgroundColor: Colors.white,
                              shape: const StadiumBorder(),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              visualDensity: VisualDensity.compact,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Divider(color: Color(0xFFE5DCC8)),
                    ),
                  ],
                  Text(
                    searching ? 'ผลการค้นหา' : 'Search Trend มาแรง',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (searching) ..._results(suggestions) else ..._trending(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _results(AsyncValue<List<DestinationOption>> suggestions) {
    // Checked before the value: an `AsyncError` carries the last good results
    // along with it, and rows answering an older query would be worse than
    // saying the lookup failed.
    if (suggestions.hasError) {
      return [
        _PickerNotice(
          icon: Icons.cloud_off_outlined,
          message: 'ค้นหาจุดหมายไม่สำเร็จ',
          actionLabel: 'ลองอีกครั้ง',
          onAction: () => ref.invalidate(destinationSuggestionsProvider),
        ),
      ];
    }

    // A rebuild carries the last results into the new `AsyncLoading`, so the
    // list keeps what it had rather than blinking between keystrokes. Only the
    // first search of a session has nothing to show.
    final options = suggestions.valueOrNull;
    if (options == null || (options.isEmpty && suggestions.isLoading)) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      ];
    }

    if (options.isEmpty) {
      return [
        // Not a dead end: what was typed is still usable as a destination.
        _PickerNotice(
          icon: Icons.travel_explore_outlined,
          message: 'ไม่พบจุดหมายที่ค้นหา',
          actionLabel: 'ใช้ "${_searchController.text.trim()}"',
          onAction: _submitTyped,
        ),
      ];
    }

    return options
        .map((option) => _DestinationResultTile(
              primary: option.label,
              secondary: option.sublabel,
              onTap: () => _select(option),
            ))
        .toList();
  }

  List<Widget> _trending() {
    final trending = ref.watch(trendingDestinationsProvider);
    if (trending.isEmpty) {
      return const [
        _PickerNotice(
          icon: Icons.explore_outlined,
          message: 'พิมพ์ชื่อเมืองหรือประเทศเพื่อค้นหา',
        ),
      ];
    }

    return trending
        .map((option) => _DestinationResultTile(
              primary: option.label,
              secondary: option.sublabel,
              onTap: () => _select(option),
            ))
        .toList();
  }
}

/// The picker's hero bar: back, then the search pill.
class _SearchHeader extends StatefulWidget {
  const _SearchHeader({
    required this.controller,
    required this.loading,
    required this.onChanged,
    required this.onSubmit,
    required this.onBack,
  });

  final TextEditingController controller;
  final bool loading;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onBack;

  @override
  State<_SearchHeader> createState() => _SearchHeaderState();
}

class _SearchHeaderState extends State<_SearchHeader> {
  /// Held here so the field's alignment can follow it: the hint is centred
  /// while the field is idle, but a centred caret sitting in the middle of
  /// the placeholder reads as though the cursor is lost, so typing starts at
  /// the left like any other search box.
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// Only an untouched, empty field keeps the design's centred hint.
  bool get _centred => !_focus.hasFocus && widget.controller.text.isEmpty;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final loading = widget.loading;
    final onChanged = widget.onChanged;
    final onSubmit = widget.onSubmit;
    final onBack = widget.onBack;
    // The hero runs behind the status bar, so its height has to include that
    // inset as well: at a fixed 118 the padding below the notch exceeded the
    // box and collapsed the search pill to nothing on any device with one.
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      height: topInset + 118,
      padding: EdgeInsets.fromLTRB(20, topInset + 42, 20, 22),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
        image: DecorationImage(
          image: AssetImage('assets/images/home_hero.jpg'),
          fit: BoxFit.cover,
        ),
      ),
      child: Row(
        children: [
          _RoundSearchButton(
            icon: Icons.chevron_left,
            backgroundColor: Colors.white,
            iconColor: const Color(0xFF2E7055),
            onTap: onBack,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 52,
              padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: const Color(0xFFE4D2A8), width: 2),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 18, color: Color(0xFFFF765E)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: _focus,
                      autofocus: true,
                      textAlign: _centred ? TextAlign.center : TextAlign.start,
                      textInputAction: TextInputAction.search,
                      onChanged: onChanged,
                      onSubmitted: (_) => onSubmit(),
                      decoration: const InputDecoration(
                        hintText: 'ค้นหาชื่อที่ ย่าน หรือประเทศ',
                        hintStyle: TextStyle(
                          color: Color(0xFF908F8A),
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  // Same footprint as the button it replaces, so the pill does
                  // not resize on every keystroke.
                  if (loading)
                    const SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.loading,
                          ),
                        ),
                      ),
                    )
                  else
                    _RoundSearchButton(
                      icon: Icons.chevron_right,
                      backgroundColor: const Color(0xFF090909),
                      iconColor: Colors.white,
                      onTap: onSubmit,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An empty, offline or hint state for the picker list.
class _PickerNotice extends StatelessWidget {
  const _PickerNotice({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          // An icon rather than an emoji: this build ships no emoji font, so a
          // glyph here would render as a tofu box.
          Icon(icon, size: 34, color: const Color(0xFFB9BDB8)),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF8D928F)),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  color: Color(0xFFFF765E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoundSearchButton extends StatelessWidget {
  const _RoundSearchButton({
    required this.icon,
    required this.backgroundColor,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(icon, color: iconColor, size: 27),
        ),
      ),
    );
  }
}

class _DestinationResultTile extends StatelessWidget {
  const _DestinationResultTile({
    required this.primary,
    required this.secondary,
    required this.onTap,
  });

  final String primary;
  final String secondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.location_on,
                color: Color(0xFF2D7757),
                size: 23,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    primary,
                    style: const TextStyle(
                      color: Color(0xFF181818),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (secondary.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      secondary,
                      style: const TextStyle(
                        color: Color(0xFF8E8E8A),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateTripHeader extends StatelessWidget {
  const _CreateTripHeader({
    super.key,
    required this.destinationController,
    required this.startDate,
    required this.endDate,
    required this.nights,
    required this.travelers,
    required this.children,
    required this.onDestinationTap,
    required this.onPickDate,
    required this.onGuestTap,
    required this.guestsChosen,
  });

  final TextEditingController destinationController;
  final DateTime? startDate;
  final DateTime? endDate;
  final int nights;
  final int travelers;
  final int children;
  final VoidCallback onDestinationTap;
  final VoidCallback onPickDate;
  final VoidCallback onGuestTap;

  /// The traveller has been through the guest sheet. Until then the row shows
  /// the default party, which is a suggestion rather than an answer.
  final bool guestsChosen;

  @override
  Widget build(BuildContext context) {
    final hasDate = (startDate != null && endDate != null) || nights > 0;
    final dateText = startDate != null && endDate != null
        ? '${_fmtDate(startDate)} - ${_fmtDate(endDate)}'
        : nights > 0
            ? '$nights คืน'
            : 'Date';
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 12,
        16,
        20,
      ),
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/home_hero.jpg'),
          fit: BoxFit.cover,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // The back button and the title are drawn by the pinned bar above
          // this, which stays put while the hero scrolls under it. The space
          // they used to take is kept so the hero is laid out as before.
          const SizedBox(height: 30),
          const SizedBox(height: 26),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF668078).withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                TripHeaderInput(
                  icon: 'assets/icons/field_location.svg',
                  child: TextFormField(
                    controller: destinationController,
                    readOnly: true,
                    onTap: onDestinationTap,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Destination is required'
                        : null,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Destination',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TripHeaderInput(
                  icon: 'assets/icons/field_calendar.svg',
                  label: dateText,
                  filled: hasDate,
                  onTap: onPickDate,
                ),
                const SizedBox(height: 10),
                TripHeaderInput(
                  icon: 'assets/icons/field_guests.svg',
                  label: children == 0
                      ? 'ผู้ใหญ่, $travelers คน'
                      : 'ผู้ใหญ่ $travelers, เด็ก $children คน',
                  filled: guestsChosen,
                  onTap: onGuestTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The page's top bar, pinned over the scrolling hero.
///
/// Transparent at rest, so it reads as part of the hero exactly as it did
/// when it lived inside it; once the hero has scrolled by it becomes the page
/// background and its ink darkens to match.
class _StickyTopBar extends StatelessWidget {
  const _StickyTopBar({required this.t, required this.onBack});

  /// 0 over the hero, 1 over the page background.
  final double t;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The bar covers the status bar, so the clock flips with it.
      value: t < 0.5 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 12,
          16,
          12,
        ),
        decoration: BoxDecoration(
          color: Color.lerp(
            const Color(0x00FDFCF9),
            const Color(0xFFFDFCF9),
            t,
          ),
          border: Border(
            bottom: BorderSide(
              color: const Color(0xFFE8E1D5).withValues(alpha: t),
            ),
          ),
        ),
        child: Row(
          children: [
            InkWell(
              onTap: onBack,
              borderRadius: BorderRadius.circular(99),
              child: Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chevron_left,
                  size: 22,
                  color: Color(0xFF315B4B),
                ),
              ),
            ),
            Expanded(
              child: Text(
                'สร้างทริปของคุณ',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color.lerp(Colors.white, const Color(0xFF1E1E1E), t),
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  shadows: [
                    // The shadow only earns its place against the photo.
                    Shadow(
                      color: Colors.black38.withValues(alpha: 0.38 * (1 - t)),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 30),
          ],
        ),
      ),
    );
  }
}

/// One row of the header's panel: a round icon, then a value or a field.
class TripHeaderInput extends StatelessWidget {
  const TripHeaderInput({
    super.key,
    this.icon,
    this.iconData,
    this.label,
    this.child,
    this.onTap,
    this.filled = false,
  }) : assert(icon != null || iconData != null);

  /// An `assets/icons` path. The design's own strokes, which already carry
  /// their colour, so they are drawn as-is rather than tinted.
  final String? icon;

  /// For a row the design has no stroke for, drawn in the strokes' orange.
  final IconData? iconData;
  final String? label;
  final Widget? child;
  final VoidCallback? onTap;

  /// The label is something the traveller chose, not a placeholder, so it
  /// reads in the page's own ink — the same as the destination beside it.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFAFAFA),
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: SizedBox(
          height: 54,
          child: Row(
            children: [
              const SizedBox(width: 15),
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFEEE7),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: icon != null
                      ? SvgPicture.asset(icon!, width: 16, height: 16)
                      : Icon(iconData, size: 16, color: AppColors.brandOrange),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: child ??
                    Text(
                      label!,
                      style: TextStyle(
                        // The page writes its colours out in hex; this is
                        // AppColors.foreground, the ink the destination above
                        // already uses.
                        color: filled
                            ? const Color(0xFF1E1E1E)
                            : const Color(0xFF8C8C8C),
                        fontSize: 14,
                        fontWeight: filled ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateModeSwitch extends StatelessWidget {
  const _CreateModeSwitch({required this.aiSelected, required this.onChanged});

  final bool aiSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF0EDE5),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: [
          _ModeButton(
            label: 'AI จัดแผนให้',
            icon: 'assets/icons/ai_glyph.svg',
            selected: aiSelected,
            gradient: _aiGradient,
            onTap: () => onChanged(true),
          ),
          _ModeButton(
            label: 'สร้างด้วยตัวเอง',
            selected: !aiSelected,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

/// The AI half's fill, read off the design: blue at the left, through the
/// coral the sparkle itself is drawn in, to amber at the right.
const _aiGradient = LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [
    Color(0xFF144BF5),
    Color(0xFFD17A84),
    Color(0xFFFF8769),
    Color(0xFFF2DF68),
  ],
  stops: [0, 0.50, 0.62, 1],
);

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.gradient,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// An `assets/icons` path, shown only while this half is the chosen one —
  /// the design puts the sparkle on the live AI pill, not the idle one.
  final String? icon;

  /// Fills the pill instead of the flat coral when selected.
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Null, never `Colors.transparent`: a BoxDecoration's colour
            // modulates its gradient's alpha, so a transparent colour erases
            // the gradient completely.
            color:
                selected && gradient == null ? const Color(0xFFFF7D63) : null,
            gradient: selected ? gradient : null,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null && selected) ...[
                SvgPicture.asset(
                  icon!,
                  width: 16,
                  height: 16,
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFF8B8B84),
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ" — the same nudge the plan editor
/// carries, drawn with the design's dashed edge.
/// The wait while the planner works. It runs 10–30 seconds, so the screen
/// says what is happening rather than showing a bare spinner.
class _Thinking extends StatefulWidget {
  const _Thinking();

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking> {
  static const _steps = [
    'กำลังค้นหาสถานที่…',
    'กำลังจัดลำดับการเดินทาง…',
    'กำลังตรวจเส้นทางและเวลา…',
    'ใกล้เสร็จแล้ว…',
  ];

  int _step = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Paced to outlast a typical generation without looping back to the
    // first step, which would read as though it had started over.
    _ticker = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted) return;
      setState(() => _step = (_step + 1).clamp(0, _steps.length - 1));
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xF2FDFCF9),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              gradient: _aiGradient,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset(
                'assets/icons/ai_glyph.svg',
                width: 32,
                height: 32,
                colorFilter: const ColorFilter.mode(
                  Colors.white,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'AI กำลังจัดแผนให้',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1E1E1E),
            ),
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              _steps[_step],
              key: ValueKey<int>(_step),
              style: const TextStyle(fontSize: 13, color: Color(0xFF8C8C8C)),
            ),
          ),
          const SizedBox(height: 26),
          const SizedBox(
            width: 150,
            child: LinearProgressIndicator(
              minHeight: 4,
              backgroundColor: Color(0xFFF0EDE5),
              color: Color(0xFFFF7D63),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreBanner extends StatelessWidget {
  const _ExploreBanner({required this.onTap, this.busy = false});

  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: const Color(0xFFFF7D63).withValues(alpha: 0.55),
        radius: 16,
      ),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF4EE),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: Color(0xFFFF7D63),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: SvgPicture.asset(
                  'assets/icons/explore_compass.svg',
                  width: 15,
                  height: 15,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ',
                style: TextStyle(
                  color: Color(0xFF1E1E1E),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: busy ? null : onTap,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7D63)
                      .withValues(alpha: busy ? 0.55 : 1),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: busy
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'สำรวจ',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(Icons.chevron_right,
                              size: 17, color: Colors.white),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What came back from แนะนำสถานที่, under the banner that opened it.
///
/// Shown in full rather than as a count: these are the only part of the ask
/// the traveller chose place by place, and an id sent by mistake lands as a
/// real stop in the plan.
class _PickedPlaces extends StatelessWidget {
  const _PickedPlaces({required this.places, required this.onRemove});

  final List<Place> places;
  final ValueChanged<Place> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'สถานที่ที่เลือกไว้ ${places.length} แห่ง',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final place in places)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 7, 7, 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4EE),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: const Color(0xFFFF7D63).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        place.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF1E1E1E),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'เอาออก',
                      child: GestureDetector(
                        onTap: () => onRemove(place),
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFF7D63),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close,
                              size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The banner's dashed edge. Drawn rather than composed, because Flutter has
/// no dashed `Border`.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

class TripSectionTitle extends StatelessWidget {
  const TripSectionTitle({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (subtitle != null)
            Text(subtitle!,
                style: const TextStyle(fontSize: 9, color: Color(0xFF8D8D87))),
        ],
      ),
    );
  }
}

class TripChoiceWrap extends StatelessWidget {
  const TripChoiceWrap({
    super.key,
    required this.items,
    required this.selected,
    required this.onTap,
    this.showMore = false,
    this.moreLabel = '+ เพิ่ม',
  });

  /// `[label]`, or `[label, icon]`. The constraint chips carry no icon.
  final List<List<Object>> items;
  final List<String> selected;
  final ValueChanged<String> onTap;
  final bool showMore;
  final String moreLabel;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 9,
      children: [
        ...items.map((item) {
          final label = item[0] as String;
          final active = selected.contains(label);
          return _OutlineChip(
            label: label,
            icon: item.length > 1 ? item[1] as IconData : null,
            active: active,
            onTap: () => onTap(label),
          );
        }),
        if (showMore)
          _OutlineChip(
            label: moreLabel,
            active: true,
            onTap: () {},
          ),
      ],
    );
  }
}

class _OutlineChip extends StatelessWidget {
  const _OutlineChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });
  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: active ? const Color(0xFFFF7658) : const Color(0xFFE8D7B8),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 14,
                  color: active
                      ? const Color(0xFFFF7658)
                      : const Color(0xFFCAB37C)),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                  fontSize: 11,
                  color: active
                      ? const Color(0xFFFF7658)
                      : const Color(0xFF514D47),
                )),
          ],
        ),
      ),
    );
  }
}

/// The two-column card grid shared by "ความเข้มข้นของทริป" and "งบต่อคน / วัน".
class TripTierGrid extends StatelessWidget {
  const TripTierGrid({
    super.key,
    required this.items,
    required this.selected,
    required this.onTap,
  });

  /// `[key, title, subtitle]`.
  final List<List<String>> items;
  final String selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = (constraints.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: items.map((item) {
          final active = selected == item[0];
          return InkWell(
            onTap: () => onTap(item[0]),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              width: width,
              // A minimum rather than a fixed height: the Thai subtitle wraps
              // to two lines in a tile this narrow, and at a larger text scale
              // so does the label.
              constraints: const BoxConstraints(minHeight: 67),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: active ? const Color(0xFFFFF4EF) : Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: active
                      ? const Color(0xFFFF7658)
                      : const Color(0xFFE8E1D5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item[1],
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(item[2],
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF85827D))),
                ],
              ),
            ),
          );
        }).toList(),
      );
    });
  }
}

/// "ระบุเอง" — an exact figure, which overrides whichever bracket is selected.
class _CustomBudgetCard extends StatelessWidget {
  const _CustomBudgetCard({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE8E1D5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ระบุเอง',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F2EC),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  hintText: '฿',
                  hintStyle: TextStyle(color: Color(0xFF9A968E), fontSize: 12),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "ที่พัก / โรงแรม": booked already, or still looking.
class _LodgingChoice extends StatelessWidget {
  const _LodgingChoice({required this.selected, required this.onTap});

  final String selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F1E9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _LodgingOption(
            icon: Icons.confirmation_number_outlined,
            title: 'จองแล้ว',
            subtitle: 'แนบไฟล์การจองหรือลิงก์',
            active: selected == 'booked',
            onTap: () => onTap('booked'),
          ),
          const SizedBox(height: 10),
          _LodgingOption(
            icon: Icons.search,
            title: 'ยังไม่จอง',
            subtitle: 'บอกสไตล์กับเกรดคร่าวๆ',
            active: selected == 'searching',
            onTap: () => onTap('searching'),
          ),
        ],
      ),
    );
  }
}

class _LodgingOption extends StatelessWidget {
  const _LodgingOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFFFF4EF) : Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: active ? const Color(0xFFFF7658) : const Color(0xFFEDE7DB),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF6F3EC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color:
                    active ? const Color(0xFFFF7658) : const Color(0xFFB3AB99),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF8D8A83))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.step});

  /// 0-based. A step reached is a dash; one still ahead is a dot.
  final int step;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 2; i++) ...[
          if (i <= step)
            const SizedBox(
              width: 25,
              child: Divider(thickness: 6, color: Color(0xFFFFAA96)),
            )
          else
            const CircleAvatar(radius: 3, backgroundColor: Color(0xFFE8E3DB)),
          SizedBox(width: i <= step ? 6 : 7),
        ],
        Text('${step + 1} จาก 2',
            style: const TextStyle(fontSize: 9, color: Color(0xFF8D8983))),
      ],
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({
    required this.enabled,
    required this.saving,
    required this.secondaryLabel,
    required this.primaryLabel,
    required this.onSecondary,
    required this.onTap,
    this.showArrow = false,
  });

  final bool enabled;
  final bool saving;
  final String secondaryLabel;
  final String primaryLabel;
  final VoidCallback onSecondary;
  final VoidCallback onTap;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFDFCF9),
        border: Border(top: BorderSide(color: Color(0xFFE8DDBF))),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: saving ? null : onSecondary,
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 46,
                child: Center(
                  child: Text(
                    secondaryLabel,
                    style: const TextStyle(
                      color: Color(0xFF96948D),
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: enabled ? onTap : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 46,
                decoration: BoxDecoration(
                  color: enabled
                      ? const Color(0xFFFF7D63)
                      : const Color(0xFFFFC9BD),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Center(
                  child: saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              primaryLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (showArrow) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white70),
                                ),
                                child: const Icon(
                                  Icons.arrow_forward,
                                  size: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ],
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

/// dd/MM/yyyy, as the header reads it back.
String _fmtDate(DateTime? date) {
  if (date == null) return '--';
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$d/$m/${date.year}';
}
