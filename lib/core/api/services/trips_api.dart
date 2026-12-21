import '../../network/api_client.dart';
import '../../network/api_headers.dart';
import '../models/budget.dart';
import '../models/destination_place.dart';
import '../models/enums.dart';
import '../models/home_rails.dart';
import '../models/json.dart';
import '../models/plan_generation.dart';
import '../models/post_assistant.dart';
import '../models/trip.dart';
import '../models/trip_content.dart';
import '../models/trip_draft.dart';
import '../models/trip_feed_query.dart';

/// Trips: the feed, the traveller's own trips, saving a plan, remixing,
/// bookmarks and likes.
class TripsApi {
  const TripsApi(this._client);

  final PlunoApiClient _client;

  /// Creates an empty draft, for when the traveller opens the editor. The id
  /// it returns is the one every itinerary, media and autosave call needs.
  ///
  /// A trip always starts as a draft — `status` cannot be set here.
  Future<ApiTrip> createDraft({
    TripType type = TripType.planTrip,
    String? idempotencyKey,
    required String title,
    required String destination,
    DestinationPlace? destinationPlace,
    DateTime? startDate,
    DateTime? endDate,
    int? guestCount,
    int? durationDays,
    int? durationNights,
    PlanMode? planMode,
    List<TravelStyle>? travelStyles,
    TripIntensity? pace,
    List<TripConstraint>? constraints,
    double? budgetLimit,
    String? budgetCurrency,
    BudgetTier? budgetTier,
    List<String>? customStyles,
    List<String>? customTransport,
    List<String>? customConstraints,
    Patch<String>? linkedTripId,
    String? description,
    String? specialNotes,
    List<TripContentRequest>? contents,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips',
      headers: idempotencyKey == null
          ? null
          : PlunoHeaders.idempotent(idempotencyKey),
      body: Json.compact(<String, dynamic>{
        'type': type.wire,
        'title': title,
        'destination': destination,
        'destinationPlace': destinationPlace?.toJson(),
        'startDate': startDate == null ? null : Json.formatDate(startDate),
        'endDate': endDate == null ? null : Json.formatDate(endDate),
        'guestCount': guestCount,
        // Only trusted while the trip has no real dates; with dates, the
        // server derives the duration itself.
        'durationDays': durationDays,
        'durationNights': durationNights,
        'planMode': planMode?.wire,
        'travelStyles': wireList(travelStyles),
        'pace': pace?.wire,
        'constraints': wireList(constraints),
        'budgetLimit': budgetLimit,
        'budgetCurrency': budgetCurrency,
        // The brief merges per key: send a list and it replaces that one, send
        // [] to clear it, leave it out and the server keeps what it has.
        'customStyles': customStyles,
        'customTransport': customTransport,
        'customConstraints': customConstraints,
        // Three states, not two: a uuid links, `Patch.clear()` unlinks, and
        // leaving it out keeps whatever the trip already points at — which is
        // what an autosave that only touched the title must do.
        'linkedTripId': linkedTripId,
        // The public blurb. `specialNotes` beside it is the owner's private
        // note — two columns on purpose, never the same text.
        'description': description,
        'budgetTier': budgetTier?.wire,
        'specialNotes': specialNotes,
        'contents': TripContentRequest.serializeAll(contents),
      }),
    );
    return ApiTrip.fromJson(Json.asMap(body));
  }

  /// Drafts a post out of photos already uploaded to this trip: a headline,
  /// the sections, and the places the assistant thinks each one is at.
  ///
  /// Writes nothing. The traveller reviews the draft and saves it with
  /// [update], which is the only thing that touches the trip — a draft nobody
  /// keeps must leave nothing behind, and a place the model guessed has to
  /// pass a human first, so every location comes back `suggested`.
  ///
  /// [photos] carry the EXIF the app read: the server cannot, because every
  /// stored variant is stripped of metadata on upload. Their order is the
  /// order of the post, and the answer holds exactly one section per photo in
  /// that same order — a card each, however the model grouped them.
  ///
  /// [locationName] is the one place name the assistant may write into the
  /// captions, and only a place the traveller confirmed themselves may be
  /// passed: coordinates near somewhere are not confirmation. Left out, the
  /// captions describe the place without naming it — the suggestions in
  /// `locationOptions` are unaffected either way.
  ///
  /// [notes] is context, not instruction, and is the only thing that lets the
  /// assistant write "เรา" instead of the first person singular.
  ///
  /// [currentLat]/[currentLng] are where the traveller is *now*, and are only
  /// ever a fallback: a photo that carries its own coordinates always wins,
  /// because a trip is usually written up at home days later. They also decide
  /// [GeneratedPostDraft.currentArea]. Omitted, the server falls back to the
  /// coordinates of the place stored by `PUT /users/me/location`, and then to
  /// nothing at all.
  ///
  /// When the suggestions did come from here the answer carries a warning
  /// saying so — those mean "near you now", not "near the photo", so they have
  /// to reach the screen.
  ///
  /// Pass an [idempotencyKey] per attempt: the same key within five minutes
  /// returns the draft it returned the first time, free. "Draft again" needs a
  /// fresh one.
  Future<GeneratedPostDraft> generateContents(
    String tripId, {
    required List<PostAssistantPhoto> photos,
    String? language,
    String? notes,
    String? locationName,
    String? selectedPlaceId,
    double? currentLat,
    double? currentLng,
    String? idempotencyKey,
  }) async {
    // The endpoint is billed per photo and caps a call at 20; the app splits
    // nothing itself, so this is a mistake worth catching before the request.
    if (photos.isEmpty || photos.length > 20) {
      throw const FormatException('ร่างโพสต์ได้ครั้งละ 1-20 รูป');
    }
    if (selectedPlaceId != null &&
        !RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
            .hasMatch(selectedPlaceId)) {
      throw const FormatException(
          'selectedPlaceId ต้องเป็น UUID ของสถานที่ที่เลือก');
    }
    final ids = photos.map((photo) => photo.mediaId).toList();
    if (ids.toSet().length != ids.length) {
      throw const FormatException('รหัสรูปซ้ำในคำขอเดียวกัน');
    }
    if ((notes?.length ?? 0) > 500) {
      throw const FormatException('บริบทเพิ่มเติมต้องไม่เกิน 500 ตัวอักษร');
    }
    if ((locationName?.length ?? 0) > 200) {
      throw const FormatException('ชื่อสถานที่ต้องไม่เกิน 200 ตัวอักษร');
    }
    // A lone coordinate is a bug at the call site, not half an answer: sent
    // on its own the server would ignore it and the draft would silently lose
    // its near-me suggestions.
    if ((currentLat == null) != (currentLng == null)) {
      throw const FormatException(
          'ตำแหน่งปัจจุบันต้องส่งทั้งละติจูดและลองจิจูด');
    }
    if (currentLat != null &&
        (currentLat.abs() > 90 || currentLng!.abs() > 180)) {
      throw const FormatException('ตำแหน่งปัจจุบันอยู่นอกช่วงที่เป็นไปได้');
    }

    final body = await _client.post<Map<String, dynamic>>(
      '/trips/$tripId/contents/generate',
      headers: idempotencyKey == null
          ? null
          : PlunoHeaders.idempotent(idempotencyKey),
      body: Json.compact(<String, dynamic>{
        'photos': photos.map((photo) => photo.toJson()).toList(),
        'language': language,
        'notes': notes,
        'selectedPlaceId': selectedPlaceId,
        if (selectedPlaceId == null) 'locationName': locationName,
        if (selectedPlaceId == null && currentLat != null)
          'currentLocation': <String, dynamic>{
            'lat': currentLat,
            'lng': currentLng,
          },
      }),
    );
    return GeneratedPostDraft.fromJson(Json.asMap(body));
  }

  /// The public feed, newest first.
  ///
  /// Every filter lives on [TripFeedQuery]; an empty one is the plain feed —
  /// every public trip, unpaginated — which is what this returned before there
  /// were any filters at all.
  ///
  /// Optional-auth: with a token the rows carry the caller's own `isSaved` and
  /// `isLiked`, without one both are false.
  ///
  /// Two traps worth knowing before adding a parameter here:
  ///
  ///  * the endpoint runs `forbidNonWhitelisted`, so a key it does not
  ///    recognise fails the whole request with a `400` — a typo is loud, but
  ///    it also means nothing may be invented client-side;
  ///  * `distanceKm` comes back on a row only when the query carried both
  ///    coordinates, which [TripFeedQuery] enforces as a pair.
  Future<List<TripListItem>> feed([
    TripFeedQuery query = const TripFeedQuery(),
  ]) async {
    final body = await _client.get<List<dynamic>>(
      '/trips',
      query: query.toQuery(),
    );
    return TripListItem.listFrom(body);
  }

  /// The places Home's จุดหมายยอดนิยม rail ranks, under one tab.
  ///
  /// Needs no sign-in. Sending the token anyway is worth it: the server then
  /// leaves out anyone the viewer has blocked, so the rail agrees with the
  /// wall underneath it.
  ///
  /// [limit] is 1–50 at the server; anything outside that is a 400, so it is
  /// clamped here rather than sent and refused.
  Future<List<PopularDestination>> popularDestinations({
    TripCategory category = TripCategory.all,
    int limit = 10,
  }) async {
    final body = await _client.get<List<dynamic>>(
      '/trips/popular-destinations',
      query: <String, dynamic>{
        'category': category.query,
        'limit': _railLimit(limit),
      },
    );
    return PopularDestination.listFrom(body);
  }

  /// The creators Home's ครีเอเตอร์ rail ranks, under one tab.
  ///
  /// Real people and AI Influencers in one ranking — `isAiCreator` on each
  /// row is what tells them apart. Replaces `GET /ai-influencers` for Home,
  /// which cannot answer per tab.
  Future<List<TopCreator>> topCreators({
    TripCategory category = TripCategory.all,
    int limit = 10,
  }) async {
    final body = await _client.get<List<dynamic>>(
      '/trips/top-creators',
      query: <String, dynamic>{
        'category': category.query,
        'limit': _railLimit(limit),
      },
    );
    return TopCreator.listFrom(body);
  }

  /// The window both rails accept. Outside it the server answers 400, and a
  /// rail that 400s is a rail that shows nothing — clamping is the kinder
  /// reading of a caller's bad number.
  static int _railLimit(int limit) => limit.clamp(1, 50);

  /// Every trip the signed-in traveller owns, at any visibility, newest
  /// first — drafts included.
  ///
  /// All three parameters are optional and additive: sending none returns the
  /// whole shelf, exactly as before they existed. [types] are OR'd, so
  /// `[content, puntok]` is the อัลบั้มของฉัน grid. A value the endpoint does
  /// not whitelist — an unknown type, `limit` outside 1–100 — fails the whole
  /// request with a `400`, so nothing here is invented client-side.
  ///
  /// Pagination is by offset: ask for [limit] at a time and walk [offset]
  /// forward until a page comes back shorter than asked for. A trip created
  /// mid-walk shifts the window by one, which is why the caller re-reads from
  /// zero on pull-to-refresh rather than patching.
  Future<List<TripListItem>> mine({
    List<TripType> types = const <TripType>[],
    int? limit,
    int? offset,
  }) async {
    final body = await _client.get<List<dynamic>>(
      '/trips/mine',
      query: <String, dynamic>{
        if (types.isNotEmpty) 'type': types.map((type) => type.wire).join(','),
        if (limit != null) 'limit': limit,
        if (offset != null) 'offset': offset,
      },
    );
    return TripListItem.listFrom(body);
  }

  /// Bookmarked trips, most recently saved first. Trips whose owner deleted
  /// them simply disappear from the list.
  Future<List<TripListItem>> saved() async {
    final body = await _client.get<List<dynamic>>('/trips/saved');
    return TripListItem.listFrom(body);
  }

  /// A full trip with its itinerary.
  ///
  /// Accommodations and expenses are not included — call [budget] for those.
  Future<ApiTrip> byId(String tripId) async {
    final body = await _client.get<Map<String, dynamic>>('/trips/$tripId');
    return ApiTrip.fromJson(Json.asMap(body));
  }

  /// The money view: totals by category and by day, plus every line item.
  Future<BudgetSummary> budget(String tripId) async {
    final body =
        await _client.get<Map<String, dynamic>>('/trips/$tripId/budget');
    return BudgetSummary.fromJson(Json.asMap(body));
  }

  /// This post's own content-check state. Owner only — a 404 means either
  /// the trip is not yours or it does not exist.
  ///
  /// Poll this every 3–5s while [Moderation.status] is
  /// [ModerationStatus.pending], then stop; polling is also what restarts a
  /// retry the server left due. Nothing to poll for once it is
  /// [ModerationStatus.reviewRequired] — that one waits on a person, so
  /// checking again only when the traveller reopens the post is enough.
  Future<Moderation> moderation(String tripId) async {
    final body =
        await _client.get<Map<String, dynamic>>('/trips/$tripId/moderation');
    return Moderation.fromJson(Json.asMap(body));
  }

  /// Asks a moderator to look again at a post [ModerationStatus.rejected]
  /// post — moves it to [ModerationStatus.reviewRequired]. [message] is the
  /// traveller's own note, optional, ≤ 1000 characters.
  ///
  /// 409 when the post is not rejected, or was already appealed — one appeal
  /// per revision; editing and resharing needs no appeal at all, it is
  /// simply checked again as new content.
  Future<Moderation> submitAppeal(String tripId, {String? message}) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips/$tripId/moderation/appeal',
      body: Json.compact(<String, dynamic>{'message': message}),
    );
    return Moderation.fromJson(Json.asMap(body));
  }

  /// Autosave. Every field is optional and only what you pass is touched.
  ///
  /// Two traps this signature cannot hide:
  ///
  ///  * the plan brief is rewritten *as a whole* if any of [travelStyles],
  ///    [pace] or [constraints] is present, so send all three or none;
  ///  * unknown fields are rejected outright, so never feed a response object
  ///    back in — pass named arguments.
  Future<ApiTrip> update(
    String tripId, {
    TripType? type,
    String? title,
    String? destination,
    DestinationPlace? destinationPlace,
    DateTime? startDate,
    DateTime? endDate,
    int? guestCount,
    int? durationDays,
    int? durationNights,
    PlanMode? planMode,
    List<TravelStyle>? travelStyles,
    TripIntensity? pace,
    List<TripConstraint>? constraints,
    double? budgetLimit,
    String? budgetCurrency,
    BudgetTier? budgetTier,
    List<String>? customStyles,
    List<String>? customTransport,
    List<String>? customConstraints,
    Patch<String>? linkedTripId,
    String? description,
    String? specialNotes,
    List<TripContentRequest>? contents,
    TripStatus? status,
    TripVisibility? visibility,
    bool? remixEnabled,
    RemixAudience? remixAudience,
  }) async {
    final body = await _client.patch<Map<String, dynamic>>(
      '/trips/$tripId',
      body: Json.compact(<String, dynamic>{
        'type': type?.wire,
        'title': title,
        'destination': destination,
        'destinationPlace': destinationPlace?.toJson(),
        'startDate': startDate == null ? null : Json.formatDate(startDate),
        'endDate': endDate == null ? null : Json.formatDate(endDate),
        'guestCount': guestCount,
        'durationDays': durationDays,
        'durationNights': durationNights,
        'planMode': planMode?.wire,
        'travelStyles': wireList(travelStyles),
        'pace': pace?.wire,
        'constraints': wireList(constraints),
        'budgetLimit': budgetLimit,
        'budgetCurrency': budgetCurrency,
        // The brief merges per key: send a list and it replaces that one, send
        // [] to clear it, leave it out and the server keeps what it has.
        'customStyles': customStyles,
        'customTransport': customTransport,
        'customConstraints': customConstraints,
        // Three states, not two: a uuid links, `Patch.clear()` unlinks, and
        // leaving it out keeps whatever the trip already points at — which is
        // what an autosave that only touched the title must do.
        'linkedTripId': linkedTripId,
        // The public blurb. `specialNotes` beside it is the owner's private
        // note — two columns on purpose, never the same text.
        'description': description,
        'budgetTier': budgetTier?.wire,
        'specialNotes': specialNotes,
        'contents': TripContentRequest.serializeAll(contents),
        'status': status?.wire,
        // The first switch to public stamps publishedAt; going private again
        // does not clear it.
        'visibility': visibility?.wire,
        // Independent toggles: a leftover `remixAudience` from before the
        // owner turned remix off is intentional — see `ApiTrip.remixAudience`.
        'remixEnabled': remixEnabled,
        'remixAudience': remixAudience?.wire,
      }),
    );
    return ApiTrip.fromJson(Json.asMap(body));
  }

  /// The post editor's own save — one call for both Save Draft and Share,
  /// first time and every time after.
  ///
  /// [postId] null is the first save: `POST /trips/posts` with an
  /// `Idempotency-Key` built from [idempotencyKey] (replaying the same key
  /// after a dropped request returns the same post, never a duplicate).
  /// [postId] set is every save after: `PUT /trips/posts/:postId`, no
  /// idempotency key needed. Neither sends `status` — the server derives it
  /// from [action]. `type` goes up only when [type] is given; left out, the
  /// server infers `content`.
  ///
  /// [action] decides what the server actually stores for [visibility]:
  /// `draft` forces it to private regardless of what is sent and remembers
  /// the sent value as `ApiTrip.draftVisibility` instead (so Save Draft on
  /// an already-shared post takes it down without losing the traveller's
  /// chosen visibility); `share` stores [visibility] as sent.
  ///
  /// [contents] replaces the whole set when sent — there is no per-item
  /// merge. Every other field left out keeps whatever the post already has;
  /// this is what lets `PostShareSettingsScreen`'s own save leave `contents`
  /// and `coverMediaId` untouched.
  Future<ApiTrip> savePost({
    String? postId,
    TripType? type,
    required PostSaveAction action,
    required TripVisibility visibility,
    String? title,
    String? destination,
    String? description,
    String? specialNotes,
    Patch<String>? coverMediaId,
    List<TripContentRequest>? contents,
    Patch<String>? linkedTripId,
    bool? remixEnabled,
    RemixAudience? remixAudience,
    int? guestCount,
    double? budgetLimit,
    String? budgetCurrency,
    List<TravelStyle>? travelStyles,
    List<String>? customStyles,
    String? idempotencyKey,
  }) async {
    final body = Json.compact(<String, dynamic>{
      'type': type?.wire,
      'action': action.wire,
      'visibility': visibility.wire,
      'title': title,
      'destination': destination,
      'description': description,
      'specialNotes': specialNotes,
      'coverMediaId': coverMediaId,
      'contents': TripContentRequest.serializeAll(contents),
      'linkedTripId': linkedTripId,
      'remixEnabled': remixEnabled,
      'remixAudience': remixAudience?.wire,
      'guestCount': guestCount,
      'budgetLimit': budgetLimit,
      'budgetCurrency': budgetCurrency,
      'travelStyles': wireList(travelStyles),
      'customStyles': customStyles,
    });
    final response = postId == null
        ? await _client.post<Map<String, dynamic>>(
            '/trips/posts',
            body: body,
            headers: idempotencyKey == null
                ? null
                : PlunoHeaders.idempotent(idempotencyKey),
          )
        : await _client.put<Map<String, dynamic>>(
            '/trips/posts/$postId',
            body: body,
          );
    return ApiTrip.fromJson(Json.asMap(response));
  }

  /// Deletes the trip and everything attached to it: days, stops, segments,
  /// media, expenses, accommodations.
  Future<void> delete(String tripId) => _client.delete<void>('/trips/$tripId');

  /// Saves a whole plan in one call — the only way to persist a generated
  /// draft, and equally the way to save a hand-built one.
  ///
  /// Pass an [idempotencyKey] minted per tap: replaying it returns the trip
  /// created the first time instead of a duplicate.
  Future<ApiTrip> createFromDraft(
    TripDraft draft, {
    String? idempotencyKey,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips/create',
      body: draft.toJson(),
      headers: idempotencyKey == null
          ? null
          : PlunoHeaders.idempotent(idempotencyKey),
    );
    return ApiTrip.fromJson(Json.asMap(body));
  }

  /// Asks the planner for an itinerary. **Nothing is saved** — pass
  /// `result.draft` to [createFromDraft] if the traveller keeps it.
  ///
  /// Rate limited to 30 an hour. Replaying an [idempotencyKey] within five
  /// minutes returns the same plan without paying for the model again.
  Future<PlanGenerationResult> generatePlan(
    PlanGenerationRequest request, {
    String? idempotencyKey,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips/plan/generate',
      body: request.toJson(),
      headers: idempotencyKey == null
          ? null
          : PlunoHeaders.idempotent(idempotencyKey),
      // The planner thinks for 10–30 seconds, and longer on a long trip or
      // when it has to repair its own answer. The client's usual 30s would
      // cut that off and look like a failure.
      receiveTimeout: const Duration(minutes: 3),
    );
    return PlanGenerationResult.fromJson(Json.asMap(body));
  }

  /// Which travel styles are worth offering for [destination], for the
  /// สไตล์การเที่ยว step.
  ///
  /// Needs no sign-in, and never fails over the model: an unreachable AI or
  /// an unknown place comes back with everything available. Answers for a
  /// place already asked about are served from the API's own 30-day cache, so
  /// only the first ask for a place is slow (1-3s, 8s at worst). Case and
  /// surrounding spaces do not matter.
  Future<StyleAvailability> styleAvailability(String destination) async {
    final body = await _client.get<Map<String, dynamic>>(
      '/trips/plan/style-availability',
      query: <String, dynamic>{'destination': destination},
    );
    return StyleAvailability.fromJson(Json.asMap(body));
  }

  /// Copies someone's trip into a private draft of your own.
  ///
  /// [startDate] and [endDate] go together, and the span has to match the
  /// source trip's length exactly. The destination cannot be changed.
  /// Remixing a stranger's private trip is the API's only 403.
  Future<RemixedTrip> remix(
    String sourceTripId, {
    required String title,
    DateTime? startDate,
    DateTime? endDate,
    int? travelerCount,
    bool? copyNotes,
    bool? copyBudget,
    String? idempotencyKey,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips/$sourceTripId/remix',
      body: Json.compact(<String, dynamic>{
        'title': title,
        'startDate': startDate == null ? null : Json.formatDate(startDate),
        'endDate': endDate == null ? null : Json.formatDate(endDate),
        'travelerCount': travelerCount,
        'copyNotes': copyNotes,
        'copyBudget': copyBudget,
      }),
      headers: idempotencyKey == null
          ? null
          : PlunoHeaders.idempotent(idempotencyKey),
    );
    return RemixedTrip.fromJson(Json.asMap(body));
  }

  /// Copies the picked stops of [sourceTripId] onto the staging shelf
  /// ("From Remix Trip") of [targetTripId], one of your own trips — not onto
  /// any day; the traveller drags them in later.
  ///
  /// [itemIds] are `days[].activities[].id` of the source (of a post's linked
  /// plan, when [sourceTripId] is a post): 1–200, no repeats. They land in the
  /// source's own order whatever order they are sent in, and a place already on
  /// the shelf is skipped. Counts as a remix — `remixCount` goes up.
  ///
  /// Mint [idempotencyKey] once per ตกลง and reuse it across retries: a replay
  /// to the same target copies nothing again. 400 on a bad body or source ==
  /// target, 403 when remix is not allowed, 404 when either trip is out of
  /// reach, 409 when the key was spent on another target, 422 for a post with
  /// no linked plan.
  Future<RemixedItems> remixItemsInto(
    String sourceTripId,
    String targetTripId, {
    required List<String> itemIds,
    required String idempotencyKey,
  }) async {
    final body = await _client.post<Map<String, dynamic>>(
      '/trips/$sourceTripId/remix/items/into/$targetTripId',
      body: <String, dynamic>{'itemIds': itemIds},
      headers: PlunoHeaders.idempotent(idempotencyKey),
    );
    return RemixedItems.fromJson(Json.asMap(body));
  }

  /// Bookmarks a trip: `204`, no body. Idempotent, and works on other
  /// people's trips whatever their visibility — nothing is copied out.
  /// The new count is not returned — re-read the trip for `isSaved`.
  Future<void> save(String tripId) =>
      _client.postNoContent('/trips/$tripId/save');

  Future<void> unsave(String tripId) =>
      _client.delete<void>('/trips/$tripId/save');

  /// Likes a trip. Idempotent; read `likeCount` back from the trip.
  Future<void> like(String tripId) =>
      _client.postNoContent('/trips/$tripId/like');

  Future<void> unlike(String tripId) =>
      _client.delete<void>('/trips/$tripId/like');
}
