import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/pluno_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_bottom_nav.dart';
import '../../../shared/widgets/app_frame.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../../safety/presentation/safety_actions.dart';
import '../../trips/presentation/providers/trip_like_providers.dart';
import '../../trips/presentation/trip_like_action.dart';
import 'providers/home_feed_providers.dart';
import '../../paigun/presentation/providers/paigun_providers.dart';
import 'widgets/creator_card.dart';
import 'widgets/destination_card.dart';
import 'widgets/home_assistant_fab.dart';
import 'widgets/home_filter_bar.dart';
import 'widgets/home_hero.dart';
import 'widgets/pun_guide_grid.dart';
import 'widgets/pun_guide_tabs.dart';
import '../../create_post/presentation/start_punguide_post.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.activeRoute = AppRoute.home});

  final AppRoute activeRoute;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Which face of the ปันไกด์ยอดนิยม wall is up.
  ///
  /// This is now Home's only filter. The category chips that used to stand
  /// a single section up are gone with the redesign: the rails are always
  /// on, and the one control under the hero cuts the wall by trip type.
  /// The tab that is up, read from [homeTabProvider] so the two rails above
  /// the wall are cut by the same answer. Kept as a getter rather than a
  /// field: nothing here owns it any more.
  PunGuideTab get _tab => ref.watch(homeTabProvider);

  /// Gap between the hero and the tab row inside the list.
  static const _filterGap = 5.0;

  /// The run above a section heading, and the one under it. A heading belongs
  /// to what follows it, so the air above is the larger of the two.
  static const _sectionGap = 10.0;
  static const _headingGap = 8.0;

  final _scroll = ScrollController();
  final _heroKey = GlobalKey();

  /// Scroll offset past which the in-list filter bar would slide under the
  /// status bar. Null until the hero has been measured.
  double? _pinAfter;
  bool _pinned = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The hero grows with the status-bar inset and the text scale, so the
    // threshold is re-measured rather than hardcoded.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHero());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _measureHero() {
    if (!mounted) return;
    final box = _heroKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    final topInset = MediaQuery.paddingOf(context).top;
    final next = box.size.height + _filterGap - topInset;
    if (next == _pinAfter) return;

    _pinAfter = next;
    _onScroll();
  }

  void _onScroll() {
    final pinAfter = _pinAfter;
    if (pinAfter == null || !_scroll.hasClients) return;

    final pinned = _scroll.offset >= pinAfter;
    if (pinned != _pinned) setState(() => _pinned = pinned);
  }

  @override
  Widget build(BuildContext context) {
    // Three requests, one `category`: the wall and the two rails above it
    // are cut by the same tab server-side, so they cannot describe
    // different feeds.
    final feed = ref.watch(homeTabWallProvider);
    final destinations = ref.watch(homeDestinationsProvider).valueOrNull ??
        const <PopularDestination>[];
    final creators =
        ref.watch(homeCreatorsProvider).valueOrNull ?? const <TopCreator>[];
    // The same origin the ไปกัน board measures from, so the address under
    // Home's greeting and the one over that board can never disagree.
    final origin = ref.watch(paigunOriginProvider);
    return AppFrame(
      background: AppColors.screen,
      child: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.loading,
            onRefresh: _refresh,
            child: ListView(
              controller: _scroll,
              // The ปันไกด์ band runs to the foot of the list, so it owns the
              // room the nav bar needs rather than leaving white under it.
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                HomeHero(
                  key: _heroKey,
                  address: origin.address,
                  onLocation: () =>
                      context.goNamed(AppRoute.locationPicker.name),
                  onSearch: _openSearch,
                  onNotifications: _openNotifications,
                ),
                const SizedBox(height: _filterGap),
                _filterBar(),
                if (destinations.isNotEmpty) ...[
                  const SizedBox(height: _sectionGap),
                  HomeSectionHeader(
                    title: 'จุดหมายยอดนิยม',
                    onSeeAll: _openSearch,
                  ),
                  const SizedBox(height: _headingGap),
                  SizedBox(
                    height: DestinationCard.height,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: DestinationCard.gap,
                      ),
                      itemCount: destinations.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: DestinationCard.gap),
                      itemBuilder: (context, index) => DestinationCard(
                        destination: destinations[index],
                        onTap: () =>
                            _openSearch(destinations[index].destination),
                      ),
                    ),
                  ),
                ],
                if (creators.isNotEmpty) ...[
                  const SizedBox(height: _sectionGap),
                  HomeSectionHeader(
                    // Only the Ai ทริป cut is made of AI creators; calling
                    // the rail that under the other tabs would put the mark
                    // on people who never used it.
                    title: _tab == PunGuideTab.aiPlanTrip
                        ? 'Ai ครีเอเตอร์'
                        : 'ครีเอเตอร์ยอดนิยม',
                    onSeeAll: _openSearch,
                  ),
                  const SizedBox(height: _headingGap),
                  SizedBox(
                    height: CreatorCard.height,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: DestinationCard.gap,
                      ),
                      itemCount: creators.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: DestinationCard.gap),
                      itemBuilder: (context, index) => CreatorCard(
                        creator: creators[index],
                        onTap: () => context.pushNamed(
                          AppRoute.userProfile.name,
                          params: {'userId': creators[index].userId},
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: _sectionGap),
                // No ดูทั้งหมด on this one: the wall below already is
                // everything, and the tabs over it are how it gets narrowed.
                const SizedBox(height: 15),
                const HomeSectionHeader(title: 'ปันไกด์ยอดนิยมทั้งหมด'),
                const SizedBox(height: 5),
                // The wall sits on a band a hair off white, so it reads as
                // one block under the heading rather than loose cards.
                Container(
                  color: AppColors.homeSectionBand,
                  padding: EdgeInsets.only(
                    top: 12,
                    bottom: AppBottomNav.heightOf(context) + 16,
                  ),
                  child: feed.when(
                    data: _buildPunGuideGrid,
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => _ErrorState(
                      error: error,
                      onRetry: _refresh,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Once the in-list bar has scrolled under the status bar, this copy
          // takes over. An overlay rather than a pinned sliver because the
          // hero deliberately bleeds under the status bar: a pinned sliver
          // would park the chips beneath the clock, while this one reserves
          // the inset for itself.
          if (_pinned)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.screen,
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: Padding(
                  padding: EdgeInsets.only(
                    top: MediaQuery.paddingOf(context).top + 6,
                    bottom: 6,
                  ),
                  child: _filterBar(),
                ),
              ),
            ),
          Positioned(
            right: 16,
            bottom: HomeAssistantFab.bottomOffsetOf(context),
            child: HomeAssistantFab(onTap: _openAssistant),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AppBottomNav(
              active: widget.activeRoute,
              onTap: (route) => context.goNamed(route.name),
              onCreate: () => context.goNamed(AppRoute.createTrip.name),
              onPunGuide: () => startPunGuidePost(context, ref),
            ),
          ),
        ],
      ),
    );
  }

  /// There is no notifications screen yet, and no endpoint behind one. The
  /// bell is in the design, so it is on the header — saying plainly that it
  /// has nothing to show beats a button that swallows the tap.
  void _openNotifications() => _showMessage('ยังไม่มีการแจ้งเตือน');

  /// Pushed, not swapped: the conversation is a detour off the feed, and
  /// backing out of it should land where the traveller left.
  void _openAssistant() => context.pushNamed(AppRoute.aiChat.name);

  /// One definition, rendered twice: in the list, and pinned on top of it.
  Widget _filterBar() {
    return PunGuideTabs(
      active: _tab,
      onSelected: (tab) => ref.read(homeTabProvider.notifier).state = tab,
    );
  }

  /// Pull-to-refresh, and the wall's own retry.
  ///
  /// All three of the page's requests, not just the wall: they are one view
  /// of one tab, and refreshing a third of it would leave the rails stating
  /// yesterday's ranking over today's cards. The shared feed goes too —
  /// search and the destination picker read it, and a pull on Home is the
  /// only thing that refetches it.
  Future<void> _refresh() async {
    final category = ref.read(homeCategoryProvider);
    ref
      ..invalidate(homeWallProvider(category))
      ..invalidate(popularDestinationsProvider(category))
      ..invalidate(topCreatorsProvider(category));
    await Future.wait(<Future<void>>[
      ref.read(homeWallProvider(category).future).then((_) {}),
      ref.read(homeFeedProvider.notifier).refresh(),
    ]);
  }

  /// Opens search, optionally seeded with a destination the traveller tapped.
  void _openSearch([String? query]) {
    context.goNamed(
      AppRoute.search.name,
      queryParams: query == null ? const {} : {'q': query},
    );
  }

  Widget _buildPunGuideGrid(List<TripListItem> items) {
    if (items.isEmpty) {
      // The server already applied the tab, so an empty answer under
      // ทั้งหมด is an empty app and an empty answer anywhere else is a
      // filter result. Saying "ปันไกด์ทริปแรก" for the second would be
      // wrong twice over.
      return _tab == PunGuideTab.all
          ? const _EmptyState(
              title: 'ยังไม่มีทริป',
              subtitle: 'เริ่มปันไกด์ทริปแรกของคุณได้เลย',
            )
          : _EmptyState(
              title: 'ยังไม่มี${_tab.label}',
              subtitle: 'ลองดูแท็บอื่น หรือกลับมาใหม่ภายหลัง',
            );
    }

    // The badge and the bookmark the ไปกัน board puts on a card, over Home's
    // own unfiltered rows. Not the distance: Home is the general feed, so no
    // `distanceLabelOf` goes in and no card here wears the chip.
    final decorated = {
      for (final row
          in ref.watch(homeBoardRowsProvider).valueOrNull ?? const [])
        row.trip.id: row,
    };
    // Hearts flipped anywhere in the app, so a card tapped on ไปกัน or on the
    // trip's own page comes back here already filled.
    final liked = ref.watch(tripLikedProvider);

    return PunGuideGrid(
      trips: items,
      featuredOf: (trip) => decorated[trip.id]?.featured ?? false,
      savedOf: (trip) => decorated[trip.id]?.isSaved,
      likedOf: (trip) => likedNow(liked, trip),
      onOpen: (trip) => context.goNamed(
        AppRoute.tripDetail.name,
        params: {'tripId': trip.id},
      ),
      onSave: _toggleSaved,
      onLike: (trip) => toggleTripLike(context, ref, trip),
      moreOf: tripMoreOf(context, ref),
    );
  }

  Future<void> _toggleSaved(TripListItem trip) async {
    // Saving is the one thing on this screen that needs an account; the feed
    // itself reads fine anonymously.
    if (!ref.read(isSignedInProvider)) {
      _promptSignIn();
      return;
    }

    try {
      await ref.read(homeFeedProvider.notifier).toggleSaved(trip.id);
    } on ApiException catch (failure) {
      if (!mounted) return;
      if (failure.isUnauthorized) {
        _promptSignIn();
        return;
      }
      _showMessage(
        failure.isNetworkFailure
            ? 'เชื่อมต่อไม่ได้ ลองใหม่อีกครั้ง'
            : 'บันทึกทริปไม่สำเร็จ: ${failure.message}',
      );
    }
  }

  void _promptSignIn() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('เข้าสู่ระบบก่อนเพื่อบันทึกทริป'),
        action: SnackBarAction(
          label: 'เข้าสู่ระบบ',
          onPressed: () => context.goNamed(AppRoute.login.name),
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Text('🗺️', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failure = error is ApiException ? error as ApiException : null;
    final message = failure == null
        ? 'โหลดทริปไม่สำเร็จ'
        : failure.isNetworkFailure
            ? 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้'
            : 'โหลดทริปไม่สำเร็จ (${failure.statusCode})';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          const Icon(Icons.cloud_off, size: 34, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            failure?.message ?? error.toString(),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onRetry, child: const Text('ลองใหม่')),
        ],
      ),
    );
  }
}
