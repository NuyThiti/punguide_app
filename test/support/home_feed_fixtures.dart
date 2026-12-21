import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/features/auth/domain/auth_session.dart';
import 'package:pluno/features/auth/presentation/providers/auth_providers.dart';
import 'package:pluno/features/follow/presentation/providers/follow_providers.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/features/home/presentation/providers/home_feed_providers.dart';
import 'package:pluno/features/my_trips/presentation/providers/my_trips_providers.dart';
import 'package:pluno/features/profile/presentation/providers/profile_providers.dart';

import 'fake_api.dart';

/// A feed row with every optional field present. Pass nulls to exercise the
/// degraded shapes the API is documented to return.
TripListItem feedTrip({
  String id = 'trip-1',
  String title = 'หลวงพระบาง 3 วัน 2 คืน',
  String destination = 'หลวงพระบาง, ลาว',
  String? country = 'ลาว',
  double? latitude,
  double? longitude,
  int? durationDays = 3,
  double totalBudget = 3000,

  /// How many people the plan was costed for. The live feed sends this on
  /// every card; leave it out to get the shape an older API returns.
  int? guestCount,
  String? coverUrl = 'https://example.test/cover.jpg',
  String? coverMediaType,
  String? creatorName = 'makitravels',
  bool isSaved = false,
  int likeCount = 127,
  int remixCount = 127,
  double? distanceKm,
  String type = 'plan_trip',

  /// `ai`, `manual` or `remixed`; absent is a plan older than the column.
  String? planMode,

  /// An AI Influencer wrote the post, and the account itself is one. Two
  /// separate flags on the wire, and a fixture can set either alone.
  bool isAiGenerated = false,
  bool isAiCreator = false,

  /// Where the row sits in the content check. Only `GET /trips/mine` sends
  /// this, and only to the owner, so most fixtures leave it out.
  Map<String, dynamic>? moderation,
}) =>
    TripListItem.fromJson(<String, dynamic>{
      if (moderation != null) 'moderation': moderation,
      ...feedTripJson(
        id: id,
        title: title,
        destination: destination,
        country: country,
        latitude: latitude,
        longitude: longitude,
        durationDays: durationDays,
        totalBudget: totalBudget,
        guestCount: guestCount,
        coverUrl: coverUrl,
        coverMediaType: coverMediaType,
        creatorName: creatorName,
        isSaved: isSaved,
        likeCount: likeCount,
        remixCount: remixCount,
        distanceKm: distanceKm,
        type: type,
        planMode: planMode,
        isAiGenerated: isAiGenerated,
        isAiCreator: isAiCreator,
      ),
    });

/// The same row as raw JSON, for a test that answers `GET /trips` through
/// [FakeAdapter] rather than overriding a provider.
Map<String, dynamic> feedTripJson({
  String id = 'trip-1',
  String title = 'หลวงพระบาง 3 วัน 2 คืน',
  String destination = 'หลวงพระบาง, ลาว',
  String? country = 'ลาว',
  double? latitude,
  double? longitude,
  int? durationDays = 3,
  double totalBudget = 3000,

  /// Heads the trip was costed for. Absent is a row from before the field
  /// existed, which the client must read as one person.
  int? guestCount,
  String? coverUrl = 'https://example.test/cover.jpg',
  String? creatorName = 'makitravels',
  bool isSaved = false,
  int likeCount = 127,
  int remixCount = 127,
  double? distanceKm,
  String type = 'plan_trip',
  String status = 'draft',
  int? placeCount,

  /// `ai`, `manual` or `remixed`. Absent is a plan the server stored before
  /// it grew the column — which is what most of these fixtures are.
  String? planMode,

  /// "video" marks the row as a Puntok clip, which is how the live feed tells
  /// one apart — the type stays `content`.
  String? coverMediaType,

  /// The post was written by an AI Influencer.
  bool isAiGenerated = false,

  /// The account that owns it is one — nested under `creator`, not at the
  /// row's root, which is where the detail endpoint puts the same flag.
  bool isAiCreator = false,
}) {
  return <String, dynamic>{
    'id': id,
    'type': type,
    'title': title,
    'destination': destination,
    if (country != null)
      'destinationPlace': <String, dynamic>{
        'name': destination,
        'country': country,
        // Only sent once the backend has resolved the place, so a row without
        // them is the shape a card has to degrade to.
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
    'status': status,
    if (planMode != null) 'planMode': planMode,
    if (placeCount != null) 'placeCount': placeCount,
    'schedule': <String, dynamic>{
      if (durationDays != null) 'durationDays': durationDays,
    },
    'totalBudget': totalBudget,
    if (guestCount != null) 'guestCount': guestCount,
    'tags': <String>['culture'],
    if (coverUrl != null)
      'coverImage': <String, dynamic>{
        'mediaId': 'm-$id',
        if (coverMediaType != null) 'mediaType': coverMediaType,
        // `original` as well as `large`: a clip is only playable through
        // `original`, and the live feed sends all three.
        'urls': <String, dynamic>{
          'original': coverUrl,
          'large': coverUrl,
          'thumbnail': coverUrl,
        },
      },
    if (creatorName != null)
      'creator': <String, dynamic>{
        'id': 'u-$id',
        'name': creatorName,
        if (isAiCreator) 'isAiCreator': true,
      },
    if (isAiGenerated) 'isAiGenerated': true,
    'isSaved': isSaved,
    'isLiked': false,
    'likeCount': likeCount,
    'remixCount': remixCount,
    // The server only measures when the request carried both coordinates.
    if (distanceKm != null) 'distanceKm': distanceKm,
    'createdAt': '2026-09-01T00:00:00.000Z',
    'updatedAt': '2026-09-01T00:00:00.000Z',
  };
}

/// Overrides that let the Home screen render without a server: a canned feed
/// and an [AuthController] with no API behind it.
List<Override> homeOverrides(
  List<TripListItem> trips, {
  AuthSession? session = AuthSession.demo,

  /// The account's own profile read. Pass `_noProfile` to make it come back
  /// null, as a failed or still-loading read does.

  /// Pass these to answer the two rails with something of your own rather
  /// than with what [trips] happens to imply.
  List<PopularDestination>? destinations,
  List<TopCreator>? creators,
}) {
  List<TripListItem> cut(TripCategory category) =>
      trips.where((trip) => _inCategory(trip, category)).toList(growable: false);

  return <Override>[
    homeFeedProvider.overrideWith(() => _StubHomeFeed(trips)),
    // Home's three requests now each carry the tab, and the server is what
    // applies it. These stubs stand in for that: one list of rows, cut the
    // way the API documents, so a test still writes rows and reads a page.
    homeWallProvider.overrideWith((ref, category) async => cut(category)),
    popularDestinationsProvider.overrideWith(
      (ref, category) async => destinations ?? _destinationsFrom(cut(category)),
    ),
    topCreatorsProvider.overrideWith(
      (ref, category) async => creators ?? _creatorsFrom(cut(category)),
    ),
    authSessionProvider.overrideWith((ref) => AuthController(session)),
  ];
}

/// The server's `category` rules, as `docs` spells them: **the wizard alone**
/// is Ai ทริป. A plan an AI Influencer wrote is `isAiGenerated`, which is a
/// different question, and it lands under ทริป with every other plan.
bool _inCategory(TripListItem trip, TripCategory category) =>
    switch (category) {
      TripCategory.all => true,
      TripCategory.trip =>
        trip.type == TripType.planTrip && trip.planMode != PlanMode.ai,
      TripCategory.aiTrip =>
        trip.type == TripType.planTrip && trip.planMode == PlanMode.ai,
      TripCategory.guidebook => trip.type == TripType.content,
    };

/// A stand-in for `GET /trips/popular-destinations`: the places the given
/// rows are about, most-used first. Not the server's scoring — a fake that
/// ranked by likes would only be testing the fake.
List<PopularDestination> _destinationsFrom(List<TripListItem> trips) {
  final counts = <String, int>{};
  final covers = <String, Media?>{};
  for (final trip in trips) {
    final name = trip.destinationPlace?.country?.trim().isNotEmpty == true
        ? trip.destinationPlace!.country!.trim()
        : trip.destination.trim();
    if (name.isEmpty) continue;
    counts[name] = (counts[name] ?? 0) + 1;
    covers[name] ??= trip.coverImage;
  }
  final names = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return [
    for (final name in names)
      PopularDestination(
        destination: name,
        tripCount: counts[name]!,
        coverImage: covers[name],
      ),
  ];
}

/// A stand-in for `GET /trips/top-creators`, derived the same way.
List<TopCreator> _creatorsFrom(List<TripListItem> trips) {
  final seen = <String, TopCreator>{};
  for (final trip in trips) {
    final creator = trip.creator;
    if (creator == null || seen.containsKey(creator.id)) continue;
    seen[creator.id] = TopCreator(
      userId: creator.id,
      name: creator.name,
      avatarUrl: creator.avatarUrl,
      isAiCreator: creator.isAiCreator,
      coverImage: trip.coverImage,
      tripCount: 1,
    );
  }
  return seen.values.toList(growable: false);
}

class _StubHomeFeed extends HomeFeedNotifier {
  _StubHomeFeed(this._trips);

  final List<TripListItem> _trips;

  @override
  Future<List<TripListItem>> build() async => _trips;

  @override
  Future<void> refresh() async {}
}

/// Overrides that let the ไปกัน board run without a server.
///
/// Unlike [homeOverrides] this goes in at the transport, not at the provider:
/// the board's whole job now is the query string it builds, so a test has to
/// see the request rather than be handed the answer.
List<Override> paigunOverrides(
  FakeAdapter adapter, {
  AuthSession? session = AuthSession.demo,
}) {
  return <Override>[
    plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
    authSessionProvider.overrideWith((ref) => AuthController(session)),
  ];
}

/// The three endpoints Home calls, answered without a server: the wall from
/// [rows], and both rails empty.
///
/// Empty rails on purpose — a test driving the real transport is asking what
/// went *up*, and a rail that returned rows would only add cards to measure.
FakeAdapter homeAdapter(List<Map<String, dynamic>> rows) => FakeAdapter(
      <String, List<FakeReply>>{
        'GET /trips': <FakeReply>[FakeReply(200, rows)],
        'GET /trips/popular-destinations': <FakeReply>[
          FakeReply(200, const <Map<String, dynamic>>[]),
        ],
        'GET /trips/top-creators': <FakeReply>[
          FakeReply(200, const <Map<String, dynamic>>[]),
        ],
      },
    );

/// A `GET /trips` that answers every wall with [rows].
FakeAdapter feedAdapter(List<Map<String, dynamic>> rows) => FakeAdapter(
      <String, List<FakeReply>>{
        'GET /trips': <FakeReply>[FakeReply(200, rows)],
      },
    );

/// The account's own four figures, as `GET /users/me-1` would answer them.
const _demoProfile = PublicUserProfile(
  id: 'me-1',
  username: 'me',
  followerCount: 1200,
  followingCount: 42,
  remixCount: 2900,
  likeCount: 1000,
  isFollowing: false,
  followsYou: false,
  isMe: true,
);

/// Overrides that let the profile render without a server: the traveller's
/// own shelf, their bookmarks, and a session with no API behind it.
List<Override> profileOverrides({
  List<TripListItem> mine = const <TripListItem>[],
  List<TripListItem> saved = const <TripListItem>[],
  List<TripListItem> albums = const <TripListItem>[],
  AuthSession? session = AuthSession.demo,

  /// The account's own profile read. Null makes it come back null, as a
  /// failed or still-loading read does.
  PublicUserProfile? me = _demoProfile,
}) {
  return <Override>[
    myTripsProvider.overrideWith(() => _StubMyTrips(mine)),
    savedFeedProvider.overrideWith(() => _StubSavedFeed(saved)),
    myAlbumsProvider.overrideWith(() => _StubMyAlbums(albums)),
    authSessionProvider.overrideWith((ref) => AuthController(session)),
    // The account's own four figures, as `GET /users/me-1` would answer them.
    myProfileProvider.overrideWith(
      (ref) async => session == null ? null : me,
    ),
  ];
}

class _StubMyAlbums extends MyAlbumsNotifier {
  _StubMyAlbums(this._albums);

  final List<TripListItem> _albums;

  @override
  Future<List<TripListItem>> build() async => _albums;

  @override
  Future<void> refresh() async {}
}

class _StubMyTrips extends MyTripsNotifier {
  _StubMyTrips(this._trips);

  List<TripListItem> _trips;

  @override
  Future<List<TripListItem>> build() async => _trips;

  @override
  Future<void> refresh() async {}

  /// Drops the row the way the real one does, without a server behind it.
  @override
  Future<void> delete(String tripId) async {
    _trips = List<TripListItem>.unmodifiable(
      _trips.where((trip) => trip.id != tripId),
    );
    state = AsyncData<List<TripListItem>>(_trips);
  }
}

class _StubSavedFeed extends SavedFeedNotifier {
  _StubSavedFeed(this._trips);

  List<TripListItem> _trips;

  @override
  Future<List<TripListItem>> build() async => _trips;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> unsave(String tripId) async {
    _trips = List<TripListItem>.unmodifiable(
      _trips.where((trip) => trip.id != tripId),
    );
    state = AsyncData<List<TripListItem>>(_trips);
  }
}
