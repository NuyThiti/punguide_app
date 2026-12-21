import 'package:flutter/foundation.dart';

import 'json.dart';
import 'media.dart';

/// A place as `GET /trips/popular-destinations` ranks it, for Home's
/// จุดหมายยอดนิยม rail.
///
/// Ranked server-side over the whole public catalogue under the tab that was
/// asked for, by `likeCount + saveCount + remixCount` of everything filed
/// under the place, ties broken by [tripCount]. The app used to derive this
/// rail by counting the one feed page it had cached, which ranked by how
/// often a place appeared rather than by how much anyone liked it.
@immutable
class PopularDestination {
  const PopularDestination({
    required this.destination,
    this.tripCount = 0,
    this.score = 0,
    this.coverImage,
    this.topTrip,
  });

  factory PopularDestination.fromJson(Map<String, dynamic> json) =>
      PopularDestination(
        destination: Json.requiredString(json, 'destination'),
        tripCount: Json.integer(json, 'tripCount') ?? 0,
        score: Json.integer(json, 'score') ?? 0,
        coverImage: Media.maybeFromJson(json['coverImage']),
        topTrip: RailTrip.maybeFromJson(json['topTrip']),
      );

  static List<PopularDestination> listFrom(Object? body) => Json.asMapList(body)
      .map(PopularDestination.fromJson)
      .toList(growable: false);

  /// The name the rail prints, grouped by the server case-insensitively.
  final String destination;

  /// How many trips are filed under it, which also breaks a tie on [score].
  final int tripCount;

  /// `likeCount + saveCount + remixCount` across the group.
  final int score;

  /// The cover of the most popular trip in the group that has one. Null when
  /// nothing under this place carries a photo yet.
  final Media? coverImage;

  /// The trip that cover came from. Not drawn today — the card opens a
  /// filtered feed for the place rather than one trip — but it is what makes
  /// the cover traceable to something real.
  final RailTrip? topTrip;
}

/// A creator as `GET /trips/top-creators` ranks them, for Home's
/// ครีเอเตอร์ยอดนิยม / Ai ครีเอเตอร์ rail.
///
/// Both kinds of account come back together, real people and AI Influencers,
/// ordered by the same score — [isAiCreator] is the only thing that tells
/// them apart, and it is what puts the sparkle on the avatar.
@immutable
class TopCreator {
  const TopCreator({
    required this.userId,
    required this.name,
    this.username,
    this.avatarUrl,
    this.isAiCreator = false,
    this.tagline,
    this.tripCount = 0,
    this.score = 0,
    this.coverImage,
    this.topTrip,
  });

  factory TopCreator.fromJson(Map<String, dynamic> json) => TopCreator(
        userId: Json.requiredString(json, 'userId'),
        name: Json.requiredString(json, 'name'),
        username: Json.string(json, 'username'),
        avatarUrl: Json.string(json, 'avatarUrl'),
        isAiCreator: Json.boolean(json, 'isAiCreator'),
        tagline: Json.string(json, 'tagline'),
        tripCount: Json.integer(json, 'tripCount') ?? 0,
        score: Json.integer(json, 'score') ?? 0,
        coverImage: Media.maybeFromJson(json['coverImage']),
        topTrip: RailTrip.maybeFromJson(json['topTrip']),
      );

  static List<TopCreator> listFrom(Object? body) =>
      Json.asMapList(body).map(TopCreator.fromJson).toList(growable: false);

  /// What `GET /users/:userId` is keyed by, which is where the card goes.
  final String userId;
  final String name;
  final String? username;
  final String? avatarUrl;

  /// An AI Influencer rather than a person. Nothing to do with which tab is
  /// up: an Ai ทริป cut can be full of real people who used the wizard, and
  /// ทั้งหมด can carry an Influencer at the top.
  final bool isAiCreator;

  /// The line under the name — "สายคาเฟ่" and the like. Only AI Influencers
  /// have one, so the chip is hidden rather than guessed at when it is null.
  final String? tagline;

  final int tripCount;
  final int score;

  /// Their most popular trip's cover in this tab, which backs the card.
  final Media? coverImage;
  final RailTrip? topTrip;
}

/// The thumbnail of a trip, as the two rails nest it under `topTrip`.
///
/// Deliberately not a [TripListItem]: this shape carries three keys, and
/// reading it as a feed row would invent a status, a schedule and a budget
/// the server never sent.
@immutable
class RailTrip {
  const RailTrip({required this.id, required this.title, this.coverImage});

  factory RailTrip.fromJson(Map<String, dynamic> json) => RailTrip(
        id: Json.requiredString(json, 'id'),
        title: Json.requiredString(json, 'title'),
        coverImage: Media.maybeFromJson(json['coverImage']),
      );

  static RailTrip? maybeFromJson(Object? value) {
    if (value is! Map) return null;
    final json = Json.asMap(value);
    return json.isEmpty ? null : RailTrip.fromJson(json);
  }

  final String id;
  final String title;
  final Media? coverImage;
}
