import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/api/pluno_api.dart';
import '../../../core/config/feature_flags.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/extensions/currency_extensions.dart';
import '../../../shared/formatting/moderation_text.dart';
import '../../../shared/widgets/cover_image.dart';
import '../../../shared/widgets/glass_circle_button.dart';
import '../../../shared/widgets/full_image_viewer.dart';
import '../../trips/presentation/itinerary_display.dart';
import '../../trips/presentation/providers/trip_providers.dart';
import '../../trips/presentation/widgets/trip_map_card.dart';
import '../domain/plan_labels.dart';
import 'providers/edit_plan_providers.dart';
import 'widgets/add_place_sheet.dart';
import 'widgets/budget_sheets.dart';
import 'widgets/photo_choice_sheet.dart';
import 'widgets/plan_budget_tab.dart';
import 'widgets/suggest_places_sheet.dart';
import 'widgets/trip_identity_sheet.dart';
import 'widgets/travel_leg_sheet.dart';
import '../../create_post/domain/models/post_draft.dart';
import '../../create_post/presentation/widgets/post_audience_chip.dart';

/// The edit/delete sheet a stop's ⋯ button opens, for tests to scope to.
const stopMenuSheetKey = Key('stop-menu-sheet');

/// ทริปของฉัน's add-an-activity button for the day being shown.
const addActivityButtonKey = Key('add-activity-button');

/// จัดแผน's "+ เพิ่มสถานที่", beside the visibility chip.
const addPlaceButtonKey = Key('add-place-button');

/// "ลองใหม่" on a leg the server could not route.
const retryLegButtonKey = Key('retry-leg-button');

/// "ให้ระบบแนะนำ" on a leg whose traveller-picked mode found no route.
const recommendLegButtonKey = Key('recommend-leg-button');

/// "แนะนำการเดินทางใหม่" in the ⋮ menu.
const recommendAllLegsButtonKey = Key('recommend-all-legs-button');

/// A leg the server could not route.
const _legFailed = Color(0xFFD9534F);

/// The deep green the design uses for the active tab and the day numbers. It
/// is darker than [AppColors.primary], which is the button green.
const primaryColor = AppColors.brandPurple;

/// The panel behind a collapsible section.
const _panel = Color(0xFFF3F6F3);

/// The จัดแผน reference is warm: a cream band heads each section, a paler
/// cream holds its body, and cards sit on it with a tan edge.
const _sectionHead = Color.fromARGB(255, 254, 254, 254);
const _sectionBody = Color.fromARGB(255, 254, 254, 254);
const _cardEdge = Color.fromARGB(255, 253, 253, 253);

/// Editing a plan: the trip's facts on a cover hero, then the itinerary the
/// traveller fills in day by day.
class EditTripScreen extends ConsumerStatefulWidget {
  const EditTripScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<EditTripScreen> createState() => _EditTripScreenState();
}

class _EditTripScreenState extends ConsumerState<EditTripScreen> {
  int _tab = 0;

  /// Which day the ทริปของฉัน tab is showing. Clamped on read, so a trip that
  /// loses a day does not leave the picker pointing past the end.
  int _selectedDay = 0;

  /// So the map FAB can bring the card back into view from down the list.
  final _mapKey = GlobalKey();

  /// The FAB hides and shows the map. Folding it away gives the day's stops
  /// the whole screen, which is the point of the button.
  bool _mapOpen = true;
  bool _lodgingOpen = false;
  bool _scheduleOpen = true;

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(apiTripProvider(widget.tripId));

    return Scaffold(
      backgroundColor: Colors.white,
      // The map shortcut belongs to ทริปของฉัน, and only once the trip loaded.
      floatingActionButton: _tab == 1 && trip.hasValue
          ? FloatingActionButton(
              onPressed: _toggleMap,
              backgroundColor: AppColors.brandOrange,
              foregroundColor: Colors.white,
              tooltip: _mapOpen ? 'ซ่อนแผนที่' : 'ดูบนแผนที่',
              child: Icon(_mapOpen ? Icons.close : Icons.map_outlined),
            )
          : null,
      body: trip.when(
        data: _body,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorBody(
          error: error,
          onRetry: () => ref.invalidate(apiTripProvider(widget.tripId)),
        ),
      ),
    );
  }

  /// 0 while the nav bar still sits over the hero, 1 once the hero has gone
  /// by and the bar has to stand on the page's own background.
  final _navT = ValueNotifier<double>(0);
  final _heroKey = GlobalKey();

  @override
  void dispose() {
    _navT.dispose();
    _autoScroll?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    final box = _heroKey.currentContext?.findRenderObject() as RenderBox?;
    final heroHeight = box?.size.height ?? 320;
    // Start turning solid as the hero's last 60px pass under the bar.
    final start = (heroHeight - 60).clamp(0.0, double.infinity);
    final t = ((notification.metrics.pixels - start) / 60).clamp(0.0, 1.0);
    if ((_navT.value - t).abs() > 0.01) _navT.value = t;
    return false;
  }

  Widget _body(ApiTrip trip) {
    final plan = _PlanView.of(trip).withOrder(_localOrder);
    // A budget read that fails must not take the itinerary down with it, so
    // the lodging count falls back to zero rather than to an error state.
    final lodging =
        ref.watch(planAccommodationsProvider(widget.tripId)).valueOrNull ??
            const <BudgetItem>[];

    // Same deal for the stops' own photos: the place photo stands in until
    // the gallery answers, and stays if it never does.
    final stopPhotos =
        ref.watch(stopPhotosProvider(widget.tripId)).valueOrNull ??
            const <String, String>{};
    final stopMedia = ref.watch(stopMediaProvider(widget.tripId)).valueOrNull ??
        const <String, List<GalleryImage>>{};
    final covers = _coverCandidates(plan, stopMedia);
    _autoCover(trip, covers);
    // No cover set: the plan's first photo stands in, before the default.
    final heroCover = plan.coverImage ??
        (covers.isEmpty ? AppConstants.defaultCoverImage : covers.first.url);
    // What the top bar's menu acts on, as of this build.
    _menuTrip = trip;
    _menuCovers = covers;
    _menuCover = heroCover;

    final topInset = MediaQuery.paddingOf(context).top;

    return _StopPhotos(
      photos: stopPhotos,
      galleries: {
        for (final entry in stopMedia.entries)
          entry.key: [for (final image in entry.value) image.urls.large],
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Pinned first, so the tabs below stack under it rather than over it.
            SliverPersistentHeader(
              pinned: true,
              delegate: _StickyBar(
                extent: topInset + 60,
                builder: (context) => ValueListenableBuilder<double>(
                  valueListenable: _navT,
                  builder: (context, t, _) => _StickyNavBar(
                    // Only จัดแผน has a hero; elsewhere the bar is never over one.
                    t: _tab == 0 ? t : 1,
                    topInset: topInset,
                    onMenu: _openScheduleMenu,
                    onBack: _back,
                  ),
                ),
              ),
            ),
            // ทริปของฉัน and สรุปงบ open straight onto their own content.
            if (_tab == 0)
              SliverToBoxAdapter(
                child: _PlanHero(
                  key: _heroKey,
                  plan: plan,
                  coverImage: heroCover,
                  lodgingCount: lodging.length,
                  savingCover: _savingCover,
                ),
              ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _StickyBar(
                extent: 90,
                builder: (context) => Container(
                  color: AppColors.softScreen,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                  child: _PlanTabs(
                    selectedIndex: _tab,
                    onChanged: (index) => setState(() => _tab = index),
                  ),
                ),
              ),
            ),
            SliverPadding(
              // The map FAB floats over the bottom of the list on ทริปของฉัน, so
              // the last card needs room to clear it.
              padding: EdgeInsets.fromLTRB(20, 0, 20, _tab == 1 ? 96 : 40),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_tab == 0)
                    ..._planTab(plan, lodging, trip.visibility)
                  else if (_tab == 1)
                    ..._myTripTab(plan)
                  else
                    PlanBudgetTab(
                      tripId: widget.tripId,
                      groupSize: trip.customer?.groupSize ?? 1,
                      days: _budgetDays(plan),
                      onShare: () => _todo('แชร์สรุปงบยังไม่เปิดใช้งาน'),
                      onEditBudget: () => _editBudgetLimit(trip),
                      onAddExpense: () => _addExpense(plan, trip),
                    ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The day both tabs' pickers show, clamped to the days there are.
  int _dayIndex(_PlanView plan) =>
      plan.days.isEmpty ? 0 : _selectedDay.clamp(0, plan.days.length - 1);

  _PlanDay? _dayAt(_PlanView plan) =>
      plan.days.isEmpty ? null : plan.days[_dayIndex(plan)];

  /// The ทริปของฉัน tab: the plan on a map, a day picker, then that day's
  /// stops in the fuller card the design uses here.
  List<Widget> _myTripTab(_PlanView plan) {
    final days = plan.days;
    final index = days.isEmpty ? 0 : _selectedDay.clamp(0, days.length - 1);
    final day = days.isEmpty ? null : days[index];

    return [
      if (_mapOpen) ...[
        TripMapCard(
          key: _mapKey,
          stops: day?.stops ?? const <Activity>[],
          onMenu: () => _todo('ตัวเลือกแผนที่ยังไม่เปิดใช้งาน'),
        ),
        const SizedBox(height: 10),
      ],
      _DaySelector(
        days: days,
        selectedIndex: index,
        onSelect: (i) => setState(() => _selectedDay = i),
        onAddDay: () => _todo('เพิ่มวันยังไม่เปิดใช้งาน'),
      ),
      const SizedBox(height: 10),
      if (day == null || day.stops.isEmpty)
        const _EmptyNote('ยังไม่มีสถานที่ในวันนี้')
      else
        for (var i = 0; i < day.stops.length; i++) ...[
          // The leg sits between the cards it joins, as on the reference.
          if (i > 0)
            _MyTripLeg(
                stop: day.stops[i], segment: day.segmentInto(day.stops[i])),
          _MyTripStopCard(
            stop: day.stops[i],
            position: i + 1,
            onNavigate: () => _todo('นำทางยังไม่เปิดใช้งาน'),
          ),
        ],
      const SizedBox(height: 14),
      // Adds to the day the picker shows, so each day has its own way in.
      _AddActivityButton(
        dayNumber: day?.number,
        onTap: () => _addPlaceManually(plan, day),
      ),
    ];
  }

  /// The จัดแผน tab: the plan's own heading, the lodging panel and the day
  /// schedule. The other three tabs have no design yet.
  List<Widget> _planTab(
    _PlanView plan,
    List<BudgetItem> lodging,
    TripVisibility visibility,
  ) {
    final audience = PostAudience.fromVisibility(_visibility ?? visibility);
    return [
      // Who can see the plan, sharing it, and adding to it: one row, as the
      // reference sets them. Remix lives in the ตารางแผน ⋮ menu.
      _SectionHeading(
        leading: PostAudienceChip(
          audience: audience,
          onTap: () => _pickVisibility(audience),
        ),
        onShare: () => _todo('แชร์แผนยังไม่เปิดใช้งาน'),
        action: _PillButton(
          key: addPlaceButtonKey,
          label: 'เพิ่มสถานที่',
          icon: Icons.add,
          color: AppColors.brandOrange,
          onTap: () => _addPlaceManually(plan, _dayAt(plan)),
        ),
      ),
      const SizedBox(height: 10),
      // Only when there is something to show: an empty panel that opens onto
      // "no accommodation yet" is a tap that leads nowhere. It appears once
      // the budget read (where accommodations come from) has some.
      if (lodging.isNotEmpty) ...[
        _CollapsibleSection(
          title: 'ที่พักของคุณ',
          expanded: _lodgingOpen,
          onToggle: () => setState(() => _lodgingOpen = !_lodgingOpen),
          child: _LodgingList(items: lodging),
        ),
        const SizedBox(height: 10),
      ],
      _CollapsibleSection(
        title: 'ตารางแผน',
        expanded: _scheduleOpen,
        onToggle: () => setState(() => _scheduleOpen = !_scheduleOpen),
        actions: [
          // _MiniIconButton(
          //   icon: Icons.tune,
          //   tooltip: 'จัดเรียงวัน',
          //   onTap: () => _todo('จัดเรียงวันยังไม่เปิดใช้งาน'),
          // ),
          // _MiniIconButton(
          //   icon: Icons.more_vert,
          //   tooltip: 'ตัวเลือกเพิ่มเติม',
          //   onTap: _openScheduleMenu,
          // ),
        ],
        child: _ScheduleList(
          notice: _timeOrderNotice(plan),
          days: plan.days,
          selectedIndex: _dayIndex(plan),
          onSelectDay: (i) => setState(() => _selectedDay = i),
          onAddDay: () => _todo('เพิ่มวันยังไม่เปิดใช้งาน'),
          callbacks: _ScheduleCallbacks(
            onExplore: () => _explore(plan),
            onEditLeg: _editLeg,
            onEditStop: (stop) => _editStop(plan, stop),
            onDeleteStop: _deleteStop,
            onMoveStop: _moveStop,
            onDragAt: _onDragAt,
            onRetryLegs: _retryLegs,
            retryingLegs: _retryingLegs,
            onRecommendLeg: _recommendLeg,
            recommendingLegId: _recommendingLegId,
          ),
        ),
      ),
    ];
  }

  /// Stops on [day] whose arriving leg is still blank — every stop but the
  /// first, since nothing arrives at the start of a day.
  List<Activity> _blankLegs(_PlanDay day) => [
        for (var i = 1; i < day.stops.length; i++)
          if (day.stops[i].travelFromPrevious == null) day.stops[i],
      ];

  /// The leg arriving at the stop at [index]. It is stored on that stop, so
  /// the sheet saves onto it.
  Future<void> _editLeg(_PlanDay day, int index) async {
    if (index < 1 || index >= day.stops.length) return;
    final from = day.stops[index - 1];
    final to = day.stops[index];

    final saved = await showTravelLegSheet(
      context,
      tripId: widget.tripId,
      from: LegEnd(position: index, name: from.title),
      to: LegEnd(position: index + 1, name: to.title),
      arriving: to,
      emptyLegs: _blankLegs(day),
      segment: day.segmentInto(to),
      // A new mode is saved the moment it is picked, so the plan behind the
      // sheet catches up while it is still open.
      onSegmentChanged: (_) => ref.invalidate(apiTripProvider(widget.tripId)),
    );
    if (!saved || !mounted) return;
    ref.invalidate(apiTripProvider(widget.tripId));
    // The leg's cost lands in สรุปงบ under ค่าเดินทาง.
    ref.invalidate(planBudgetProvider(widget.tripId));
  }

  /// The pencil on a stop: the same form that adds one, filled in.
  Future<void> _editStop(_PlanView plan, Activity stop) async {
    _PlanDay? home;
    for (final day in plan.days) {
      if (day.stops.any((s) => s.id == stop.id)) home = day;
    }
    if (home == null || home.id.isEmpty) return;

    final outcome = await showAddPlaceSheet(
      context,
      tripId: widget.tripId,
      days: [
        for (final day in plan.days)
          if (day.id.isNotEmpty)
            AddPlaceDay(id: day.id, number: day.number, label: day.dateLabel),
      ],
      initialDayId: home.id,
      editing: stop,
    );
    if (!mounted || outcome != AddPlaceOutcome.updated) return;
    ref.invalidate(apiTripProvider(widget.tripId));
    _todo('บันทึก "${stop.title}" แล้ว');
  }

  /// What the traveller just picked, shown until the reload brings the
  /// server's own value back.
  TripVisibility? _visibility;

  Future<void> _pickVisibility(PostAudience current) async {
    final picked =
        await showAudiencePicker(context, current, title: 'ใครเห็นแผนนี้');
    if (picked == null || picked == current || !mounted) return;

    final previous = _visibility;
    setState(() => _visibility = picked.visibility);
    ApiTrip saved;
    try {
      final api = await ref.read(plunoApiProvider.future);
      // The first switch to public stamps publishedAt server-side; going
      // private again does not clear it. Switching to public/followers also
      // submits the plan for content moderation — `saved.moderation` says
      // whether it actually took effect yet.
      saved =
          await api.trips.update(widget.tripId, visibility: picked.visibility);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() => _visibility = previous);
      _todo(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนเปลี่ยนการมองเห็น'
          : 'เปลี่ยนการมองเห็นไม่สำเร็จ: ${failure.message}');
      return;
    } catch (error) {
      if (!mounted) return;
      setState(() => _visibility = previous);
      _todo('เปลี่ยนการมองเห็นไม่สำเร็จ: $error');
      return;
    }
    if (!mounted) return;
    ref.invalidate(apiTripProvider(widget.tripId));
    // Going private needs no check, so there is no `moderation` to read;
    // going public/followers usually clears it within this very request —
    // only say something different when it has not.
    final moderation = saved.moderation;
    _todo(moderation != null && moderation.status != ModerationStatus.approved
        ? moderationMessage(moderation)
        : 'ตั้งค่าเป็น ${picked.label} แล้ว');
  }

  /// Back to wherever the editor was opened from, falling back to the trip
  /// itself when it was opened cold from a link.
  void _back() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.goNamed(
      AppRoute.tripDetail.name,
      params: {'tripId': widget.tripId},
    );
  }

  /// The trip, cover photos and cover as last built — the menu opens from
  /// the top bar, outside the build that has them.
  ApiTrip? _menuTrip;
  List<CoverCandidate> _menuCovers = const <CoverCandidate>[];
  String? _menuCover;

  void _openScheduleMenu() {
    final trip = _menuTrip;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trip != null) ...[
              ListTile(
                key: editIdentityButtonKey,
                leading: const Icon(Icons.edit_outlined, color: primaryColor),
                title: const Text(
                  'แก้ไขข้อมูลทริป',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _editIdentity(trip);
                },
              ),
              ListTile(
                key: changeCoverButtonKey,
                enabled: !_savingCover,
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  color: primaryColor,
                ),
                title: const Text(
                  'เปลี่ยนรูปปก',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _changeCover(_menuCovers, _menuCover ?? '');
                },
              ),
            ],
            ListTile(
              key: recommendAllLegsButtonKey,
              enabled: !_recommendingAll,
              leading: const Icon(Icons.auto_awesome, color: primaryColor),
              title: const Text(
                'แนะนำการเดินทางใหม่',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle:
                  const Text('เลือกเดิน / ขนส่งสาธารณะ / ขับรถ ให้ทุกช่วง'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _recommendAllLegs();
              },
            ),
            ListTile(
              leading: const Icon(Icons.shuffle, color: primaryColor),
              title: const Text(
                'Remix Trip',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.goNamed(
                  AppRoute.remixTrip.name,
                  params: {'tripId': widget.tripId},
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Removes a stop, after asking. Deleting re-measures the legs around the
  /// gap it leaves, which is why [calculateTravelSegments] is left on.
  /// The order a day was just dragged into, until the server confirms it.
  ///
  /// Without this the row snaps back to the old position for as long as the
  /// request takes and then jumps again when the trip reloads.
  final Map<String, List<String>> _localOrder = {};

  /// The page's scroll view, which a dragged stop scrolls when it nears the
  /// top or bottom — the days it might be dropped on are often off screen.
  final _scroll = ScrollController();
  Timer? _autoScroll;
  Offset? _dragAt;

  void _onDragAt(Offset? at) {
    _dragAt = at;
    if (at == null) {
      _autoScroll?.cancel();
      _autoScroll = null;
      return;
    }
    _autoScroll ??=
        Timer.periodic(const Duration(milliseconds: 16), (_) => _stepScroll());
  }

  void _stepScroll() {
    final at = _dragAt;
    if (at == null || !_scroll.hasClients) return;
    final height = MediaQuery.sizeOf(context).height;
    // The pinned nav bar and tab bar cover the top ~150pt plus the notch.
    final topEdge = MediaQuery.paddingOf(context).top + 150 + 60;
    final bottomEdge = height - 80;
    double delta = 0;
    if (at.dy < topEdge) {
      delta = -((topEdge - at.dy) / 60).clamp(0.0, 1.0) * 14;
    } else if (at.dy > bottomEdge) {
      delta = ((at.dy - bottomEdge) / 80).clamp(0.0, 1.0) * 14;
    }
    if (delta == 0) return;
    final position = _scroll.position;
    final next = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (next != position.pixels) _scroll.jumpTo(next);
  }

  /// A stop dropped on a day. Within its own day this is a reorder; onto
  /// another it is `PATCH /items/:id/assign`, which neither PATCH /items nor
  /// the reorder endpoint can do.
  Future<void> _moveStop(_StopDrag drag, _PlanDay toDay, int insertAt) async {
    final fromDay = drag.fromDay;
    if (toDay.id.isNotEmpty && toDay.id == fromDay.id) {
      // [insertAt] counts the dragged stop where it still sits; the reorder
      // wants the index once it has been lifted out.
      final target = insertAt > drag.fromIndex ? insertAt - 1 : insertAt;
      if (target == drag.fromIndex) return;
      return _reorderStops(fromDay, drag.fromIndex, target);
    }

    // A placeholder day has no itinerary row yet; give it one first.
    final toId =
        toDay.id.isNotEmpty ? toDay.id : await _createDay(toDay.number);
    if (toId == null || !mounted) return;

    final fromIds = [
      for (final stop in fromDay.stops)
        if (stop.id != drag.stop.id) stop.id,
    ];
    final toIds = [for (final stop in toDay.stops) stop.id]
      ..insert(insertAt.clamp(0, toDay.stops.length), drag.stop.id);

    setState(() {
      _localOrder[fromDay.id] = fromIds;
      if (toDay.id.isNotEmpty) _localOrder[toDay.id] = toIds;
    });
    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.itinerary.assignItem(
        drag.stop.id,
        tripDayId: toId,
        orderIndex: insertAt.clamp(0, toDay.stops.length),
      );
    } on ApiException catch (failure) {
      if (mounted) {
        setState(() {
          _localOrder.remove(fromDay.id);
          _localOrder.remove(toDay.id);
        });
        _todo(failure.isUnauthorized
            ? 'เข้าสู่ระบบก่อนย้ายสถานที่'
            : 'ย้ายไม่สำเร็จ: ${failure.message}');
      }
      return;
    } catch (error) {
      if (mounted) {
        setState(() {
          _localOrder.remove(fromDay.id);
          _localOrder.remove(toDay.id);
        });
        _todo('ย้ายไม่สำเร็จ: $error');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _localOrder.remove(fromDay.id);
      _localOrder.remove(toDay.id);
      _noteTimeOrder(
        dayId: toId,
        stops: [
          ...toDay.stops.where((stop) => stop.id != drag.stop.id),
        ]..insert(insertAt.clamp(0, toDay.stops.length), drag.stop),
        movedId: drag.stop.id,
        undo: (api) => api.itinerary.assignItem(
          drag.stop.id,
          tripDayId: fromDay.id,
          orderIndex: drag.fromIndex,
        ),
      );
    });
    ref.invalidate(apiTripProvider(widget.tripId));
    ref.invalidate(planBudgetProvider(widget.tripId));
    _todo('ย้าย "${drag.stop.title}" ไปวันที่ ${toDay.number} แล้ว');
  }

  /// Moves a stop inside its day and sends the new order up.
  ///
  /// `PATCH /days/:id/items/order` wants **every** stop of that day — one
  /// missing or one from elsewhere is a 400 — so the whole list goes, and the
  /// server recalculates the legs while it is there.
  Future<void> _reorderStops(_PlanDay day, int oldIndex, int newIndex) async {
    final target = newIndex;
    if (day.id.isEmpty || target == oldIndex) return;
    if (oldIndex < 0 || oldIndex >= day.stops.length) return;

    final before = day.stops.map((stop) => stop.id).toList();
    final ids = List.of(before);
    final moved = ids.removeAt(oldIndex);
    ids.insert(target.clamp(0, ids.length), moved);

    setState(() => _localOrder[day.id] = ids);
    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.itinerary.reorderItems(day.id, ids);
    } on ApiException catch (failure) {
      if (mounted) {
        setState(() => _localOrder.remove(day.id));
        _todo(failure.isUnauthorized
            ? 'เข้าสู่ระบบก่อนจัดเรียงสถานที่'
            : 'จัดเรียงไม่สำเร็จ: ${failure.message}');
      }
      return;
    } catch (error) {
      if (mounted) {
        setState(() => _localOrder.remove(day.id));
        _todo('จัดเรียงไม่สำเร็จ: $error');
      }
      return;
    }
    if (!mounted) return;
    // The reload carries the server's order and its fresh legs; the local
    // stand-in has done its job.
    final byId = {for (final stop in day.stops) stop.id: stop};
    setState(() {
      _localOrder.remove(day.id);
      _noteTimeOrder(
        dayId: day.id,
        stops: [for (final id in ids) byId[id]!],
        movedId: moved,
        undo: (api) => api.itinerary.reorderItems(day.id, before),
      );
    });
    ref.invalidate(apiTripProvider(widget.tripId));
  }

  /// The last move, when it left its day's times out of clock order. The
  /// order is the traveller's to keep — an appointment can sit where it
  /// likes — so this only offers a fix, inline, and never blocks.
  _TimeOrderConflict? _timeConflict;
  bool _fixingTimes = false;

  /// Records a move's day for the notice. A move that leaves the times in
  /// order clears it, as does any later move.
  void _noteTimeOrder({
    required String dayId,
    required List<Activity> stops,
    required String movedId,
    required Future<void> Function(PlunoApi api) undo,
  }) {
    _timeConflict = timesOutOfOrder(stops)
        ? _TimeOrderConflict(dayId: dayId, movedId: movedId, undo: undo)
        : null;
  }

  /// The notice, for as long as its day is still out of order — fixing a
  /// time by hand clears it as surely as the buttons do.
  Widget? _timeOrderNotice(_PlanView plan) {
    final conflict = _timeConflict;
    if (conflict == null) return null;
    _PlanDay? day;
    for (final candidate in plan.days) {
      if (candidate.id == conflict.dayId) day = candidate;
    }
    if (day == null || !timesOutOfOrder(day.stops)) return null;
    Activity? moved;
    for (final stop in day.stops) {
      if (stop.id == conflict.movedId) moved = stop;
    }
    final found = day;
    return _TimeOrderNotice(
      dayNumber: found.number,
      busy: _fixingTimes,
      onAutoFix: () => _retimeDay(found),
      onEdit: moved == null ? null : () => _editStop(plan, moved!),
      onUndo: _undoMove,
      onDismiss: () => setState(() => _timeConflict = null),
    );
  }

  /// ปรับเวลาอัตโนมัติ: the day keeps its times, in clock order, and hands
  /// them out down the new order — so nothing moves to an hour nobody
  /// picked. Undone from the snackbar by putting the old times back.
  Future<void> _retimeDay(_PlanDay day) async {
    final changes = retimeInOrder(day.stops);
    if (changes.isEmpty || _fixingTimes) return;
    final previous = {
      for (final stop in day.stops)
        if (changes.containsKey(stop.id)) stop.id: stop.time!,
    };
    setState(() => _fixingTimes = true);
    final ok = await _writeTimes(changes);
    if (!mounted) return;
    setState(() {
      _fixingTimes = false;
      if (ok) _timeConflict = null;
    });
    ref.invalidate(apiTripProvider(widget.tripId));
    if (!ok) return _todo('ปรับเวลาไม่สำเร็จ ลองใหม่อีกครั้ง');
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text('ปรับเวลาวันที่ ${day.number} ให้เรียงตามลำดับแล้ว'),
        action: SnackBarAction(
          label: 'เลิกทำ',
          onPressed: () async {
            await _writeTimes(previous);
            if (mounted) ref.invalidate(apiTripProvider(widget.tripId));
          },
        ),
      ));
  }

  /// `PATCH /items/:id` with a new start time for each. False when any fails.
  Future<bool> _writeTimes(Map<String, String> times) async {
    try {
      final api = await ref.read(plunoApiProvider.future);
      for (final entry in times.entries) {
        await api.itinerary.updateItem(
          entry.key,
          startTime: Patch.value(entry.value),
        );
      }
      return true;
    } catch (error) {
      debugPrint('Retiming failed: $error');
      return false;
    }
  }

  /// เลิกทำ: puts the stop back where it was, times untouched.
  Future<void> _undoMove() async {
    final conflict = _timeConflict;
    if (conflict == null || _fixingTimes) return;
    setState(() => _fixingTimes = true);
    var ok = true;
    try {
      await conflict.undo(await ref.read(plunoApiProvider.future));
    } catch (error) {
      debugPrint('Undo move failed: $error');
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _fixingTimes = false;
      if (ok) _timeConflict = null;
    });
    ref.invalidate(apiTripProvider(widget.tripId));
    if (!ok) _todo('เลิกทำไม่สำเร็จ ลองใหม่อีกครั้ง');
  }

  Future<void> _deleteStop(Activity stop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ลบสถานที่นี้?'),
        content: Text('"${stop.title}" จะถูกเอาออกจากแผน'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style:
                TextButton.styleFrom(foregroundColor: const Color(0xFFE4574C)),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.itinerary.deleteItem(stop.id);
    } on ApiException catch (failure) {
      _todo(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนลบสถานที่'
          : 'ลบไม่สำเร็จ: ${failure.message}');
      return;
    } catch (error) {
      _todo('ลบไม่สำเร็จ: $error');
      return;
    }
    if (!mounted) return;
    ref.invalidate(apiTripProvider(widget.tripId));
  }

  /// Opens แนะนำสถานที่ for [day] and folds whatever was added back into the
  /// trip.
  Future<void> _addPlaces(_PlanView plan, _PlanDay? day) async {
    if (day == null || day.id.isEmpty) {
      _todo('วันนี้ยังไม่มีในแผน เพิ่มวันก่อนจึงจะเพิ่มสถานที่ได้');
      return;
    }
    // A destination picked off the trending rail or out of recents carries no
    // placeId, so the trip has coordinates for nothing. Look them up from the
    // text before giving up on the explorer.
    final anchor = plan.anchor ?? await _resolveAnchor(plan.destination);
    if (anchor == null) {
      _todo('ยังไม่รู้พิกัดของทริปนี้ เลือกจุดหมายหรือเพิ่มสถานที่แรกก่อน');
      return;
    }
    if (!mounted) return;

    final added = await showSuggestPlacesSheet(
      context,
      tripId: widget.tripId,
      dayId: day.id,
      dayNumber: day.number,
      latitude: anchor.latitude,
      longitude: anchor.longitude,
    );
    if (!added || !mounted) return;
    ref.invalidate(apiTripProvider(widget.tripId));
  }

  /// เพิ่มสถานที่ — the form, for a stop the traveller already knows. The
  /// explorer is one tap away inside it, and opens here rather than on top of
  /// the sheet so only one scrim is ever in play.
  Future<void> _addPlaceManually(_PlanView plan, _PlanDay? day) async {
    final target = day ?? _firstRealDay(plan) ?? _firstDay(plan);
    if (target == null) {
      _todo('ยังไม่มีวันในแผนนี้');
      return;
    }

    // A plan straight out of POST /trips has a duration but no itinerary rows,
    // so every day on screen is a placeholder with no id. Give the tapped one
    // a row now — otherwise the day count is real but nothing can be added to
    // it, and the traveller is stuck.
    final dayId =
        target.id.isNotEmpty ? target.id : await _createDay(target.number);
    if (dayId == null || !mounted) return;

    final outcome = await showAddPlaceSheet(
      context,
      tripId: widget.tripId,
      days: [
        for (final planDay in plan.days)
          if (planDay.id.isNotEmpty || planDay.number == target.number)
            AddPlaceDay(
              // The day just created is not in `plan` yet, which was read
              // before the write.
              id: planDay.number == target.number ? dayId : planDay.id,
              number: planDay.number,
              label: planDay.dateLabel,
            ),
      ],
      initialDayId: dayId,
    );
    if (!mounted) return;

    switch (outcome) {
      case AddPlaceOutcome.added:
      case AddPlaceOutcome.updated:
        ref.invalidate(apiTripProvider(widget.tripId));
      case AddPlaceOutcome.explore:
        await _addPlaces(
            plan,
            _PlanDay(
              id: dayId,
              number: target.number,
              dateLabel: target.dateLabel,
              date: target.date,
              stops: target.stops,
              segments: target.segments,
            ));
      case AddPlaceOutcome.cancelled:
        break;
    }
  }

  /// The banner's สำรวจ. Same trouble as adding a place by hand: on a new plan
  /// there is no day row to hang a stop off yet.
  Future<void> _explore(_PlanView plan) async {
    final target = _firstRealDay(plan) ?? _firstDay(plan);
    if (target == null) {
      _todo('ยังไม่มีวันในแผนนี้');
      return;
    }
    final dayId =
        target.id.isNotEmpty ? target.id : await _createDay(target.number);
    if (dayId == null || !mounted) return;

    await _addPlaces(
        plan,
        _PlanDay(
          id: dayId,
          number: target.number,
          dateLabel: target.dateLabel,
          date: target.date,
          stops: target.stops,
          segments: target.segments,
        ));
  }

  /// Turns the trip's destination text into coordinates, and remembers them on
  /// the trip so the next tap costs nothing.
  ///
  /// Two paid Google calls, which is why the result is written back. Only
  /// `destinationPlace` is sent: `update` rewrites the plan brief as a whole
  /// whenever any part of it is present, so the brief is left out entirely.
  Future<({double latitude, double longitude})?> _resolveAnchor(
    String destination,
  ) async {
    final query = destination.trim();
    if (query.isEmpty) return null;

    final PlaceLookup lookup;
    try {
      final api = await ref.read(plunoApiProvider.future);
      final session = PlacesSession();
      final hits =
          await api.places.autocomplete(query, sessionToken: session.token);
      if (hits.isEmpty) return null;
      lookup = await api.places.details(
        hits.first.externalRef,
        sessionToken: session.token,
      );
    } catch (error) {
      debugPrint('Anchor lookup failed for "$query": $error');
      return null;
    }

    final latitude = lookup.latitude;
    final longitude = lookup.longitude;
    if (latitude == null || longitude == null) return null;

    // Best effort: a failed write costs a repeat lookup, not the explorer.
    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.trips.update(
        widget.tripId,
        destinationPlace: DestinationPlace(
          placeId: lookup.externalRef,
          name: lookup.name,
          latitude: latitude,
          longitude: longitude,
        ),
      );
      ref.invalidate(apiTripProvider(widget.tripId));
    } catch (error) {
      debugPrint('Could not store the resolved place: $error');
    }

    return (latitude: latitude, longitude: longitude);
  }

  /// Creates the itinerary row for [dayNumber] and returns its id, or null
  /// when the write failed and the traveller has been told why.
  ///
  /// The date is left to the server: it already knows the trip's schedule, and
  /// a plan with no dates has none to send.
  Future<String?> _createDay(int dayNumber) async {
    try {
      final api = await ref.read(plunoApiProvider.future);
      final created =
          await api.itinerary.addDay(widget.tripId, dayNumber: dayNumber);
      ref.invalidate(apiTripProvider(widget.tripId));
      return created.id;
    } on ApiException catch (failure) {
      _todo(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนเพิ่มวัน'
          : 'เพิ่มวันที่ $dayNumber ไม่สำเร็จ: ${failure.message}');
      return null;
    } catch (error) {
      _todo('เพิ่มวันที่ $dayNumber ไม่สำเร็จ: $error');
      return null;
    }
  }

  _PlanDay? _firstDay(_PlanView plan) =>
      plan.days.isEmpty ? null : plan.days.first;

  _PlanDay? _firstRealDay(_PlanView plan) {
    for (final day in plan.days) {
      if (day.id.isNotEmpty) return day;
    }
    return null;
  }

  void _toggleMap() {
    setState(() => _mapOpen = !_mapOpen);
    // Showing it from far down the list would otherwise reveal a map nobody
    // can see, so bring it into view once the frame with it in has been laid
    // out.
    if (!_mapOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToMap());
  }

  void _scrollToMap() {
    final target = _mapKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      alignment: 0.1,
    );
  }

  /// The days a new expense can be filed under, in plan order.
  List<BudgetDayOption> _budgetDays(_PlanView plan) => [
        for (final day in plan.days)
          BudgetDayOption(
            number: day.number,
            label: day.dateLabel,
            date: day.date,
          ),
      ];

  /// แก้ไขงบ: the cap the สรุปงบ bar measures against. It lives on the trip,
  /// not in the budget, so this is a `trips.update` — and an empty field
  /// clears it, which is not the same as setting it to zero.
  Future<void> _editBudgetLimit(ApiTrip trip) async {
    final result = await showBudgetLimitSheet(
      context,
      current: trip.budgetLimit,
      groupSize: trip.customer?.groupSize ?? 1,
    );
    if (result == null || !mounted) return;

    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.trips.update(widget.tripId, budgetLimit: result.limit ?? 0);
      ref.invalidate(apiTripProvider(widget.tripId));
      ref.invalidate(planBudgetProvider(widget.tripId));
      if (mounted) _todo('บันทึกงบแล้ว');
    } on ApiException catch (failure) {
      _todo(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนแก้ไขงบ'
          : 'บันทึกงบไม่สำเร็จ: ${failure.message}');
    } catch (error) {
      _todo('บันทึกงบไม่สำเร็จ: $error');
    }
  }

  /// + เพิ่มค่าใช้จ่าย: standalone costs. Stop and accommodation costs are
  /// not entered here — they already count towards the budget through their
  /// own columns.
  Future<void> _addExpense(_PlanView plan, ApiTrip trip) async {
    final expenses = await showAddExpenseSheet(
      context,
      days: _budgetDays(plan),
      places: [
        for (final day in plan.days)
          for (final stop in day.stops)
            BudgetPlaceOption(id: stop.id, name: stop.title),
      ],
      groupSize: trip.customer?.groupSize ?? 1,
    );
    if (expenses == null || expenses.isEmpty || !mounted) return;

    try {
      final api = await ref.read(plunoApiProvider.future);
      for (final expense in expenses) {
        await api.budget.addExpense(
          widget.tripId,
          title: expense.title,
          amount: expense.amount,
          category: expense.category,
          date: expense.date,
        );
      }
      ref.invalidate(planBudgetProvider(widget.tripId));
      ref.invalidate(apiTripProvider(widget.tripId));
      if (mounted) {
        _todo(expenses.length == 1
            ? 'เพิ่ม "${expenses.single.title}" แล้ว'
            : 'เพิ่มค่าใช้จ่าย ${expenses.length} รายการแล้ว');
      }
    } on ApiException catch (failure) {
      _todo(failure.isUnauthorized
          ? 'เข้าสู่ระบบก่อนเพิ่มค่าใช้จ่าย'
          : 'เพิ่มค่าใช้จ่ายไม่สำเร็จ: ${failure.message}');
    } catch (error) {
      _todo('เพิ่มค่าใช้จ่ายไม่สำเร็จ: $error');
    }
  }

  bool _savingCover = false;

  /// Every stop photo, in plan order, once each: a stop's own upload if it
  /// has one, else its place's photo.
  List<CoverCandidate> _coverCandidates(
    _PlanView plan,
    Map<String, List<GalleryImage>> stopMedia,
  ) {
    final seen = <String>{};
    final candidates = <CoverCandidate>[];
    for (final day in plan.days) {
      for (final stop in day.stops) {
        final upload = stopMedia[stop.id]?.first;
        final placePhoto = stop.location?.imageUrl;
        final candidate = upload != null
            ? CoverCandidate(
                url: upload.urls.large,
                title: stop.title,
                mediaId: upload.id,
              )
            : placePhoto != null && stop.location?.placeId != null
                ? CoverCandidate(
                    url: placePhoto,
                    title: stop.title,
                    placeId: stop.location!.placeId,
                  )
                : null;
        if (candidate != null && seen.add(candidate.url)) {
          candidates.add(candidate);
        }
      }
    }
    return candidates;
  }

  Future<void> _changeCover(
    List<CoverCandidate> candidates,
    String currentUrl,
  ) async {
    if (_savingCover) return;
    final choice = await showCoverChoiceSheet(
      context,
      candidates: candidates,
      currentUrl: currentUrl,
    );
    if (choice == null || !mounted) return;
    await _saveCover(choice);
  }

  /// แก้ไขข้อมูลทริป. The name and dates show on the trip's cards too, so the
  /// traveller's own lists are re-read along with the trip.
  Future<void> _editIdentity(ApiTrip trip) async {
    final saved = await showTripIdentitySheet(context, trip);
    if (saved != true || !mounted) return;
    ref.invalidate(apiTripProvider(widget.tripId));
    refreshOwnTripLists(ref);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('บันทึกข้อมูลทริปแล้ว')),
    );
  }

  /// Makes [choice] the trip's cover. [quiet] is for the automatic one,
  /// which nobody asked for and so has nothing to say when it fails.
  Future<void> _saveCover(CoverChoice choice, {bool quiet = false}) async {
    if (_savingCover) return;
    setState(() => _savingCover = true);
    var saved = false;
    try {
      final api = await ref.read(plunoApiProvider.future);
      final media = api.media;
      // The cover has to be a gallery item, so a new photo is uploaded and a
      // place's photo is pulled in first.
      final mediaId = switch (choice) {
        CoverUpload(:final file) => (await media.upload(
            widget.tripId,
            bytes: await file.readAsBytes(),
            filename: file.name,
          ))
              .mediaId,
        CoverFromStop(:final candidate) => candidate.mediaId ??
            (await media.addFromPlace(
              widget.tripId,
              placeId: candidate.placeId!,
            ))
                .mediaId,
      };
      await media.setCover(widget.tripId, mediaId);
      saved = true;
    } catch (error) {
      debugPrint('Cover not saved: $error');
      if (mounted && !quiet) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('เปลี่ยนรูปปกไม่สำเร็จ ลองใหม่อีกครั้ง')),
        );
      }
    }
    if (!mounted) return;
    setState(() => _savingCover = false);
    ref.invalidate(apiTripProvider(widget.tripId));
    // The cards on the traveller's own walls carry the cover too, and they
    // are cached — without this they keep the old one until a restart.
    if (saved) refreshOwnTripLists(ref);
  }

  /// Set once the automatic cover has been tried on this visit, so a failure
  /// is not retried on every rebuild.
  bool _autoCoverTried = false;

  /// A trip with no cover takes its first stop photo — saved, not just shown
  /// here, so its cards and plan page stop showing the stock image. Waits
  /// for the gallery, so a stop's own upload wins over its place's photo, as
  /// it does on the hero.
  void _autoCover(ApiTrip trip, List<CoverCandidate> covers) {
    if (_autoCoverTried || trip.coverImage != null || covers.isEmpty) return;
    if (ref.read(stopMediaProvider(widget.tripId)).isLoading) return;
    _autoCoverTried = true;
    final first = covers.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _saveCover(CoverFromStop(first), quiet: true);
    });
  }

  bool _retryingLegs = false;

  /// Routes the trip's failed legs again. The server only touches the failed
  /// ones, so this is cheap to offer on every failed row.
  Future<void> _retryLegs() async {
    if (_retryingLegs) return;
    setState(() => _retryingLegs = true);
    String? problem;
    try {
      final api = await ref.read(plunoApiProvider.future);
      final legs = await api.itinerary.retryTravelSegments(widget.tripId);
      // A leg with no location or no route fails again by design; only the
      // provider's own failures mean the retry did not take.
      if (legs.any((leg) => leg.isRetryable)) {
        problem = 'ยังคำนวณระยะทางบางช่วงไม่ได้ ลองใหม่อีกครั้งภายหลัง';
      }
    } catch (error) {
      debugPrint('Travel segment retry failed: $error');
      problem = 'คำนวณระยะทางไม่สำเร็จ ลองใหม่อีกครั้ง';
    }
    if (!mounted) return;
    setState(() => _retryingLegs = false);
    ref.invalidate(apiTripProvider(widget.tripId));
    if (problem != null) _todo(problem);
  }

  /// The leg being handed back to the server's pick, for its spinner.
  String? _recommendingLegId;

  /// "ให้ระบบแนะนำ" on a leg whose own mode found no route: `AUTO` falls back
  /// through the modes until one works.
  Future<void> _recommendLeg(TravelSegment segment) async {
    if (_recommendingLegId != null) return;
    setState(() => _recommendingLegId = segment.id);
    String? problem;
    try {
      final api = await ref.read(plunoApiProvider.future);
      final leg = await api.itinerary.recommendTravelMode(segment.id);
      if (leg.hasFailed) problem = routeFailureMessage(leg);
    } catch (error) {
      debugPrint('Travel mode recommendation failed: $error');
      problem = 'เปลี่ยนวิธีเดินทางไม่สำเร็จ ลองใหม่อีกครั้ง';
    }
    if (!mounted) return;
    setState(() => _recommendingLegId = null);
    ref.invalidate(apiTripProvider(widget.tripId));
    if (problem != null) _todo(problem);
  }

  bool _recommendingAll = false;

  /// Re-picks the mode of every leg the server chose, for trips made back
  /// when every leg was a drive. Legs the traveller chose are left alone.
  Future<void> _recommendAllLegs() async {
    if (_recommendingAll) return;
    setState(() => _recommendingAll = true);
    String message;
    try {
      final api = await ref.read(plunoApiProvider.future);
      await api.itinerary.recommendTravelSegments(widget.tripId);
      message = 'อัปเดตวิธีเดินทางตามคำแนะนำแล้ว';
    } catch (error) {
      debugPrint('Travel segment recommendation failed: $error');
      message = 'แนะนำการเดินทางไม่สำเร็จ ลองใหม่อีกครั้ง';
    }
    if (!mounted) return;
    setState(() => _recommendingAll = false);
    ref.invalidate(apiTripProvider(widget.tripId));
    _todo(message);
  }

  void _todo(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error is ApiException && (error as ApiException).isNotFound
        ? 'ไม่พบทริปนี้'
        : 'โหลดแผนไม่สำเร็จ';
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.foreground,
            ),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('ลองอีกครั้ง')),
        ],
      ),
    );
  }
}

/// The cover card: nav row, trip name, dates, brief chips and the four counts.
class _PlanHero extends StatelessWidget {
  const _PlanHero({
    super.key,
    required this.plan,
    required this.coverImage,
    required this.lodgingCount,
    this.savingCover = false,
  });

  final _PlanView plan;

  /// The trip's cover, or the photo standing in for it.
  final String coverImage;
  final int lodgingCount;

  final bool savingCover;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Stack(
        children: [
          Positioned.fill(
            child: CoverImage(source: coverImage, fit: BoxFit.cover),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.62),
                    Colors.black.withValues(alpha: 0.52),
                    Colors.black.withValues(alpha: 0.80),
                  ],
                  stops: const [0, 0.42, 1],
                ),
              ),
            ),
          ),
          Padding(
            // Spacing and type are trimmed so the hero is a fifth shorter than
            // it was, with the same pieces in the same order.
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        plan.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          height: 1.12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    // The cover is changed from the menu now; this only says
                    // a new one is on its way.
                    if (savingCover) ...[
                      const SizedBox(width: 8),
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                _HeroDateRow(plan: plan),
                const SizedBox(height: 10),
                if (plan.chips.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final chip in plan.chips) _HeroChip(label: chip),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                _HeroStats(plan: plan, lodgingCount: lodgingCount),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// เปลี่ยนรูปปก and แก้ไขข้อมูลทริป in the top bar's menu.
const changeCoverButtonKey = Key('change-cover-button');
const editIdentityButtonKey = Key('edit-identity-button');

/// A sliver header of fixed height, so `pinned: true` makes it stick. Two of
/// these stack: the nav bar holds the top, the tabs come to rest beneath it.
class _StickyBar extends SliverPersistentHeaderDelegate {
  const _StickyBar({required this.extent, required this.builder});

  final double extent;
  final WidgetBuilder builder;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox(height: extent, child: builder(context));

  @override
  bool shouldRebuild(covariant _StickyBar old) =>
      // The builder closes over screen state — the tab bar's selected index,
      // for one — and a new closure every rebuild is exactly the signal that
      // something it reads may have changed. Comparing only the extent left
      // the pinned tab bar showing a stale selection.
      old.extent != extent || old.builder != builder;
}

/// The nav row on its own bar. It starts as the hero's dark top — the same
/// wash the gradient opens with — and turns into the page background once the
/// hero has scrolled by, taking its contents from white to ink with it.
class _StickyNavBar extends StatelessWidget {
  const _StickyNavBar({
    required this.t,
    required this.topInset,
    required this.onBack,
    required this.onMenu,
  });

  final double t;
  final double topInset;
  final VoidCallback onBack;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The bar covers the status bar, so the clock has to flip with it —
      // white over the hero's dark wash, ink once the bar turns pale.
      value: t < 0.5 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Container(
        padding: EdgeInsets.fromLTRB(16, topInset + 10, 16, 10),
        decoration: BoxDecoration(
          color: Color.lerp(
            Colors.black.withValues(alpha: 0.62),
            AppColors.softScreen,
            t,
          ),
          border: Border(
            bottom: BorderSide(
              color: AppColors.line.withValues(alpha: t),
            ),
          ),
        ),
        child: _HeroNavRow(t: t, onBack: onBack, onMenu: onMenu),
      ),
    );
  }
}

class _HeroNavRow extends StatelessWidget {
  const _HeroNavRow({
    required this.t,
    required this.onBack,
    required this.onMenu,
  });

  /// 0 over the hero, 1 over the page background.
  final double t;
  final VoidCallback onBack;

  /// The plan's own menu: Remix, แก้ไขรายละเอียดทริป and the rest.
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    // The plan page's glass buttons, so the two faces of a trip share a bar.
    return Row(
      children: [
        GlassCircleButton(
          icon: Icons.arrow_back_ios_new,
          tooltip: 'ย้อนกลับ',
          onTap: onBack,
        ),
        Expanded(
          child: Text(
            'สร้างทริป',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color.lerp(Colors.white, AppColors.foreground, t),
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        GlassCircleButton(
          key: planMenuButtonKey,
          icon: Icons.menu,
          iconSize: 18,
          tooltip: 'เมนู',
          onTap: onMenu,
        ),
      ],
    );
  }
}

/// The hamburger on the editor's top bar.
const planMenuButtonKey = Key('plan-menu-button');

class _HeroDateRow extends StatelessWidget {
  const _HeroDateRow({required this.plan});

  final _PlanView plan;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.white.withValues(alpha: 0.92),
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return Row(
      children: [
        const Icon(Icons.calendar_today_outlined,
            size: 14, color: Colors.white),
        const SizedBox(width: 7),
        // It shares its line with แก้ไขข้อมูล, so both halves give way.
        Flexible(
          child: Text(
            plan.dateLine,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (plan.durationLine.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('•', style: style),
          ),
          Flexible(
            child: Text(
              plan.durationLine,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _HeroStats extends StatelessWidget {
  const _HeroStats({required this.plan, required this.lodgingCount});

  final _PlanView plan;
  final int lodgingCount;

  @override
  Widget build(BuildContext context) {
    final tiles = <_StatTile>[
      _StatTile(value: '${plan.sightCount}', label: 'ที่เที่ยว'),
      _StatTile(value: '${plan.restaurantCount}', label: 'ร้านอาหาร'),
      _StatTile(value: '$lodgingCount', label: 'ที่พัก'),
      _StatTile(value: plan.perDayBudgetLabel, label: 'งบ/วัน'),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 9),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
      ),
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The plan views, as one segmented pill. สภาพอากาศ is hidden until it has
/// a design and data behind it.
class _PlanTabs extends StatelessWidget {
  const _PlanTabs({required this.selectedIndex, required this.onChanged});

  static const labels = ['จัดแผน', 'ทริปของฉัน', 'สรุปงบ'];

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFFFBFAF7),
        borderRadius: BorderRadius.circular(99),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        selectedIndex == i ? primaryColor : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: FittedBox(
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        color:
                            selectedIndex == i ? Colors.white : AppColors.muted,
                        fontSize: 14,
                        fontWeight: selectedIndex == i
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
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

/// A section title with share beside it and one coloured action pill —
/// "Remix Trip" on จัดแผน, "แก้ไขทริป" on ทริปของฉัน.
class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.leading,
    required this.onShare,
    required this.action,
  });

  final Widget leading;
  final VoidCallback onShare;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          // On the narrowest phones the leading chip gives way rather than
          // pushing the buttons off the edge.
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(fit: BoxFit.scaleDown, child: leading),
          ),
        ),
        Tooltip(
          message: 'แชร์แผน',
          child: GestureDetector(
            onTap: onShare,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.chipBorder),
              ),
              child: const Icon(
                Icons.ios_share,
                size: 18,
                color: AppColors.foreground,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: action)),
      ],
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled panel that opens and closes, with optional header buttons.
class _CollapsibleSection extends StatelessWidget {
  const _CollapsibleSection({
    required this.title,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.actions = const <Widget>[],
  });

  final String title;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _sectionBody,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: _sectionHead,
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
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
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                for (final action in actions) ...[
                  action,
                  const SizedBox(width: 6),
                ],
                Tooltip(
                  message: expanded ? 'ย่อ' : 'ขยาย',
                  child: GestureDetector(
                    onTap: onToggle,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: primaryColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (expanded)
            Padding(
              // Thin at the sides: the cards inside have their own padding,
              // and a second full gutter squeezed them.
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: AppColors.foreground),
        ),
      ),
    );
  }
}

class _LodgingList extends StatelessWidget {
  const _LodgingList({required this.items});

  final List<BudgetItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyNote('ยังไม่ได้เลือกที่พัก');
    }
    return Column(
      children: [
        for (final item in items) ...[
          _WhiteRow(
            child: Row(
              children: [
                const Icon(Icons.hotel_outlined, size: 18, color: primaryColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  item.amount.asBaht,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (item != items.last) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// Everything the schedule can do, bundled so the day cards do not each need
/// six constructor arguments.
class _ScheduleCallbacks {
  const _ScheduleCallbacks({
    required this.onExplore,
    required this.onEditLeg,
    required this.onEditStop,
    required this.onDeleteStop,
    required this.onMoveStop,
    required this.onDragAt,
    required this.onRetryLegs,
    required this.retryingLegs,
    required this.onRecommendLeg,
    required this.recommendingLegId,
  });

  /// Asks the server to route the legs that failed, then reloads the plan.
  final VoidCallback onRetryLegs;
  final bool retryingLegs;

  /// Hands a leg the traveller routed in vain back to the server's pick.
  final ValueChanged<TravelSegment> onRecommendLeg;
  final String? recommendingLegId;

  final VoidCallback onExplore;

  /// The leg arriving at the stop at [index] on [day].
  final void Function(_PlanDay day, int index) onEditLeg;
  final ValueChanged<Activity> onEditStop;
  final ValueChanged<Activity> onDeleteStop;

  /// A stop was dropped on [toDay], to sit before the stop now at
  /// [insertAt] — or at the end when [insertAt] equals the day's length.
  /// [toDay] may be the day it came from.
  final void Function(_StopDrag drag, _PlanDay toDay, int insertAt) onMoveStop;

  /// Where the pointer is while a stop is being dragged, so the page can
  /// scroll when it nears an edge; null when the drag ends.
  final ValueChanged<Offset?> onDragAt;
}

/// What a dragged stop carries.
class _StopDrag {
  const _StopDrag({
    required this.stop,
    required this.fromDay,
    required this.fromIndex,
  });

  final Activity stop;
  final _PlanDay fromDay;
  final int fromIndex;
}

class _ScheduleList extends StatelessWidget {
  const _ScheduleList({
    required this.days,
    required this.selectedIndex,
    required this.onSelectDay,
    required this.onAddDay,
    required this.callbacks,
    this.notice,
  });

  final List<_PlanDay> days;
  final int selectedIndex;
  final ValueChanged<int> onSelectDay;
  final VoidCallback onAddDay;
  final _ScheduleCallbacks callbacks;

  /// Shown above the day: today, the times a move left out of order.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One day at a time. A stop dragged onto another day's chip goes to
        // the end of that day — the chips are the only way to reach a day
        // that is not showing.
        _DaySelector(
          days: days,
          selectedIndex: selectedIndex,
          onSelect: onSelectDay,
          onAddDay: onAddDay,
          wrapChip: (i, chip) => _DayDropZone(
            day: days[i],
            insertAt: days[i].stops.length,
            onMoveStop: callbacks.onMoveStop,
            child: chip,
          ),
        ),
        const SizedBox(height: 12),
        if (kScheduleExploreBannerEnabled) ...[
          _ExploreBanner(onTap: callbacks.onExplore),
          const SizedBox(height: 12),
        ],
        if (notice != null) ...[notice!, const SizedBox(height: 12)],
        if (days.isEmpty)
          const _EmptyNote('ยังไม่มีวันในแผนนี้')
        else
          _DayCard(day: days[selectedIndex], callbacks: callbacks),
      ],
    );
  }
}

/// The nudge toward the place explorer, drawn with the design's dashed edge.
class _ExploreBanner extends StatelessWidget {
  const _ExploreBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: AppColors.brandOrange.withValues(alpha: 0.55),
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
              decoration: BoxDecoration(
                color: AppColors.brandOrange.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.explore_outlined,
                size: 18,
                color: AppColors.brandOrange,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ',
                style: TextStyle(
                  color: AppColors.foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onTap,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF28B6F),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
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
                    Icon(Icons.chevron_right, size: 17, color: Colors.white),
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

/// One day: the header the design always shows, then its stops with the legs
/// between them once there are any.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.callbacks});

  final _PlanDay day;
  final _ScheduleCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardEdge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The day picker above names the day, so the card only adds its
          // date. The header takes a drop too: on a long day it saves
          // dragging to the bottom.
          if (day.dateLabel.isNotEmpty)
            _DayDropZone(
              day: day,
              insertAt: day.stops.length,
              onMoveStop: callbacks.onMoveStop,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                child: _DayHeader(day: day),
              ),
            ),
          // An empty day still needs somewhere to drop a stop.
          if (day.stops.isEmpty)
            _DayDropZone(
              day: day,
              insertAt: 0,
              onMoveStop: callbacks.onMoveStop,
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'ยังไม่มีสถานที่ในวันนี้',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (day.stops.isNotEmpty) ...[
            if (day.dateLabel.isNotEmpty)
              const Divider(height: 1, color: _cardEdge),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < day.stops.length; i++)
                    // The leg above a stop travels with it, and the server
                    // recalculates the legs once the move lands.
                    _StopDropTarget(
                      key: ValueKey(day.stops[i].id),
                      day: day,
                      index: i,
                      onMoveStop: callbacks.onMoveStop,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The gap between two stops is the only place a leg
                          // can go: blank, it offers to add one; otherwise it
                          // shows the leg, which opens to edit.
                          if (i > 0)
                            if (_isBlankLeg(
                                day.stops[i], day.segmentInto(day.stops[i])))
                              _AddTravelRow(
                                onTap: () => callbacks.onEditLeg(day, i),
                              )
                            else
                              _LegRow(
                                from: day.stops[i - 1],
                                stop: day.stops[i],
                                segment: day.segmentInto(day.stops[i]),
                                onTap: () => callbacks.onEditLeg(day, i),
                                onRetry: callbacks.onRetryLegs,
                                retrying: callbacks.retryingLegs,
                                onRecommend: callbacks.onRecommendLeg,
                                recommendingId: callbacks.recommendingLegId,
                              ),
                          _StopCard(
                            stop: day.stops[i],
                            position: i + 1,
                            drag: _StopDrag(
                              stop: day.stops[i],
                              fromDay: day,
                              fromIndex: i,
                            ),
                            onDragAt: callbacks.onDragAt,
                            onEdit: () => callbacks.onEditStop(day.stops[i]),
                            onDelete: () =>
                                callbacks.onDeleteStop(day.stops[i]),
                          ),
                        ],
                      ),
                    ),
                  // Nothing after the last stop: there is no next
                  // destination to travel to. Appending by drag goes through
                  // the day header instead.
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A stop as a drop target: the upper half inserts before it, the lower half
/// after it, and a line shows which while a stop hovers.
class _StopDropTarget extends StatefulWidget {
  const _StopDropTarget({
    super.key,
    required this.day,
    required this.index,
    required this.onMoveStop,
    required this.child,
  });

  final _PlanDay day;
  final int index;
  final void Function(_StopDrag drag, _PlanDay toDay, int insertAt) onMoveStop;
  final Widget child;

  @override
  State<_StopDropTarget> createState() => _StopDropTargetState();
}

class _StopDropTargetState extends State<_StopDropTarget> {
  /// null while nothing hovers; true for "before", false for "after".
  bool? _before;

  bool _isSelf(_StopDrag drag) =>
      drag.fromDay.id == widget.day.id && drag.fromIndex == widget.index;

  void _track(DragTargetDetails<_StopDrag> details) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(details.offset);
    final before = local.dy < box.size.height / 2;
    if (before != _before) setState(() => _before = before);
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<_StopDrag>(
      onWillAcceptWithDetails: (details) => !_isSelf(details.data),
      onMove: (details) {
        if (!_isSelf(details.data)) _track(details);
      },
      onLeave: (_) => setState(() => _before = null),
      onAcceptWithDetails: (details) {
        final before = _before ?? true;
        setState(() => _before = null);
        widget.onMoveStop(
          details.data,
          widget.day,
          before ? widget.index : widget.index + 1,
        );
      },
      builder: (context, candidates, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (candidates.isNotEmpty && _before != null)
            Positioned(
              left: 0,
              right: 0,
              top: _before! ? -5 : null,
              bottom: _before! ? null : -5,
              child: const _DropLine(),
            ),
        ],
      ),
    );
  }
}

/// A drop that appends to [day] — its header, and the row under its stops.
class _DayDropZone extends StatelessWidget {
  const _DayDropZone({
    required this.day,
    required this.insertAt,
    required this.onMoveStop,
    required this.child,
  });

  final _PlanDay day;
  final int insertAt;
  final void Function(_StopDrag drag, _PlanDay toDay, int insertAt) onMoveStop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DragTarget<_StopDrag>(
      onAcceptWithDetails: (details) => onMoveStop(details.data, day, insertAt),
      builder: (context, candidates, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: candidates.isEmpty
              ? Colors.transparent
              : AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      ),
    );
  }
}

class _DropLine extends StatelessWidget {
  const _DropLine();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: 3,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day});

  final _PlanDay day;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.calendar_today_outlined,
            size: 14, color: primaryColor),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            day.dateLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: primaryColor,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

/// A stop: drag handle, numbered thumbnail, time, name, note, cost, and the
/// delete and edit buttons.
class _StopCard extends StatelessWidget {
  const _StopCard({
    required this.stop,
    required this.position,
    required this.onEdit,
    required this.onDelete,
    this.drag,
    this.onDragAt,
  });

  final Activity stop;
  final int position;

  /// Set on the plan's own cards, which can be dragged within and between
  /// days; null where the card is only shown.
  final _StopDrag? drag;
  final ValueChanged<Offset?>? onDragAt;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Edit and delete, behind one button so the card stays quiet. The sheet
  /// closes before either runs — delete asks again in its own dialog.
  void _openMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          top: false,
          child: Column(
            key: stopMenuSheetKey,
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined,
                    color: AppColors.brandOrange),
                title: const Text(
                  'แก้ไข',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () => run(onEdit),
              ),
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Color(0xFFE4574C)),
                title: const Text(
                  'ลบ',
                  style: TextStyle(
                    color: Color(0xFFE4574C),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onTap: () => run(onDelete),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAF9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            // Press and hold, not a plain drag: the page's own scroll view
            // wins an immediate one, and the row never leaves the ground.
            message: 'กดค้างแล้วลากเพื่อจัดเรียง หรือย้ายไปวันอื่น',
            child: drag == null
                ? const _Handle()
                : LongPressDraggable<_StopDrag>(
                    data: drag,
                    hapticFeedbackOnStart: true,
                    feedback: _DragGhost(stop: stop, position: position),
                    childWhenDragging: const Opacity(
                      opacity: 0.3,
                      child: _Handle(),
                    ),
                    onDragUpdate: (details) =>
                        onDragAt?.call(details.globalPosition),
                    onDragEnd: (_) => onDragAt?.call(null),
                    onDraggableCanceled: (_, __) => onDragAt?.call(null),
                    child: const _Handle(),
                  ),
          ),
          _StopThumbnail(stop: stop, position: position),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stop.time != null)
                  Text(
                    clockLabel(stop.time!),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  stop.title,
                  // The design's names all fit one line; real ones like
                  // "Mercure Danang French Village" do not.
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if ((stop.notes ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    stop.notes!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                const Divider(height: 1, color: _cardEdge),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // On a 320pt phone the text column is ~110pt wide, which
                    // the chip and the menu button overflow — let the chip give.
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _CostChip(amount: stop.cost),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SquareIconButton(
                      icon: Icons.more_horiz,
                      color: AppColors.muted,
                      tooltip: 'ตัวเลือกสถานที่',
                      onTap: () => _openMenu(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 18, right: 6),
      child: Icon(Icons.drag_handle, size: 17, color: AppColors.muted),
    );
  }
}

/// What follows the finger: the stop's number and name, lifted.
class _DragGhost extends StatelessWidget {
  const _DragGhost({required this.stop, required this.position});

  final Activity stop;
  final int position;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 260,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.primary, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.foreground,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$position',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                stop.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.foreground,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The stops' own uploaded photos, by activity id, for every thumbnail below.
class _StopPhotos extends InheritedWidget {
  const _StopPhotos({
    required this.photos,
    required this.galleries,
    required super.child,
  });

  final Map<String, String> photos;

  /// Every photo each stop has at full size, newest first — what its
  /// thumbnail opens, and how many the count on it says.
  final Map<String, List<String>> galleries;

  static _StopPhotos? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StopPhotos>();

  static Map<String, String> of(BuildContext context) =>
      _of(context)?.photos ?? const <String, String>{};

  static List<String> galleryOf(BuildContext context, String stopId) =>
      _of(context)?.galleries[stopId] ?? const <String>[];

  @override
  bool updateShouldNotify(_StopPhotos oldWidget) =>
      photos != oldWidget.photos || galleries != oldWidget.galleries;
}

class _StopThumbnail extends StatelessWidget {
  const _StopThumbnail({
    required this.stop,
    required this.position,
    this.size = 58,
    this.badgeColor = AppColors.foreground,
  });

  final Activity stop;
  final int position;
  final double size;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    // A photo the traveller added to the stop beats the place's stock one.
    final image = _StopPhotos.of(context)[stop.id] ?? stop.location?.imageUrl;
    final gallery = _StopPhotos.galleryOf(context, stop.id);
    final count = gallery.length;
    // Full screen shows every photo the stop has; with none of its own, the
    // place's photo on its own.
    final fullSize = gallery.isNotEmpty
        ? gallery
        : [if (image != null && image.isNotEmpty) image];
    return GestureDetector(
      key: ValueKey('stop-thumbnail-${stop.id}'),
      onTap: fullSize.isEmpty
          ? null
          : () => showFullImages(context, urls: fullSize),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: image == null || image.isEmpty
                    ? ColoredBox(
                        color: _panel,
                        child: Icon(
                          categoryIcon(stop.category),
                          size: 22,
                          color: AppColors.muted,
                        ),
                      )
                    : CoverImage(source: image, fit: BoxFit.cover),
              ),
            ),
            // More than one photo: say how many, so the rest are not a secret.
            if (count > 1)
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  key: ValueKey('stop-photo-count-${stop.id}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.photo_library_outlined,
                          size: 9, color: Colors.white),
                      const SizedBox(width: 2),
                      Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              top: -4,
              left: -4,
              child: Container(
                width: 21,
                height: 21,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  '$position',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CostChip extends StatelessWidget {
  const _CostChip({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: _cardEdge),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.monetization_on_outlined,
              size: 13, color: AppColors.muted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              amount.asBaht,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.55)),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}

/// The leg arriving at [stop], on the dotted rail the design runs between
/// cards.
/// A leg with nothing to show: the traveller described none, the server
/// measured none, and there is no legacy note either.
bool _isBlankLeg(Activity stop, TravelSegment? segment) =>
    stop.travelFromPrevious == null &&
    segment == null &&
    (stop.travelNote ?? '').trim().isEmpty;

class _LegRow extends StatelessWidget {
  const _LegRow({
    required this.from,
    required this.stop,
    required this.segment,
    required this.onTap,
    required this.onRetry,
    required this.retrying,
    required this.onRecommend,
    required this.recommendingId,
  });

  /// The stop the leg leaves from — needed to tell why routing failed.
  final Activity from;
  final Activity stop;
  final VoidCallback onTap;
  final VoidCallback onRetry;
  final bool retrying;
  final ValueChanged<TravelSegment> onRecommend;
  final String? recommendingId;

  /// The server's measurement of the same leg, or null when there is none.
  final TravelSegment? segment;

  @override
  Widget build(BuildContext context) {
    final leg = stop.travelFromPrevious;
    // Numbers the traveller typed stand in for the route, so a failure under
    // them is nothing to report.
    final typedOwn = leg?.durationMin != null || leg?.distanceKm != null;
    final failed = (segment?.hasFailed ?? false) && !typedOwn;
    // A stop without coordinates can never be routed — retrying would only
    // fail again, so point at the fix instead.
    // The server says why a leg failed; an older one did not, and then the
    // stops' own coordinates are the best guess.
    final reason = segment?.failureReason;
    final unroutable = failed &&
        (segment!.lacksCoordinates ||
            (reason == null &&
                !((from.location?.hasCoordinates ?? false) &&
                    (stop.location?.hasCoordinates ?? false))));

    // The provider found no route in this mode — retrying cannot help, and
    // the server's retry skips these. An older server never said so, but a
    // mode the traveller picked has no fallback, so its failure meant the same.
    final noRoute = failed &&
        !unroutable &&
        (segment!.hasNoRoute ||
            (reason == null &&
                segment!.travelModeSource == TravelModeSource.user));
    // The traveller's own pick: the server's recommendation, which falls back
    // through the modes, is the way out. A recommended leg with no route has
    // already been through every mode it would try.
    final noRouteInMode = noRoute && !segment!.isRecommended;
    // The "แนะนำ" mark belongs to the server's mode, so only when the label
    // is the server's and not the traveller's own description of the leg.
    final recommended = !failed &&
        segment != null &&
        segment!.isCalculated &&
        segment!.isRecommended &&
        leg?.type == null &&
        (leg?.customType?.isEmpty ?? true);

    final String label;
    final IconData icon;
    final Color tone;
    if (unroutable) {
      label = 'เพิ่มตำแหน่งเพื่อคำนวณระยะทาง';
      icon = Icons.wrong_location_outlined;
      tone = AppColors.muted;
    } else if (noRouteInMode) {
      label = 'ไม่พบเส้นทาง${travelModeLabels[segment!.travelMode]}';
      icon = travelModeIcon(segment!.travelMode);
      tone = _legFailed;
    } else if (noRoute) {
      label = 'ไม่พบเส้นทางระหว่างสองจุดนี้';
      icon = Icons.wrong_location_outlined;
      tone = _legFailed;
    } else if (failed) {
      label = 'คำนวณระยะทางไม่สำเร็จ';
      icon = Icons.sync_problem;
      tone = _legFailed;
    } else {
      label = legLabel(stop, segment);
      icon = legIcon(stop, segment);
      tone = primaryColor;
    }

    return _RailRow(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: failed && !unroutable
                  ? _legFailed.withValues(alpha: 0.35)
                  : _cardEdge,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F1EE),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 15, color: tone),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: failed ? tone : AppColors.foreground,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (recommended) ...[
                const SizedBox(width: 8),
                const _RecommendedMark(),
              ],
              if (noRouteInMode) ...[
                const SizedBox(width: 8),
                _RetryLegButton(
                  buttonKey: recommendLegButtonKey,
                  label: 'ให้ระบบแนะนำ',
                  icon: Icons.auto_awesome,
                  retrying: recommendingId == segment!.id,
                  onTap: () => onRecommend(segment!),
                ),
              ] else if (failed && !unroutable && !noRoute) ...[
                const SizedBox(width: 8),
                _RetryLegButton(retrying: retrying, onTap: onRetry),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "ลองใหม่" on a failed leg; a spinner while the retry is out.
class _RetryLegButton extends StatelessWidget {
  const _RetryLegButton({
    required this.retrying,
    required this.onTap,
    this.buttonKey = retryLegButtonKey,
    this.label = 'ลองใหม่',
    this.icon = Icons.refresh,
  });

  final bool retrying;
  final VoidCallback onTap;
  final Key buttonKey;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: buttonKey,
      onTap: retrying ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: _legFailed.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (retrying)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: _legFailed,
                ),
              )
            else
              Icon(icon, size: 14, color: _legFailed),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: _legFailed,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "✨ แนะนำ" beside a leg whose mode the server picked, so a walk it chose
/// does not read as one the traveller planned.
class _RecommendedMark extends StatelessWidget {
  const _RecommendedMark();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'ระบบแนะนำวิธีเดินทางนี้ แตะเพื่อเปลี่ยน',
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(99),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 12, color: primaryColor),
            SizedBox(width: 3),
            Text(
              'แนะนำ',
              style: TextStyle(
                color: primaryColor,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTravelRow extends StatelessWidget {
  const _AddTravelRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _RailRow(
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: primaryColor.withValues(alpha: 0.45),
            radius: 10,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F7F1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.add, size: 15, color: primaryColor),
                SizedBox(width: 7),
                Text(
                  'เพิ่มการเดินทาง',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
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

/// A row hung off the dotted timeline rail: dashes above, a green node beside
/// the content.
class _RailRow extends StatelessWidget {
  const _RailRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: CustomPaint(painter: const _RailPainter()),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  const _RailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final dots = Paint()
      ..color = primaryColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    // Dashes run from the card above down to the node.
    final nodeY = size.height / 2;
    for (var y = 2.0; y < nodeY - 6; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), dots);
    }
    canvas.drawCircle(
      Offset(x, nodeY),
      4,
      // Not AppColors.primary: that is the app's purple now, and the plan's
      // rail is green in the reference.
      Paint()..color = primaryColor,
    );
    for (var y = nodeY + 6; y < size.height - 2; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), dots);
    }
  }

  @override
  bool shouldRepaint(_RailPainter oldDelegate) => false;
}

class _WhiteRow extends StatelessWidget {
  const _WhiteRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        message,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A dashed rounded rectangle. There is no dashed-border package in the app,
/// and the explore banner is the only place that needs one.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  static const dash = 5.0;
  static const gap = 4.0;

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// One row of the schedule.
class _PlanDay {
  const _PlanDay({
    required this.id,
    required this.number,
    required this.dateLabel,
    this.date,
    this.stops = const <Activity>[],
    this.segments = const <TravelSegment>[],
  });

  /// The itinerary day's own id. Empty on a placeholder day the trip has no
  /// itinerary row for yet — nothing can be added to one of those.
  final String id;

  final int number;

  /// "Sat, 20 Aug", or empty on a trip whose dates are still open.
  final String dateLabel;

  /// The day's own date, for filing an expense under it. Null on a trip
  /// without fixed dates.
  final DateTime? date;

  /// In itinerary order. Empty on a day nobody has filled in yet, which is
  /// the state the design shows for วันที่ 2 and 3.
  final List<Activity> stops;

  /// The server's measured legs, used when the traveller did not describe one
  /// themselves.
  final List<TravelSegment> segments;

  /// The same day with its stops in [ids], for showing a drag before the
  /// server has confirmed it. Ids it does not know are ignored, and stops the
  /// list leaves out keep their place at the end — a stale order must never
  /// drop a stop off the page.
  /// This day with [ids] in that order, taking stops from [pool] so a stop
  /// moving in from another day can be shown here before the reload.
  _PlanDay reordered(List<String> ids, [Map<String, Activity>? pool]) {
    final byId = {for (final stop in stops) stop.id: stop};
    final ordered = <Activity>[
      for (final id in ids)
        if (byId.containsKey(id))
          byId.remove(id)!
        else if (pool != null && pool.containsKey(id))
          pool[id]!,
    ];
    return _PlanDay(
      id: id,
      number: number,
      dateLabel: dateLabel,
      date: date,
      stops: [...ordered, ...stops.where((stop) => byId.containsKey(stop.id))],
      segments: segments,
    );
  }

  /// This day minus any stop another day's local order has claimed.
  _PlanDay without(Set<String> claimed) {
    if (!stops.any((stop) => claimed.contains(stop.id))) return this;
    return _PlanDay(
      id: id,
      number: number,
      dateLabel: dateLabel,
      date: date,
      stops: [
        for (final stop in stops)
          if (!claimed.contains(stop.id)) stop,
      ],
      segments: segments,
    );
  }

  /// Matched by stop id, never by index — a leg that failed to calculate must
  /// not shift the rest onto the wrong gaps.
  TravelSegment? segmentInto(Activity stop) {
    for (final segment in segments) {
      if (segment.toPlaceId == stop.id) return segment;
    }
    return null;
  }
}

/// Everything the page renders, derived once from the API trip.
class _PlanView {
  const _PlanView({
    required this.title,
    required this.destination,
    required this.coverImage,
    required this.dateLine,
    required this.durationLine,
    required this.chips,
    required this.sightCount,
    required this.restaurantCount,
    required this.perDayBudgetLabel,
    required this.days,
    this.anchor,
  });

  /// The plan with any day the traveller has just dragged shown in that
  /// order. Empty map — the usual case — returns this view untouched.
  _PlanView withOrder(Map<String, List<String>> orders) {
    if (orders.isEmpty) return this;
    return _PlanView(
      title: title,
      destination: destination,
      coverImage: coverImage,
      dateLine: dateLine,
      durationLine: durationLine,
      chips: chips,
      sightCount: sightCount,
      restaurantCount: restaurantCount,
      perDayBudgetLabel: perDayBudgetLabel,
      anchor: anchor,
      days: () {
        // A move between days lists the stop under its new day before the
        // server has it there, so look stops up across the whole plan, and
        // drop one from any day that another day's order has claimed.
        final pool = {
          for (final day in days)
            for (final stop in day.stops) stop.id: stop,
        };
        final claimed = <String>{
          for (final entry in orders.entries) ...entry.value,
        };
        return [
          for (final day in days)
            if (day.id.isNotEmpty && orders[day.id] != null)
              day.reordered(orders[day.id]!, pool)
            else
              day.without(claimed),
        ];
      }(),
    );
  }

  factory _PlanView.of(ApiTrip trip) {
    final schedule = trip.schedule;
    final start = schedule.startDate;
    final end = schedule.endDate;

    // The server derives the duration from the dates whenever it has both, so
    // the stored figures are only trusted on a trip that has none.
    final dayCount = schedule.durationDays ??
        (start != null && end != null ? end.difference(start).inDays + 1 : 0);
    final nightCount =
        schedule.durationNights ?? (dayCount > 0 ? dayCount - 1 : 0);

    var sights = 0;
    var restaurants = 0;
    for (final day in trip.days) {
      for (final activity in day.activities) {
        switch (activity.category) {
          case ActivityCategory.food:
            restaurants++;
          case ActivityCategory.transport:
          case ActivityCategory.hotel:
            // A journey is not a place, and a hotel is counted as ที่พัก.
            break;
          default:
            // Everything else is somewhere the traveller is going, including
            // a stop added by hand with no category picked — the form leaves
            // that field empty, and a plan that gained a place must not go on
            // reading "0 ที่เที่ยว".
            sights++;
        }
      }
    }

    // The hero shows a daily figure; the trip stores a whole-trip total.
    final total = trip.budgetLimit ?? trip.totalBudget;
    final perDay = dayCount > 0 ? total / dayCount : total;

    return _PlanView(
      title: trip.title.trim().isEmpty ? trip.destination : trip.title,
      destination: trip.destination,
      coverImage: trip.coverImage?.urls.large,
      dateLine: start == null || end == null
          ? 'ยังไม่ระบุวันที่'
          : '${slashDate(start)} - ${slashDate(end)}',
      durationLine: dayCount > 0 ? '$dayCount วัน $nightCount คืน' : '',
      chips: _chipsOf(trip.brief),
      sightCount: sights,
      restaurantCount: restaurants,
      perDayBudgetLabel: perDay > 0 ? perDay.asBaht : '—',
      days: _daysOf(trip, dayCount, start),
      anchor: _anchorOf(trip),
    );
  }

  final String title;

  /// The free text the trip was created with — what the anchor is resolved
  /// from when the trip has no place attached.
  final String destination;

  /// The cover the trip has set. Null when it has none, and the hero falls
  /// back to a stop's photo — see [_coverCandidates].
  final String? coverImage;
  final String dateLine;
  final String durationLine;
  final List<String> chips;
  final int sightCount;
  final int restaurantCount;
  final String perDayBudgetLabel;
  final List<_PlanDay> days;

  /// Where to centre place suggestions. The destination is the right anchor,
  /// but it is often null on a hand-built trip, so an existing stop stands in.
  final ({double latitude, double longitude})? anchor;

  /// Pace first, then how they get around, then the styles — the order the
  /// design reads them in.
  static List<String> _chipsOf(TripPlanBrief? brief) {
    if (brief == null) return const <String>[];
    return <String>[
      if (brief.intensity != null) intensityLabels[brief.intensity!]!,
      ...brief.transport.map(transportLabel).whereType<String>(),
      ...brief.customTransport,
      ...brief.styles.map(styleLabel).whereType<String>(),
      ...brief.customStyles,
      ...brief.constraints.map(constraintLabel).whereType<String>(),
      ...brief.customConstraints,
    ];
  }

  /// The destination's coordinates, else the first stop that has any. Null
  /// when the trip has neither, which is the one case suggestions cannot run.
  static ({double latitude, double longitude})? _anchorOf(ApiTrip trip) {
    final destination = trip.destinationPlace;
    if (destination?.latitude != null && destination?.longitude != null) {
      return (
        latitude: destination!.latitude!,
        longitude: destination.longitude!,
      );
    }
    for (final day in trip.days) {
      for (final stop in day.activities) {
        final location = stop.location;
        if (location != null && location.hasCoordinates) {
          return (
            latitude: location.latitude!,
            longitude: location.longitude!,
          );
        }
      }
    }
    return null;
  }

  /// The itinerary's own days, or a placeholder row per day so a plan that has
  /// not been filled in yet still shows somewhere to add the first stop.
  /// Every day the trip claims, whether or not the itinerary has a row for it
  /// yet.
  ///
  /// The two have to be merged rather than chosen between: a day row is only
  /// created when something is added to that day, so a four-day trip with one
  /// filled day would otherwise show a single day and leave the rest
  /// unreachable. A placeholder carries no id, which is the signal to create
  /// the row before adding to it.
  static List<_PlanDay> _daysOf(ApiTrip trip, int dayCount, DateTime? start) {
    final rows = <int, ItineraryDay>{
      for (final day in trip.days) day.dayNumber: day,
    };
    final highest = rows.keys.fold<int>(0, (a, b) => a > b ? a : b);
    final total = dayCount > highest ? dayCount : highest;

    return [
      for (var number = 1; number <= total; number++)
        if (rows[number] case final day?)
          _PlanDay(
            id: day.id,
            number: number,
            dateLabel: weekdayDate(
              day.date ?? start?.add(Duration(days: number - 1)),
            ),
            date: day.date ?? start?.add(Duration(days: number - 1)),
            stops: [...day.activities]
              ..sort((a, b) => a.order.compareTo(b.order)),
            segments: day.travelSegments,
          )
        else
          _PlanDay(
            id: '',
            number: number,
            dateLabel: weekdayDate(start?.add(Duration(days: number - 1))),
            date: start?.add(Duration(days: number - 1)),
          ),
    ];
  }
}

/// วันที่ 1 / 2 / 3 and "+ เพิ่มวัน", scrolling sideways once a trip is long.
class _DaySelector extends StatelessWidget {
  const _DaySelector({
    required this.days,
    required this.selectedIndex,
    required this.onSelect,
    required this.onAddDay,
    this.wrapChip,
  });

  final List<_PlanDay> days;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddDay;

  /// Lets จัดแผน make each day's chip a drop target.
  final Widget Function(int index, Widget chip)? wrapChip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF5EC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < days.length; i++) ...[
              _wrap(
                i,
                _DayChip(
                  label: 'วันที่ ${days[i].number}',
                  selected: i == selectedIndex,
                  onTap: () => onSelect(i),
                ),
              ),
              const SizedBox(width: 4),
            ],
            _DayChip(
              label: 'เพิ่มวัน',
              selected: false,
              filled: true,
              icon: Icons.add,
              onTap: onAddDay,
            ),
          ],
        ),
      ),
    );
  }
}

extension on _DaySelector {
  Widget _wrap(int index, Widget chip) =>
      wrapChip == null ? chip : wrapChip!(index, chip);
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.filled = false,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// "+ เพิ่มวัน" is white like the selected chip without being a selection.
  final bool filled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final onWhite = selected || filled;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onWhite ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: AppColors.foreground),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: onWhite ? AppColors.foreground : AppColors.muted,
                fontSize: 14,
                fontWeight: onWhite ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ทริปของฉัน's "+ เพิ่มกิจกรรม", under the selected day's stops.
class _AddActivityButton extends StatelessWidget {
  const _AddActivityButton({required this.dayNumber, required this.onTap});

  final int? dayNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label =
        dayNumber == null ? 'เพิ่มกิจกรรม' : 'เพิ่มกิจกรรมในวันที่ $dayNumber';
    return Semantics(
      button: true,
      child: GestureDetector(
        key: addActivityButtonKey,
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: AppColors.brandOrange.withValues(alpha: 0.7),
            radius: 14,
          ),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5EC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 18, color: AppColors.brandOrange),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.brandOrange,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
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

/// A stop as ทริปของฉัน shows it: a bigger thumbnail, the time in orange, the
/// leg and cost as chips, and the note in full underneath.
class _MyTripStopCard extends StatefulWidget {
  const _MyTripStopCard({
    required this.stop,
    required this.position,
    required this.onNavigate,
  });

  final Activity stop;
  final int position;

  /// "นำทาง", which only shows once the card is open.
  final VoidCallback onNavigate;

  @override
  State<_MyTripStopCard> createState() => _MyTripStopCardState();
}

class _MyTripStopCardState extends State<_MyTripStopCard> {
  /// Cards start closed: the day reads as a list of stops, and the writing
  /// opens one at a time.
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final stop = widget.stop;
    final position = widget.position;
    final note = stop.notes ?? '';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StopThumbnail(
                stop: stop,
                position: position,
                size: 80,
                badgeColor: primaryColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stop.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.foreground,
                        fontSize: 17,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (stop.time != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        clockLabel(stop.time!),
                        style: const TextStyle(
                          color: AppColors.brandOrange,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _InfoChip(
                      icon: Icons.monetization_on_outlined,
                      label: stop.cost.asBaht,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              note,
              // Closed, the note is a taste of what is there; open, it is the
              // whole thing, which is what the expander is for.
              maxLines: _open ? null : 2,
              overflow: _open ? TextOverflow.clip : TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 13,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (_open) ...[
            const SizedBox(height: 12),
            _NavigateButton(onTap: widget.onNavigate),
          ],
          const SizedBox(height: 10),
          _DetailsToggle(
            open: _open,
            onTap: () => setState(() => _open = !_open),
          ),
        ],
      ),
    );
  }
}

/// The leg into a stop on ทริปของฉัน: a chip on a dashed rail between two
/// cards, or just the gap when nothing is known about it.
class _MyTripLeg extends StatelessWidget {
  const _MyTripLeg({required this.stop, required this.segment});

  final Activity stop;
  final TravelSegment? segment;

  @override
  Widget build(BuildContext context) {
    final known = legParts(stop, segment, withDistance: false, withCost: false)
        .isNotEmpty;
    if (!known) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.only(left: 52),
      child: Row(
        children: [
          CustomPaint(
            size: const Size(2, 44),
            painter: _DottedRailPainter(),
          ),
          const SizedBox(width: 60),
          _InfoChip(
            icon: legIcon(stop, segment),
            label: legShortLabel(stop, segment),
          ),
        ],
      ),
    );
  }
}

class _DottedRailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.chipBorder
      ..strokeWidth = 2;
    for (var y = 0.0; y < size.height; y += 7) {
      canvas.drawLine(
          Offset(1, y), Offset(1, math.min(y + 3.5, size.height)), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "นำทาง" — the one action the open card offers.
class _NavigateButton extends StatelessWidget {
  const _NavigateButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.near_me_outlined, size: 19),
        label: const Text(
          'นำทาง',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandOrange,
          foregroundColor: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

/// "รายละเอียด" when the card is closed, "ย่อรายละเอียด" when it is open.
class _DetailsToggle extends StatelessWidget {
  const _DetailsToggle({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.foreground,
          side: const BorderSide(color: AppColors.line),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              open ? 'ย่อรายละเอียด' : 'รายละเอียด',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 6),
            Icon(open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: 20, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F4F2),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.muted),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// True when the [stops] that have a time are not in clock order. Stops
/// without one sit anywhere. `HH:mm` compares as text.
bool timesOutOfOrder(List<Activity> stops) {
  String? last;
  for (final stop in stops) {
    final time = stop.time;
    if (time == null) continue;
    if (last != null && time.compareTo(last) < 0) return true;
    last = time;
  }
  return false;
}

/// The day's own times, sorted, handed out down [stops] in their order —
/// only to stops that have a time. Returns the stops whose time changes.
Map<String, String> retimeInOrder(List<Activity> stops) {
  final timed = [
    for (final stop in stops)
      if (stop.time != null) stop
  ];
  final sorted = [for (final stop in timed) stop.time!]..sort();
  return {
    for (var i = 0; i < timed.length; i++)
      if (timed[i].time != sorted[i]) timed[i].id: sorted[i],
  };
}

class _TimeOrderConflict {
  const _TimeOrderConflict({
    required this.dayId,
    required this.movedId,
    required this.undo,
  });

  final String dayId;

  /// The stop that was moved — แก้ไขเอง opens it.
  final String movedId;

  /// Puts the move back.
  final Future<void> Function(PlunoApi api) undo;
}

/// The notice's box, for tests to find.
const timeOrderNoticeKey = Key('time-order-notice');

/// The inline warning after a move: no modal, so the drag is not
/// interrupted. Fix the times, fix one by hand, take the move back, or close
/// it and keep the order as it is.
class _TimeOrderNotice extends StatelessWidget {
  const _TimeOrderNotice({
    required this.dayNumber,
    required this.busy,
    required this.onAutoFix,
    required this.onEdit,
    required this.onUndo,
    required this.onDismiss,
  });

  final int dayNumber;
  final bool busy;
  final VoidCallback onAutoFix;
  final VoidCallback? onEdit;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  static const _amber = Color(0xFFB26A00);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: timeOrderNoticeKey,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF5D9A6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.schedule, size: 18, color: _amber),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'เวลาในวันที่ $dayNumber ไม่เรียงตามลำดับ',
                      style: const TextStyle(
                        color: AppColors.foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'ปรับเวลาให้เรียงตามลำดับใหม่ หรือคงไว้ถ้าตั้งใจ',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'คงลำดับนี้ไว้',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : onDismiss,
                icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                onPressed: busy ? null : onAutoFix,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brandOrange,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: busy
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'ปรับเวลาอัตโนมัติ',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
              if (onEdit != null)
                TextButton(
                  onPressed: busy ? null : onEdit,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.foreground,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text(
                    'แก้ไขเอง',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              TextButton(
                onPressed: busy ? null : onUndo,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.muted,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text(
                  'เลิกทำ',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
