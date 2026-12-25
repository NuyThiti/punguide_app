enum TripType {
  planTrip('plan_trip'),
  content('content'),

  /// A short-video post for the Puntok feed. The client reads it, but the
  /// server only accepts `plan_trip` and `content` so far (checked
  /// 2026-10-20), so nothing sends it yet — see `puntokTripType`.
  puntok('puntok');

  const TripType(this.wire);
  final String wire;

  /// Anything unrecognised is read as a plan, which is what the server
  /// defaulted to before posts existed.
  static TripType from(Object? value) => switch (value) {
        'content' => content,
        'puntok' => puntok,
        _ => planTrip,
      };

  /// A post rather than a plan: a guide written up from a trip, or a Puntok.
  /// Both open the post layout, sit under "โพสต์", and carry no itinerary.
  bool get isPost => this == content || this == puntok;
}

/// Every enum the API accepts or returns, with its exact wire value.
///
/// Values are case-sensitive on the wire. Unknown values decode to `null`
/// rather than throwing, so a server-side addition does not crash the app.

/// How `GET /trips` orders the feed.
///
/// [nearest] needs `lat`/`lng` alongside it; without them the server falls
/// back to [recent] rather than failing, so a traveller who refused location
/// still gets a feed.
enum FeedSort {
  recent('recent'),
  nearest('nearest'),
  popular('popular');

  const FeedSort(this.wire);

  final String wire;
}

/// Whether a budget ceiling on the feed filter is one traveller's share or the
/// whole group's bill. The server divides by the *trip's* head count for
/// [perPerson] — not by the head count in the filter.
enum FeedBudgetScope {
  total('total'),
  perPerson('per_person');

  const FeedBudgetScope(this.wire);

  final String wire;
}

/// Where a trip is in its life cycle.
enum TripStatus {
  draft('draft'),
  shared('shared'),
  confirmed('confirmed'),
  completed('completed');

  const TripStatus(this.wire);

  final String wire;

  static TripStatus? from(Object? value) => _lookup(values, value);
}

/// Who can see — and remix — a trip.
///
/// `followers` is visible to the owner and to signed-in travellers who follow
/// them; anyone else gets a 404, the same as for `private`.
enum TripVisibility {
  private('private'),
  followers('followers'),
  public('public');

  const TripVisibility(this.wire);

  final String wire;

  static TripVisibility? from(Object? value) => _lookup(values, value);
}

/// Who else may remix a trip once its owner has turned remix on —
/// "เปิดให้ remix"'s own three-way choice, separate from [TripVisibility].
enum RemixAudience {
  everyone('everyone'),
  followers('followers'),
  link('link');

  const RemixAudience(this.wire);

  final String wire;

  /// Unset or unrecognised decodes to [everyone] — the same default the
  /// server backfilled onto every trip that predates this field.
  static RemixAudience from(Object? value) =>
      _lookup(values, value) ?? everyone;
}

/// What a post editor save is for — `POST /trips/posts` /
/// `PUT /trips/posts/:id`'s own `action` field. Draft forces the stored
/// `visibility` to private server-side and remembers the traveller's actual
/// choice as `draftVisibility`; share stores `visibility` as sent.
enum PostSaveAction {
  draft('draft'),
  share('share');

  const PostSaveAction(this.wire);

  final String wire;
}

/// How a trip came to exist.
enum PlanMode {
  ai('ai'),
  manual('manual'),
  remixed('remixed');

  const PlanMode(this.wire);

  final String wire;

  static PlanMode? from(Object? value) => _lookup(values, value);
}

/// Home's tab, as `GET /trips`, `/trips/popular-destinations` and
/// `/trips/top-creators` all read it under the key `category`.
///
/// One value, three endpoints: the whole page answers to the same tab, so
/// the rails and the wall cannot end up describing different feeds.
///
/// **"Ai" here means an AI Influencer, not the wizard.** [aiTrip] is
/// `type: plan_trip` with `isAiGenerated` — a plan nobody was behind.
/// A traveller's own plan built with the assistant (`planMode: ai`) is a
/// person's trip and comes back under [trip]; ask for those with
/// `planMode` instead, which is a filter of its own.
///
/// [all] is sent as no key at all rather than the word "all": an unfiltered
/// feed is the one shape that worked before this parameter existed, and it
/// is the shape every other caller of `GET /trips` still sends.
enum TripCategory {
  all('all'),
  trip('trip'),
  aiTrip('ai_trip'),
  guidebook('guidebook');

  const TripCategory(this.wire);

  final String wire;

  /// What goes on the query string — null for [all], which is sent by
  /// leaving the key off.
  String? get query => this == TripCategory.all ? null : wire;

  static TripCategory? from(Object? value) => _lookup(values, value);
}

/// The database's place taxonomy — what `Place.category` uses.
enum PlaceCategory {
  attraction('attraction'),
  restaurant('restaurant'),
  hotel('hotel'),
  cafe('cafe'),
  activity('activity'),
  transport('transport'),
  shopping('shopping');

  const PlaceCategory(this.wire);

  final String wire;

  static PlaceCategory? from(Object? value) => _lookup(values, value);

  /// The itinerary taxonomy this place maps to. The server already applies
  /// this when a stop is linked to a place; it is here for local previews.
  ActivityCategory get asActivityCategory {
    switch (this) {
      case PlaceCategory.attraction:
        return ActivityCategory.sightseeing;
      case PlaceCategory.restaurant:
      case PlaceCategory.cafe:
        return ActivityCategory.food;
      case PlaceCategory.hotel:
        return ActivityCategory.hotel;
      case PlaceCategory.activity:
        return ActivityCategory.activity;
      case PlaceCategory.transport:
        return ActivityCategory.transport;
      case PlaceCategory.shopping:
        return ActivityCategory.other;
    }
  }
}

/// The itinerary taxonomy — what `Activity.category` uses. Narrower than
/// [PlaceCategory]: cafés fold into food, and shopping has no slot.
enum ActivityCategory {
  transport('transport'),
  food('food'),
  hotel('hotel'),
  sightseeing('sightseeing'),
  activity('activity'),
  other('other');

  const ActivityCategory(this.wire);

  final String wire;

  static ActivityCategory? from(Object? value) => _lookup(values, value);
}

/// Expense and budget-summary categories: [ActivityCategory] plus fuel and
/// shopping, which a stop can never be.
enum ExpenseCategory {
  transport('transport'),
  food('food'),
  hotel('hotel'),
  sightseeing('sightseeing'),
  activity('activity'),
  fuel('fuel'),
  shopping('shopping'),
  other('other');

  const ExpenseCategory(this.wire);

  final String wire;

  static ExpenseCategory? from(Object? value) => _lookup(values, value);
}

enum BookingStatus {
  notRequired('not_required'),
  available('available'),
  booked('booked'),
  soldOut('sold_out'),
  unknown('unknown');

  const BookingStatus(this.wire);

  final String wire;

  static BookingStatus? from(Object? value) => _lookup(values, value);
}

/// How tiring a day is planned to be.
enum FatigueLevel {
  low('low'),
  medium('medium'),
  high('high');

  const FatigueLevel(this.wire);

  final String wire;

  static FatigueLevel? from(Object? value) => _lookup(values, value);
}

/// How one leg of a day is travelled, as stored on the itinerary item.
enum TravelType {
  walk('walk'),
  bicycle('bicycle'),
  tukTuk('tuk_tuk'),
  privateTransfer('private_transfer'),
  rentalCar('rental_car'),
  boat('boat'),
  train('train'),
  airplane('airplane'),
  other('other');

  const TravelType(this.wire);

  final String wire;

  static TravelType? from(Object? value) => _lookup(values, value);
}

/// The routing mode asked of Google. Note the SCREAMING_CASE wire values.
///
/// [drive], [walk] and [transit] are routable; [bicycle] passes validation and
/// then comes back as 400 "not supported yet".
enum TravelMode {
  drive('DRIVE'),
  walk('WALK'),
  bicycle('BICYCLE'),
  transit('TRANSIT');

  const TravelMode(this.wire);

  final String wire;

  /// Whether the API can currently calculate a route for this mode.
  bool get isSupported => this != TravelMode.bicycle;

  static TravelMode? from(Object? value) => _lookup(values, value);
}

/// Why a [RouteStatus.failed] leg has no numbers — each wants a different fix.
enum RouteFailureReason {
  /// A stop has no coordinates (typed by hand, or saved without its place).
  /// No mode can route it; the fix is a location, and the provider was never
  /// asked.
  noCoordinates('NO_COORDINATES'),

  /// The provider answered: no route in this mode. Retrying the same mode will
  /// not help (the server's retry skips these); another mode might.
  noRoute('NO_ROUTE'),

  /// The provider failed — down, timed out, quota. Worth a retry.
  providerError('PROVIDER_ERROR');

  const RouteFailureReason(this.wire);

  final String wire;

  static RouteFailureReason? from(Object? value) => _lookup(values, value);
}

/// Who picked a leg's [TravelMode].
enum TravelModeSource {
  /// The server recommended it, and may change it when the plan moves — a
  /// stop dragged 10 km away turns a walk into a drive.
  auto('AUTO'),

  /// The traveller chose it; it survives every reorder.
  user('USER');

  const TravelModeSource(this.wire);

  final String wire;

  static TravelModeSource? from(Object? value) => _lookup(values, value);
}

enum RouteStatus {
  calculated('CALCULATED'),
  failed('FAILED');

  const RouteStatus(this.wire);

  final String wire;

  static RouteStatus? from(Object? value) => _lookup(values, value);
}

/// A trip-level transport preference used in the plan brief. Distinct from
/// [TravelMode], which is the routing mode for a single leg.
enum TransportMode {
  privateCar('private_car'),
  rentalCar('rental_car'),
  motorbike('motorbike'),
  publicTransit('public_transit'),

  /// "Just recommend something" — no particular preference.
  recommend('recommend');

  const TransportMode(this.wire);

  final String wire;

  static TransportMode? from(Object? value) => _lookup(values, value);
}

/// A travel style. Free-text additions go in `customStyles` instead — only
/// these map onto Google Places queries.
enum TravelStyle {
  beach('beach'),
  mountain('mountain'),
  nature('nature'),
  local('local'),
  culture('culture'),
  food('food'),
  cafe('cafe'),
  nightlife('nightlife'),
  shopping('shopping'),
  adventure('adventure');

  const TravelStyle(this.wire);

  final String wire;

  static TravelStyle? from(Object? value) => _lookup(values, value);
}

/// Trip pace, which decides how many stops a day holds.
enum TripIntensity {
  slowLife('slow_life', 3, 4),
  chill('chill', 5, 6),
  balance('balance', 8, 8),
  active('active', 9, 11),
  hardcore('hardcore', 12, 16);

  const TripIntensity(this.wire, this.minItemsPerDay, this.maxItemsPerDay);

  final String wire;
  final int minItemsPerDay;
  final int maxItemsPerDay;

  static TripIntensity? from(Object? value) => _lookup(values, value);
}

/// An accessibility or group constraint. These *beat* [TripIntensity]: pairing
/// `hardcore` with `wheelchair` yields 6 stops a day, not 12–16.
enum TripConstraint {
  seniors('seniors', 7),
  wheelchair('wheelchair', 6),
  limitedWalking('limited_walking', 6),
  youngChildren('young_children', 7);

  const TripConstraint(this.wire, this.maxItemsPerDay);

  final String wire;

  /// The ceiling this constraint imposes on stops per day.
  final int maxItemsPerDay;

  static TripConstraint? from(Object? value) => _lookup(values, value);
}

/// Budget per person per day in THB, excluding accommodation.
enum BudgetTier {
  economy('economy', 0, 1000),
  comfort('comfort', 1000, 5000),
  premium('premium', 5000, 10000),
  luxury('luxury', 10000, null),

  /// Requires `amountPerPersonPerDay` alongside it.
  custom('custom', null, null);

  const BudgetTier(this.wire, this.minPerPersonPerDay, this.maxPerPersonPerDay);

  final String wire;
  final double? minPerPersonPerDay;

  /// `null` on [luxury] (no ceiling) and on [custom] (caller-specified).
  final double? maxPerPersonPerDay;

  static BudgetTier? from(Object? value) => _lookup(values, value);
}

enum GroupType {
  solo('solo'),
  couple('couple'),
  family('family'),
  friends('friends'),
  business('business');

  const GroupType(this.wire);

  final String wire;

  static GroupType? from(Object? value) => _lookup(values, value);
}

enum AccommodationStatus {
  booked('booked'),
  notBooked('not_booked');

  const AccommodationStatus(this.wire);

  final String wire;

  static AccommodationStatus? from(Object? value) => _lookup(values, value);
}

/// A price bracket for accommodation. Orthogonal to [HotelStyle].
enum HotelGrade {
  hostel('hostel'),
  budget('budget'),
  midscale('midscale'),
  upscale('upscale'),
  luxury('luxury');

  const HotelGrade(this.wire);

  final String wire;

  static HotelGrade? from(Object? value) => _lookup(values, value);
}

/// A kind of accommodation. `hostel` appears here and in [HotelGrade] on
/// purpose — they answer different questions ("not a resort" vs "cheap").
enum HotelStyle {
  boutique('boutique'),
  resort('resort'),
  hotel('hotel'),
  homestay('homestay'),
  villa('villa'),
  hostel('hostel');

  const HotelStyle(this.wire);

  final String wire;

  static HotelStyle? from(Object? value) => _lookup(values, value);
}

enum DateMode {
  /// Real calendar dates.
  fixed('fixed'),

  /// A number of days, no dates yet.
  flexible('flexible');

  const DateMode(this.wire);

  final String wire;

  static DateMode? from(Object? value) => _lookup(values, value);
}

/// What an uploaded file is. A video keeps its playable file in
/// `urls.original`; its `large` / `thumbnail` are a WebP poster cut from the
/// first frame.
enum MediaType {
  image('image'),
  video('video');

  const MediaType(this.wire);

  final String wire;

  static MediaType? from(Object? value) => _lookup(values, value);
}

/// Where a media item came from.
enum MediaSource {
  userUpload('user_upload'),
  place('place'),
  activity('activity'),
  destination('destination'),
  systemDefault('system_default');

  const MediaSource(this.wire);

  final String wire;

  static MediaSource? from(Object? value) => _lookup(values, value);
}

/// Share links are read-only; this is the only member today.
enum ShareAccessLevel {
  view('view');

  const ShareAccessLevel(this.wire);

  final String wire;

  static ShareAccessLevel? from(Object? value) => _lookup(values, value);
}

/// Where a line in the budget summary came from.
enum BudgetItemSource {
  activity('activity'),
  travel('travel'),
  accommodation('accommodation'),
  expense('expense');

  const BudgetItemSource(this.wire);

  final String wire;

  static BudgetItemSource? from(Object? value) => _lookup(values, value);
}

/// Where a shared post or plan sits in content moderation. Owner-only, and
/// absent entirely on a draft that has never been submitted (Share, or a
/// visibility-changing PATCH) — see `Moderation`.
enum ModerationStatus {
  pending('PENDING'),
  approved('APPROVED'),
  reviewRequired('REVIEW_REQUIRED'),
  rejected('REJECTED');

  const ModerationStatus(this.wire);

  final String wire;

  static ModerationStatus? from(Object? value) => _lookup(values, value);
}

/// Severity of a plan-generation violation.
enum ViolationSeverity {
  error('error'),
  warning('warning');

  const ViolationSeverity(this.wire);

  final String wire;

  static ViolationSeverity? from(Object? value) => _lookup(values, value);
}

T? _lookup<T>(List<T> values, Object? value) {
  if (value == null) return null;
  final wanted = value is String ? value : '$value';
  for (final candidate in values) {
    if ((candidate as dynamic).wire == wanted) return candidate;
  }
  return null;
}

/// `['culture', 'food']` -> `[TravelStyle.culture, TravelStyle.food]`,
/// skipping anything this build does not know about.
List<T> parseEnumList<T>(Object? value, T? Function(Object?) parse) {
  if (value is! List) return <T>[];
  final parsed = <T>[];
  for (final entry in value) {
    final item = parse(entry);
    if (item != null) parsed.add(item);
  }
  return parsed;
}

/// Wire values for a list of enums, or `null` when the list is empty so the
/// key can be omitted from a request body.
List<String>? wireList<T>(Iterable<T>? values) {
  if (values == null) return null;
  final wire = values
      .map((value) => (value as dynamic).wire as String)
      .toList(growable: false);
  return wire.isEmpty ? null : wire;
}
