import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/pluno_api.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_bottom_nav.dart';
import '../../../shared/widgets/app_frame.dart';
import '../../../shared/widgets/create_sheet.dart';
import '../../create_post/presentation/start_punguide_post.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../../safety/presentation/safety_actions.dart';
import '../../trips/presentation/providers/trip_like_providers.dart';
import '../../trips/presentation/trip_like_action.dart';
import 'providers/home_feed_providers.dart';
import 'widgets/destination_card.dart';
import 'widgets/home_assistant_fab.dart';
import 'widgets/home_filter_bar.dart';
import 'widgets/home_hero.dart';
import 'widgets/pun_guide_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.activeRoute = AppRoute.home});

  final AppRoute activeRoute;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _categoryIndex = 0;

  /// The category row, in the order the reference prints it. The first three
  /// pick which *sections* are on screen; the last two narrow the wall to one
  /// kind of trip, the way the ไปกัน chips do.
  static const _categories = <String>[
    'All',
    'Top Destination',
    'Top PunGuide',
    'คู่มือ',
    'แผนทริป',
  ];

  /// What the chip in force narrows the wall to, or null when it narrows
  /// nothing.
  TripType? get _typeFilter => switch (_categoryIndex) {
        3 => TripType.content,
        4 => TripType.planTrip,
        _ => null,
      };

  static const _heroImage = 'assets/images/home_hero.jpg';

  /// Gap between the hero and the filter bar inside the list.
  static const _filterGap = 18.0;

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
    final feed = ref.watch(visibleHomeFeedProvider);
    final destinations = ref.watch(topDestinationsProvider);
    final session = ref.watch(authSessionProvider);
    // The destination rail is the answer to "where", so it stands down as
    // soon as a chip asks something else of the wall.
    final showDestinations = _categoryIndex == 0 || _categoryIndex == 1;
    final showPunGuide = _categoryIndex != 1;

    return AppFrame(
      background: AppColors.screen,
      child: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.loading,
            onRefresh: () => ref.read(homeFeedProvider.notifier).refresh(),
            child: ListView(
              controller: _scroll,
              padding:
                  EdgeInsets.only(bottom: AppBottomNav.heightOf(context) + 16),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                HomeHero(
                  key: _heroKey,
                  coverImage: _heroImage,
                  avatarImage: session?.avatarImage,
                  onProfile: () => context.goNamed(AppRoute.profile.name),
                  onPaigun: () => context.goNamed(AppRoute.paigun.name),
                  onPunGuide: _openCreate,
                ),
                const SizedBox(height: _filterGap),
                _filterBar(),
                if (showDestinations && destinations.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  HomeSectionHeader(
                    title: 'Top Destination',
                    onSeeAll: _openSearch,
                  ),
                  const SizedBox(height: 12),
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
                        onTap: () => _openSearch(destinations[index].name),
                      ),
                    ),
                  ),
                ],
                if (showPunGuide) ...[
                  const SizedBox(height: 24),
                  HomeSectionHeader(
                    // The wall is headed by whatever the chip asked for, so
                    // the two never contradict each other: a wall narrowed to
                    // guides is not "Top PunGuide".
                    title: _typeFilter == null
                        ? 'Top PunGuide'
                        : _categories[_categoryIndex],
                    onSeeAll: _openSearch,
                  ),
                  const SizedBox(height: 12),
                  feed.when(
                    data: _buildPunGuideGrid,
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => _ErrorState(
                      error: error,
                      onRetry: () =>
                          ref.read(homeFeedProvider.notifier).refresh(),
                    ),
                  ),
                ],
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
              onCreate: _openCreate,
            ),
          ),
        ],
      ),
    );
  }

  /// Pushed, not swapped: the conversation is a detour off the feed, and
  /// backing out of it should land where the traveller left.
  void _openAssistant() => context.pushNamed(AppRoute.aiChat.name);

  /// One definition, rendered twice: in the list, and pinned on top of it.
  Widget _filterBar() {
    return HomeFilterBar(
      categories: _categories,
      activeIndex: _categoryIndex,
      onSelected: (index) => setState(() => _categoryIndex = index),
      onSearch: _openSearch,
    );
  }

  /// The create sheet, from the nav bar's Create button and the ปันไกด์ card.
  void _openCreate() {
    openCreateSheet(
      context,
      onOwnPlan: () => context.goNamed(AppRoute.createTrip.name),
      onPost: () => startPunGuidePost(context, ref),
      onPuntok: () => context.goNamed(AppRoute.createPuntok.name),
      onUnavailable: _showMessage,
    );
  }

  /// Opens search, optionally seeded with a destination the traveller tapped.
  void _openSearch([String? query]) {
    context.goNamed(
      AppRoute.search.name,
      queryParams: query == null ? const {} : {'q': query},
    );
  }

  Widget _buildPunGuideGrid(List<TripListItem> rows) {
    final items = switch (_typeFilter) {
      final type? =>
        rows.where((trip) => trip.type == type).toList(growable: false),
      null => rows,
    };
    if (items.isEmpty) {
      // An empty wall under a type chip is a filter result, not an empty
      // app: saying "ปันไกด์ทริปแรก" there would be wrong twice over.
      return _typeFilter == null
          ? const _EmptyState(
              title: 'ยังไม่มีทริป',
              subtitle: 'เริ่มปันไกด์ทริปแรกของคุณได้เลย',
            )
          : _EmptyState(
              title: 'ยังไม่มี${_categories[_categoryIndex]}',
              subtitle: 'ลองดูหมวดอื่น หรือกลับมาใหม่ภายหลัง',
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
