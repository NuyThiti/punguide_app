import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/api_providers.dart';
import '../../../../core/api/pluno_api.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../../shared/models/feed_rows.dart';
import '../../../paigun/domain/nearby_trip.dart';
import '../../../paigun/presentation/providers/paigun_providers.dart';
import '../../../safety/presentation/providers/safety_providers.dart';
import '../widgets/pun_guide_tabs.dart';

/// The public trip feed behind "Top PunGuide", plus the save toggle.
///
/// `GET /trips` is optional-auth: `isSaved` and `isLiked` come back false for
/// an anonymous caller, so the feed is re-read whenever the session changes.
final homeFeedProvider =
    AsyncNotifierProvider<HomeFeedNotifier, List<TripListItem>>(
  HomeFeedNotifier.new,
);

class HomeFeedNotifier extends AsyncNotifier<List<TripListItem>> {
  /// The whole public feed, newest first.
  ///
  /// Deliberately an empty query: Home is the general feed, not a near-me
  /// one. No filter, because the ไปกัน wizard's answers belong to that board
  /// alone — and no coordinates either, so the server has no reason to
  /// measure and every row comes back without `distanceKm`. Where the
  /// traveller is standing is the ไปกัน board's business, not Home's.
  static const _query = TripFeedQuery();

  @override
  Future<List<TripListItem>> build() async {
    // Signing in or out changes the per-viewer flags on every row.
    ref.watch(authSessionProvider);
    // Search reads these rows as they are, so a bookmark flipped anywhere —
    // ไปกัน, the trip's own page, the saved shelf — is written onto them.
    ref.listen<Map<String, bool>>(paigunSavedProvider, (_, saved) {
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncData<List<TripListItem>>(_withSaved(current, saved));
      }
    });
    final api = await ref.watch(plunoApiProvider.future);
    return _withSaved(
      withoutClips(await api.trips.feed(_query)),
      ref.read(paigunSavedProvider),
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading<List<TripListItem>>();
    state = await AsyncValue.guard(() async {
      final api = await ref.read(plunoApiProvider.future);
      return _withSaved(
        withoutClips(await api.trips.feed(_query)),
        ref.read(paigunSavedProvider),
      );
    });
  }

  /// Bookmarks or un-bookmarks one trip, through the app-wide ledger so every
  /// screen showing it flips together (and flips back if the server refuses).
  ///
  /// Throws [ApiException] so the caller can tell "sign in first" (401) from a
  /// genuine failure.
  Future<void> toggleSaved(String tripId) async {
    final current = state.valueOrNull;
    if (current == null) return;

    final index = current.indexWhere((trip) => trip.id == tripId);
    if (index < 0) return;

    final wasSaved =
        ref.read(paigunSavedProvider)[tripId] ?? current[index].isSaved;
    await ref
        .read(paigunSavedProvider.notifier)
        .toggle(tripId, wasSaved: wasSaved);
  }

  static List<TripListItem> _withSaved(
    List<TripListItem> rows,
    Map<String, bool> saved,
  ) {
    if (saved.isEmpty) return rows;
    return [
      for (final row in rows)
        switch (saved[row.id]) {
          final flag? when flag != row.isSaved => row.withSaved(flag),
          _ => row,
        },
    ];
  }
}

/// [homeFeedProvider] minus what the viewer reported or blocked, and what
/// has answered 404 since it was listed.
///
/// What every wall built from Home's feed reads — Home, search, someone's
/// profile — so a report or a block takes the card off all of them at once,
/// and an undone block puts it back without a refetch.
final visibleHomeFeedProvider = Provider<AsyncValue<List<TripListItem>>>((ref) {
  final filter = ref.watch(contentFilterProvider);
  return ref.watch(homeFeedProvider).whenData(filter.visibleTrips);
});

/// Which tab of Home is up.
///
/// Held here rather than in [HomeScreen]'s own state because the whole page
/// answers to it: the wall and the two rails above it are three separate
/// requests that must all carry the same `category`, or the headings would
/// describe a different feed from the cards under them.
final homeTabProvider = StateProvider<PunGuideTab>((ref) => PunGuideTab.all);

/// The tab as the API spells it — the one value all three requests carry.
final homeCategoryProvider = Provider<TripCategory>(
  (ref) => ref.watch(homeTabProvider).category,
);

/// The ปันไกด์ยอดนิยม wall under one tab: `GET /trips?category=…&sort=popular`.
///
/// Filtered and ranked by the server rather than by [PunGuideTab.matches]
/// over a cached page, so the wall agrees with the two rails above it — all
/// three ask the same question of the same catalogue.
///
/// No `limit`: the wall is the page's main surface and scrolls, so the ten
/// the rails take would cut it short. `sort: popular` is what the heading
/// has always claimed and the server can now deliver.
///
/// Deliberately separate from [homeFeedProvider], which stays the whole
/// unfiltered feed: search, a profile's wall and the destination picker all
/// read that one, and none of them wants Home's tab applied to it.
final homeWallProvider =
    FutureProvider.family<List<TripListItem>, TripCategory>(
        (ref, category) async {
  final api = await ref.watch(plunoApiProvider.future);
  // Signing in or out changes `isSaved` and `isLiked` on every row.
  ref.watch(authSessionProvider);
  final rows = withoutClips(await api.trips.feed(
    TripFeedQuery(category: category, sort: FeedSort.popular),
  ));
  final filter = ref.watch(contentFilterProvider);
  final saved = ref.watch(paigunSavedProvider);
  return [
    for (final row in filter.visibleTrips(rows))
      switch (saved[row.id]) {
        final flag? when flag != row.isSaved => row.withSaved(flag),
        _ => row,
      },
  ];
});

/// The wall for the tab that is up.
final homeTabWallProvider = Provider<AsyncValue<List<TripListItem>>>(
  (ref) => ref.watch(homeWallProvider(ref.watch(homeCategoryProvider))),
);

/// จุดหมายยอดนิยม under one tab, straight from
/// `GET /trips/popular-destinations`.
///
/// Was derived by counting destinations in the one cached feed page, which
/// ranked a place by how often it appeared rather than by how much anyone
/// liked it, and could only see what that page happened to hold. The server
/// ranks the whole catalogue by `likeCount + saveCount + remixCount`.
final popularDestinationsProvider =
    FutureProvider.family<List<PopularDestination>, TripCategory>(
        (ref, category) async {
  // Signed in, the server leaves out anyone the viewer has blocked.
  ref.watch(authSessionProvider);
  final api = await ref.watch(plunoApiProvider.future);
  return api.trips.popularDestinations(category: category);
});

/// The destinations rail for the tab that is up.
final homeDestinationsProvider = Provider<AsyncValue<List<PopularDestination>>>(
  (ref) => ref.watch(popularDestinationsProvider(ref.watch(homeCategoryProvider))),
);

/// ครีเอเตอร์ยอดนิยม / Ai ครีเอเตอร์ under one tab, from
/// `GET /trips/top-creators`.
///
/// Real people and AI Influencers in one ranking: `isAiCreator` on the row is
/// what puts the sparkle on an avatar, and `tagline` the chip under the name.
/// `GET /ai-influencers` still exists but cannot answer per tab, so Home no
/// longer uses it.
final topCreatorsProvider =
    FutureProvider.family<List<TopCreator>, TripCategory>(
        (ref, category) async {
  ref.watch(authSessionProvider);
  final api = await ref.watch(plunoApiProvider.future);
  return api.trips.topCreators(category: category);
});

/// The creators rail for the tab that is up.
final homeCreatorsProvider = Provider<AsyncValue<List<TopCreator>>>(
  (ref) => ref.watch(topCreatorsProvider(ref.watch(homeCategoryProvider))),
);

/// The wall's rows wearing the Top PunGuide badge, and whatever the traveller
/// has bookmarked since they were fetched.
///
/// Built from [homeTabWallProvider] rather than the unfiltered feed: the wall
/// is its own request now, and a decoration keyed off some other list would
/// simply miss every row that list did not happen to hold.
///
/// No distance comes out of this: Home asks for the feed without coordinates,
/// so `distanceKm` is null on every row and the card leaves the chip off. The
/// ไปกัน board builds its own rows, with the measurement.
final homeBoardRowsProvider = Provider<AsyncValue<List<NearbyTrip>>>((ref) {
  final saved = ref.watch(paigunSavedProvider);
  return ref
      .watch(homeTabWallProvider)
      .whenData((trips) => decorateTrips(trips, saved: saved));
});
