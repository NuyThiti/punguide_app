import 'dart:math' as math;

import 'trip_content.dart';
import 'package:flutter/foundation.dart';

import 'activity.dart';
import 'day.dart';
import 'destination_place.dart';
import 'enums.dart';
import 'json.dart';
import 'media.dart';
import 'schedule.dart';

/// The preference brief behind a trip, echoed back exactly as it was sent —
/// good for rendering chips under the title.
///
/// Head count, budget tier, budget cap and dates are *not* here; they have
/// their own columns on the trip.
@immutable
class TripPlanBrief {
  const TripPlanBrief({
    this.styles = const <TravelStyle>[],
    this.customStyles = const <String>[],
    this.intensity,
    this.transport = const <TransportMode>[],
    this.customTransport = const <String>[],
    this.constraints = const <TripConstraint>[],
    this.customConstraints = const <String>[],
    this.groupType,
  });

  factory TripPlanBrief.fromJson(Map<String, dynamic> json) => TripPlanBrief(
        styles: parseEnumList(json['styles'], TravelStyle.from),
        customStyles: Json.stringList(json, 'customStyles'),
        intensity: TripIntensity.from(json['intensity']),
        transport: parseEnumList(json['transport'], TransportMode.from),
        customTransport: Json.stringList(json, 'customTransport'),
        constraints: parseEnumList(json['constraints'], TripConstraint.from),
        customConstraints: Json.stringList(json, 'customConstraints'),
        groupType: GroupType.from(json['groupType']),
      );

  static TripPlanBrief? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    if (json.isEmpty) return null;
    return TripPlanBrief.fromJson(json);
  }

  final List<TravelStyle> styles;
  final List<String> customStyles;
  final TripIntensity? intensity;
  final List<TransportMode> transport;
  final List<String> customTransport;
  final List<TripConstraint> constraints;
  final List<String> customConstraints;
  final GroupType? groupType;
}

/// Whoever made the trip, as shown on a feed card.
@immutable
class TripCreator {
  const TripCreator({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.isAiCreator = false,
  });

  factory TripCreator.fromJson(Map<String, dynamic> json) => TripCreator(
        id: Json.requiredString(json, 'id'),
        name: Json.requiredString(json, 'name'),
        avatarUrl: Json.string(json, 'avatarUrl'),
        isAiCreator: Json.boolean(json, 'isAiCreator'),
      );

  static TripCreator? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    if (json.isEmpty) return null;
    return TripCreator.fromJson(json);
  }

  final String id;

  /// Falls back to the username when the account has no display name.
  final String name;
  final String? avatarUrl;

  /// The account itself is an AI Influencer — there is no person behind it.
  /// Absent means a human: a server that predates the column, or a plain
  /// account, both read false.
  ///
  /// Not the same thing as [TripListItem.isAiGenerated], which is about the
  /// *post*. A human can repost nothing of the kind, and an AI account's own
  /// rows carry both.
  final bool isAiCreator;
}

/// The owner of a full trip, with the head count the plan was built for.
@immutable
class TripCustomer {
  const TripCustomer({
    required this.id,
    required this.name,
    required this.groupSize,
    this.avatarUrl,
    this.isAiCreator = false,
  });

  factory TripCustomer.fromJson(Map<String, dynamic> json) => TripCustomer(
        id: Json.requiredString(json, 'id'),
        name: Json.requiredString(json, 'name'),
        avatarUrl: Json.string(json, 'avatarUrl'),
        groupSize: Json.integer(json, 'groupSize') ?? 1,
        isAiCreator: Json.boolean(json, 'isAiCreator'),
      );

  static TripCustomer? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    if (json.isEmpty) return null;
    return TripCustomer.fromJson(json);
  }

  final String id;
  final String name;
  final String? avatarUrl;

  /// The trip's `numPeople`.
  final int groupSize;

  /// [TripCreator.isAiCreator], under the name `GET /trips/:id` gives the
  /// owner. Same flag, same meaning — only the key around it differs.
  final bool isAiCreator;
}

/// The plan a post hangs off, trimmed to what the row under the post needs.
///
/// Absent from a response means "no plan to show", and deliberately covers
/// three cases at once: nothing was linked, the plan was deleted, or the
/// reader is not the owner and the plan is still private. Linking is not
/// publishing — a public post can point at a draft only its author can open.
@immutable
class LinkedTrip {
  const LinkedTrip({
    required this.id,
    required this.title,
    required this.schedule,
    required this.placeCount,
    this.coverImage,
  });

  factory LinkedTrip.fromJson(Map<String, dynamic> json) => LinkedTrip(
        id: Json.requiredString(json, 'id'),
        title: Json.requiredString(json, 'title'),
        schedule: Schedule.fromJson(Json.asMap(json['schedule'])),
        placeCount: Json.integer(json, 'placeCount') ?? 0,
        coverImage: Media.maybeFromJson(json['coverImage']),
      );

  static LinkedTrip? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    if (json.isEmpty) return null;
    return LinkedTrip.fromJson(json);
  }

  final String id;
  final String title;
  final Schedule schedule;
  final int placeCount;
  final Media? coverImage;
}

/// A head count fit to divide by: anything missing, zero or negative reads
/// as one person. A card must never divide a price by nothing.
int _heads(int? value) => value == null || value < 1 ? 1 : value;

/// A trip as it appears in a list: the feed, "my trips", and saved trips.
///
/// Deliberately light — no days, no gallery. Open the card, then fetch the
/// full trip.
@immutable
class TripListItem {
  final TripType type;
  const TripListItem({
    this.type = TripType.planTrip,
    required this.id,
    required this.title,
    required this.destination,
    required this.status,
    required this.schedule,
    required this.totalBudget,
    this.guestCount = 1,
    required this.tags,
    this.budgetCurrency,
    this.placeCount = 0,
    this.description,
    required this.isSaved,
    required this.isLiked,
    required this.likeCount,
    required this.remixCount,
    this.saveCount = 0,
    this.commentCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.destinationPlace,
    this.budgetLimit,
    this.budgetTier,
    this.coverImage,
    this.creator,
    this.distanceKm,
    this.linkedTrip,
    this.moderation,
    this.planMode,
    this.isAiGenerated = false,
  });

  factory TripListItem.fromJson(Map<String, dynamic> json) {
    final place = DestinationPlace.maybeFromJson(json['destinationPlace']);

    return TripListItem(
      type: TripType.from(json['type']),
      id: Json.requiredString(json, 'id'),
      title: Json.requiredString(json, 'title'),
      destination: Json.requiredString(json, 'destination'),
      destinationPlace: place,
      status: TripStatus.from(json['status']) ?? TripStatus.draft,
      schedule: Schedule.fromJson(Json.asMap(json['schedule'])),
      budgetLimit: Json.number(json, 'budgetLimit'),
      totalBudget: Json.number(json, 'totalBudget') ?? 0,
      guestCount: _heads(Json.integer(json, 'guestCount')),
      budgetTier: BudgetTier.from(json['budgetTier']),
      tags: Json.stringList(json, 'tags'),
      coverImage: Media.maybeFromJson(json['coverImage']),
      budgetCurrency: Json.string(json, 'budgetCurrency'),
      placeCount: Json.integer(json, 'placeCount') ?? 0,
      description: Json.string(json, 'description'),
      isSaved: Json.boolean(json, 'isSaved'),
      isLiked: Json.boolean(json, 'isLiked'),
      likeCount: Json.integer(json, 'likeCount') ?? 0,
      remixCount: Json.integer(json, 'remixCount') ?? 0,
      saveCount: Json.integer(json, 'saveCount') ?? 0,
      commentCount: Json.integer(json, 'commentCount') ?? 0,
      creator: TripCreator.maybeFromJson(json['creator']),
      // Only present when the request carried both `lat` and `lng`, so absent
      // is "unknown" rather than zero.
      //
      // Taken as sent, including on a post, which has no `destinationPlace`
      // of its own: since 2026-10-04 the server measures those from the
      // nearest located section of their `contents` instead. The client used
      // to drop a distance that came without a resolved place, because that
      // was how the `20015` the server sent for every post reached the cards
      // — guarding it now would throw away the real figure.
      distanceKm: Json.number(json, 'distanceKm'),
      linkedTrip: LinkedTrip.maybeFromJson(json['linkedTrip']),
      moderation: Moderation.maybeFromJson(json['moderation']),
      planMode: PlanMode.from(json['planMode']),
      isAiGenerated: Json.boolean(json, 'isAiGenerated'),
      createdAt: Json.timestamp(json, 'createdAt') ?? DateTime.now(),
      updatedAt: Json.timestamp(json, 'updatedAt') ?? DateTime.now(),
    );
  }

  static List<TripListItem> listFrom(Object? value) =>
      Json.asMapList(value).map(TripListItem.fromJson).toList(growable: false);

  final String id;
  final String title;
  final String destination;
  final DestinationPlace? destinationPlace;
  final TripStatus status;

  /// Where this row sits in the content check — **only `GET /trips/mine`
  /// sends it**, and only to the owner. Null everywhere else (the feed,
  /// search, saved, ไปกัน), and null on a draft that has never been shared,
  /// which is why a badge keyed on it lights up on the owner's own walls and
  /// nowhere else without any caller having to say so.
  final Moderation? moderation;
  final Schedule schedule;

  /// The cap the planner set, in THB. Absent means no budget was set — which
  /// is different from a budget of zero.
  final double? budgetLimit;

  /// ISO 4217. **Absent means THB** — the server never backfilled a currency
  /// onto trips whose owner did not choose one, and the stored amounts were
  /// always baht.
  final String? budgetCurrency;

  /// What the plan actually adds up to — the **whole trip**, every head and
  /// every night, not one person's share. Divide by [guestCount] before
  /// printing anything labelled "ต่อคน".
  final double totalBudget;

  /// How many people the plan was costed for, never below 1.
  ///
  /// The same number `GET /trips/:id` sends as `guestCount` and reads back as
  /// [TripCustomer.groupSize], so a card and the open trip divide by the same
  /// figure. Absent — an older API, or an older cached row — means 1, which
  /// prints the total unchanged rather than a wrong share.
  final int guestCount;
  final BudgetTier? budgetTier;

  /// Stops filed under a day on a plan, or located sections on a post. A trip
  /// with nothing in it answers 0, so a card can print it without a fallback.
  ///
  /// A plan's staging shelf — stops not yet on a day — is **not** counted.
  final int placeCount;

  /// The post's blurb, so a card can print it without opening the trip.
  final String? description;

  /// `styles` and `customStyles`, already merged for display.
  final List<String> tags;
  final Media? coverImage;

  /// Always false for an anonymous caller, even on a trip the user did save.
  final bool isSaved;
  final bool isLiked;
  final int likeCount;

  /// How many trips were remixed from this one.
  final int remixCount;

  /// How many accounts have bookmarked it. 0 from a server that predates the
  /// field.
  final int saveCount;

  /// Every comment under the trip, replies included.
  final int commentCount;
  final TripCreator? creator;

  /// Straight-line kilometres from the `lat`/`lng` the feed was asked for, as
  /// the server measured them. Null unless both were sent — and null, never 0,
  /// for a trip with no resolved destination.
  final double? distanceKm;

  /// The plan a post was synced to (`linkedTripId`), the same shape as on
  /// `GET /trips/:id`. Absent when the post links nothing **or** the viewer
  /// may not see that plan — either way there is no plan card to draw.
  final LinkedTrip? linkedTrip;

  /// How the plan was made: the AI wizard, by hand, or remixed. Null on a
  /// post, and on any plan the server stored before it grew the column — so
  /// null is "unknown", never "made by hand".
  final PlanMode? planMode;

  /// An AI Influencer wrote this post. **The badge keyed on this one is not
  /// optional** — a reader has to be able to tell that nobody went anywhere.
  ///
  /// Three AI flags meet on a card and none of them stands in for another:
  /// this is the *post*, [TripCreator.isAiCreator] is the *account*, and
  /// `planMode == PlanMode.ai` is a real person who used the wizard. Absent
  /// reads false everywhere, so an older server simply shows no badge.
  final bool isAiGenerated;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Echoes a save/unsave the server has accepted locally.
  ///
  /// `POST /trips/:id/save` returns nothing, so a list that wants to show the
  /// new bookmark state without re-reading the whole feed patches the one row.
  /// [saveCount] moves with it, and only when the flag actually changes — the
  /// same rule the server counts by.
  TripListItem withSaved(bool saved) => TripListItem(
        type: type,
        id: id,
        title: title,
        destination: destination,
        destinationPlace: destinationPlace,
        status: status,
        schedule: schedule,
        budgetLimit: budgetLimit,
        totalBudget: totalBudget,
        guestCount: guestCount,
        budgetTier: budgetTier,
        tags: tags,
        budgetCurrency: budgetCurrency,
        placeCount: placeCount,
        description: description,
        coverImage: coverImage,
        isSaved: saved,
        isLiked: isLiked,
        likeCount: likeCount,
        remixCount: remixCount,
        saveCount: saved == isSaved
            ? saveCount
            : math.max(0, saveCount + (saved ? 1 : -1)),
        commentCount: commentCount,
        creator: creator,
        distanceKm: distanceKm,
        linkedTrip: linkedTrip,
        moderation: moderation,
        planMode: planMode,
        isAiGenerated: isAiGenerated,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

/// Where a shared post or plan sits in the three-stage content check that
/// runs after Share (or any visibility-changing PATCH) — rules, AI safety,
/// then AI travel relevance. Owner-only: nobody else ever receives this, and
/// nobody else can see the content at all until [status] is [approved].
///
/// The same shape answers three places: nested as `ApiTrip.moderation`
/// (then [contentId] and [visibility] are null — the trip already carries
/// its own), `GET /trips/:id/moderation` and `POST .../appeal` (both carry
/// every field), and the `moderation` key of a `422 CONTENT_REJECTED` error
/// body from `POST/PUT /trips/posts` — see [ApiException.moderation].
@immutable
class Moderation {
  const Moderation({
    required this.status,
    this.reasonCode,
    this.message,
    this.requestedVisibility,
    this.canAppeal = false,
    this.moderatedAt,
    this.contentId,
    this.visibility,
  });

  factory Moderation.fromJson(Map<String, dynamic> json) => Moderation(
        status:
            ModerationStatus.from(json['status']) ?? ModerationStatus.pending,
        reasonCode: Json.string(json, 'reasonCode'),
        // English fallback copy — the app translates [reasonCode] instead
        // wherever it can, falling back to this only for a code it does not
        // yet recognise.
        message: Json.string(json, 'message'),
        requestedVisibility: TripVisibility.from(json['requestedVisibility']),
        canAppeal: Json.boolean(json, 'canAppeal'),
        moderatedAt: Json.timestamp(json, 'moderatedAt'),
        contentId: Json.string(json, 'contentId'),
        visibility: TripVisibility.from(json['visibility']),
      );

  static Moderation? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    if (json.isEmpty) return null;
    return Moderation.fromJson(json);
  }

  final ModerationStatus status;
  final String? reasonCode;
  final String? message;

  /// The audience the owner actually picked, held here until [status] turns
  /// [ModerationStatus.approved] — the trip's own `visibility` stays private
  /// until then regardless of what was sent.
  final TripVisibility? requestedVisibility;

  /// Whether a **rejected** post may still be appealed — true only once, and
  /// only while [status] is [ModerationStatus.rejected]; a post already
  /// appealed moves to [ModerationStatus.reviewRequired], where this is
  /// meaningless.
  final bool canAppeal;

  /// When the current [status] was decided. Null while [pending].
  final DateTime? moderatedAt;

  /// Only set by `GET /trips/:id/moderation` and the appeal response.
  final String? contentId;

  /// The trip's *actual* visibility right now — only set by
  /// `GET /trips/:id/moderation` and the appeal response, since the nested
  /// `ApiTrip.moderation` already sits beside `ApiTrip.visibility`.
  final TripVisibility? visibility;
}

/// A full trip, including its itinerary.
///
/// Accommodations and expenses are *not* here — read them from
/// `GET /trips/:id/budget`.
@immutable
class ApiTrip {
  final TripType type;
  final List<TripContent> contents;
  const ApiTrip({
    this.type = TripType.planTrip,
    this.contents = const [],
    required this.id,
    required this.ownerId,
    required this.title,
    required this.destination,
    required this.status,
    required this.schedule,
    required this.totalBudget,
    required this.visibility,
    required this.remixCount,
    required this.mediaSummary,
    required this.isSaved,
    required this.isLiked,
    required this.likeCount,
    this.saveCount = 0,
    this.commentCount = 0,
    required this.days,
    required this.createdAt,
    required this.updatedAt,
    this.destinationPlace,
    this.budgetLimit,
    this.budgetTier,
    this.planMode,
    this.brief,
    this.customer,
    this.sourceTripId,
    this.publishedAt,
    this.coverImage,
    this.specialNotes,
    this.guestCount,
    this.budgetCurrency,
    this.placeCount = 0,
    this.linkedTrip,
    this.description,
    this.remixEnabled = true,
    this.remixAudience = RemixAudience.everyone,
    this.canRemix,
    this.draftVisibility,
    this.moderation,
    this.isAiGenerated = false,
  });

  factory ApiTrip.fromJson(Map<String, dynamic> json) => ApiTrip(
        type: TripType.from(json['type']),
        contents: TripContent.listFrom(json['contents']),
        id: Json.requiredString(json, 'id'),
        ownerId: Json.requiredString(json, 'ownerId'),
        title: Json.requiredString(json, 'title'),
        destination: Json.requiredString(json, 'destination'),
        destinationPlace:
            DestinationPlace.maybeFromJson(json['destinationPlace']),
        status: TripStatus.from(json['status']) ?? TripStatus.draft,
        schedule: Schedule.fromJson(Json.asMap(json['schedule'])),
        budgetLimit: Json.number(json, 'budgetLimit'),
        totalBudget: Json.number(json, 'totalBudget') ?? 0,
        budgetTier: BudgetTier.from(json['budgetTier']),
        planMode: PlanMode.from(json['planMode']),
        brief: TripPlanBrief.maybeFromJson(json['brief']),
        customer: TripCustomer.maybeFromJson(json['customer']),
        visibility:
            TripVisibility.from(json['visibility']) ?? TripVisibility.private,
        remixCount: Json.integer(json, 'remixCount') ?? 0,
        sourceTripId: Json.string(json, 'sourceTripId'),
        publishedAt: Json.timestamp(json, 'publishedAt'),
        coverImage: Media.maybeFromJson(json['coverImage']),
        // Owner-only: someone opening a public trip gets no key at all, so
        // null here means "not mine to read", not "the writer left it blank".
        specialNotes: Json.string(json, 'specialNotes'),
        description: Json.string(json, 'description'),
        guestCount: Json.integer(json, 'guestCount'),
        budgetCurrency: Json.string(json, 'budgetCurrency'),
        placeCount: Json.integer(json, 'placeCount') ?? 0,
        linkedTrip: LinkedTrip.maybeFromJson(json['linkedTrip']),
        // Every trip predating this field was backfilled server-side to
        // these same defaults, so a trip read before the server catches up
        // (or a stale local cache) reads the same way.
        remixEnabled: Json.boolean(json, 'remixEnabled', fallback: true),
        remixAudience: RemixAudience.from(json['remixAudience']),
        canRemix: json['canRemix'] is bool ? json['canRemix'] as bool : null,
        // Owner-only, and only ever set once a shared post has been saved as
        // a draft again — absent means "never" either way.
        draftVisibility: TripVisibility.from(json['draftVisibility']),
        // Owner-only, and only present once the content has actually been
        // submitted (Share, or a visibility-changing PATCH) — absent on a
        // draft that has never been shared.
        moderation: Moderation.maybeFromJson(json['moderation']),
        isAiGenerated: Json.boolean(json, 'isAiGenerated'),
        mediaSummary: MediaSummary.fromJson(Json.asMap(json['mediaSummary'])),
        isSaved: Json.boolean(json, 'isSaved'),
        isLiked: Json.boolean(json, 'isLiked'),
        likeCount: Json.integer(json, 'likeCount') ?? 0,
        saveCount: Json.integer(json, 'saveCount') ?? 0,
        commentCount: Json.integer(json, 'commentCount') ?? 0,
        days: ItineraryDay.listFrom(json['days']),
        createdAt: Json.timestamp(json, 'createdAt') ?? DateTime.now(),
        updatedAt: Json.timestamp(json, 'updatedAt') ?? DateTime.now(),
      );

  final String id;
  final String ownerId;
  final String title;
  final String destination;
  final DestinationPlace? destinationPlace;
  final TripStatus status;
  final Schedule schedule;
  final double? budgetLimit;

  /// ISO 4217. **Absent means THB** — trips whose owner never chose a currency
  /// were not backfilled, and their amounts were always baht.
  final String? budgetCurrency;

  /// The head count the plan was built for, echoed back at the top level so a
  /// `type: content` post — which has no `customer` — can read it too.
  final int? guestCount;

  /// Stops on a day, or located sections on a post. Never absent — 0 means
  /// empty. A plan's unscheduled staging shelf is not counted.
  final int placeCount;

  /// The plan this post points at, when there is one the reader may see.
  final LinkedTrip? linkedTrip;

  /// The trip's own prose. **Owner only**: the public response leaves it out
  /// on purpose, since it often carries personal notes (allergies, mobility,
  /// small children).
  ///
  /// Not the post's blurb — that is [description], which everyone sees.
  final String? specialNotes;

  /// The blurb under the post's name, written for whoever reads it. Absent
  /// when none was written.
  final String? description;

  /// Whether other travellers may remix this trip at all — the "เปิดให้
  /// remix" toggle. Scoped further by [remixAudience] when it's on.
  final bool remixEnabled;

  /// Who [remixEnabled] actually lets in: everyone who can see the trip,
  /// only the owner's followers, or only someone arriving via its share
  /// link. Independent of [TripVisibility] — that controls who sees the
  /// trip at all, this controls who among them may copy it.
  final RemixAudience remixAudience;

  /// Whether **this viewer** may remix it right now — the server's own answer
  /// from [remixEnabled], [remixAudience], sign-in and follows. Decides
  /// whether Remix Trip shows. False on a `link`-audience trip opened by id
  /// (remix belongs to the share page there) and on a post with no plan.
  ///
  /// Null when the server did not say (one older than the field): the page
  /// then offers Remix as it always did, and the call itself is the judge.
  final bool? canRemix;

  /// The visibility a post was saved with the last time it was saved as a
  /// draft — set when Save Draft takes an already-shared post down (forcing
  /// [visibility] to private) so the dropdown has something truthful to
  /// restore to besides the now-forced value. Null for a post that has
  /// never been saved as a draft after being shared, including one that was
  /// never shared at all.
  final TripVisibility? draftVisibility;

  /// The post's own content-check state — owner-only, and absent on a draft
  /// that has never been submitted. See [Moderation].
  final Moderation? moderation;

  final double totalBudget;
  final BudgetTier? budgetTier;

  /// Absent on trips that predate the column.
  final PlanMode? planMode;

  /// [TripListItem.isAiGenerated] for the open trip: an AI Influencer wrote
  /// it. The owner is then in [customer], whose `isAiCreator` says the same
  /// of the account.
  final bool isAiGenerated;

  /// Absent when the planner filled in no preferences at all.
  final TripPlanBrief? brief;
  final TripCustomer? customer;
  final TripVisibility visibility;
  final int remixCount;

  /// Set when this trip is itself a remix of another.
  final String? sourceTripId;

  /// Stamped the first time the trip goes public, and never cleared.
  final DateTime? publishedAt;
  final Media? coverImage;
  final MediaSummary mediaSummary;
  final bool isSaved;
  final bool isLiked;
  final int likeCount;

  /// How many accounts have bookmarked it.
  final int saveCount;

  /// Every comment under the trip, replies included.
  final int commentCount;

  /// Ordered by day number; empty, never null, before an itinerary exists.
  final List<ItineraryDay> days;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPublic => visibility == TripVisibility.public;
}

/// The trip a remix was copied from.
@immutable
class SourceTripRef {
  const SourceTripRef({
    required this.id,
    required this.title,
    required this.ownerId,
    this.ownerDisplayName,
  });

  factory SourceTripRef.fromJson(Map<String, dynamic> json) => SourceTripRef(
        id: Json.requiredString(json, 'id'),
        title: Json.requiredString(json, 'title'),
        ownerId: Json.requiredString(json, 'ownerId'),
        ownerDisplayName: Json.string(json, 'ownerDisplayName'),
      );

  static SourceTripRef? maybeFromJson(Object? value) =>
      value is Map ? SourceTripRef.fromJson(Json.asMap(value)) : null;

  final String id;
  final String title;
  final String ownerId;
  final String? ownerDisplayName;
}

/// The result of remixing a trip: a private draft of your own.
///
/// A narrower shape than [ApiTrip] — no budget, media, or schedule. Fetch the
/// new trip by [id] for the full picture.
@immutable
class RemixedTrip {
  const RemixedTrip({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.status,
    required this.visibility,
    required this.days,
    required this.createdAt,
    this.planMode,
    this.sourceTrip,
  });

  factory RemixedTrip.fromJson(Map<String, dynamic> json) => RemixedTrip(
        id: Json.requiredString(json, 'id'),
        ownerId: Json.requiredString(json, 'ownerId'),
        title: Json.requiredString(json, 'title'),
        planMode: PlanMode.from(json['planMode']),
        status: TripStatus.from(json['status']) ?? TripStatus.draft,
        visibility:
            TripVisibility.from(json['visibility']) ?? TripVisibility.private,
        sourceTrip: SourceTripRef.maybeFromJson(json['sourceTrip']),
        days: ItineraryDay.listFrom(json['days']),
        createdAt: Json.timestamp(json, 'createdAt') ?? DateTime.now(),
      );

  final String id;
  final String ownerId;
  final String title;

  /// Always [PlanMode.remixed].
  final PlanMode? planMode;
  final TripStatus status;
  final TripVisibility visibility;
  final SourceTripRef? sourceTrip;

  /// Days and stops carry brand-new ids.
  final List<ItineraryDay> days;
  final DateTime createdAt;
}

/// `POST /trips/:sourceTripId/remix/items/into/:targetTripId` — picked stops
/// copied onto the target trip's staging shelf ("From Remix Trip"), not onto
/// any day.
@immutable
class RemixedItems {
  const RemixedItems({
    required this.id,
    required this.title,
    required this.replayed,
    required this.addedItemIds,
    required this.skippedItemIds,
    required this.stagedItems,
    this.sourceTrip,
  });

  factory RemixedItems.fromJson(Map<String, dynamic> json) => RemixedItems(
        id: Json.requiredString(json, 'id'),
        title: Json.string(json, 'title') ?? '',
        replayed: Json.boolean(json, 'replayed'),
        addedItemIds: Json.stringList(json, 'addedItemIds'),
        skippedItemIds: Json.stringList(json, 'skippedItemIds'),
        stagedItems: Activity.listFrom(json['stagedItems']),
        sourceTrip: SourceTripRef.maybeFromJson(json['sourceTrip']),
      );

  /// The **target** trip.
  final String id;
  final String title;

  /// A retry with an Idempotency-Key already spent on this target: nothing was
  /// copied this time, and [addedItemIds] / [skippedItemIds] are empty.
  final bool replayed;

  /// The new stops' ids on the target.
  final List<String> addedItemIds;

  /// **Source** stop ids left out because that place already sits on the
  /// target's shelf.
  final List<String> skippedItemIds;

  /// The target's whole shelf after the copy, in shelf order.
  final List<Activity> stagedItems;

  /// The plan that was copied from — a post's linked plan when remixing a post.
  final SourceTripRef? sourceTrip;
}
