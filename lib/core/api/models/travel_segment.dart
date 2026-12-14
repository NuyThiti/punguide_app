import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'json.dart';

/// One calculated leg between two consecutive stops.
///
/// A day with `n` stops has `n - 1` segments, and a day with one or none has an
/// empty list rather than a missing key.
///
/// Match a segment to the gap between two cards by [fromPlaceId]/[toPlaceId],
/// never by index: a failed or missing segment does not shift the others.
@immutable
class TravelSegment {
  const TravelSegment({
    required this.id,
    required this.dayId,
    required this.fromPlaceId,
    required this.toPlaceId,
    required this.order,
    required this.travelMode,
    this.travelModeSource = TravelModeSource.auto,
    required this.routeStatus,
    this.failureReason,
    this.durationSeconds,
    this.durationMinutes,
    this.distanceMeters,
    this.distanceKilometers,
    this.calculatedAt,
  });

  factory TravelSegment.fromJson(Map<String, dynamic> json) => TravelSegment(
        id: Json.requiredString(json, 'id'),
        dayId: Json.requiredString(json, 'dayId'),
        fromPlaceId: Json.requiredString(json, 'fromPlaceId'),
        toPlaceId: Json.requiredString(json, 'toPlaceId'),
        order: Json.integer(json, 'order') ?? 0,
        travelMode: TravelMode.from(json['travelMode']) ?? TravelMode.drive,
        // Older servers never sent it, and every leg they made was theirs.
        travelModeSource: TravelModeSource.from(json['travelModeSource']) ??
            TravelModeSource.auto,
        routeStatus:
            RouteStatus.from(json['routeStatus']) ?? RouteStatus.failed,
        failureReason: RouteFailureReason.from(json['failureReason']),
        durationSeconds: Json.integer(json, 'durationSeconds'),
        durationMinutes: Json.integer(json, 'durationMinutes'),
        distanceMeters: Json.integer(json, 'distanceMeters'),
        distanceKilometers: Json.number(json, 'distanceKilometers'),
        calculatedAt: Json.timestamp(json, 'calculatedAt'),
      );

  static List<TravelSegment> listFrom(Object? value) =>
      Json.asMapList(value).map(TravelSegment.fromJson).toList(growable: false);

  static TravelSegment? maybeFromJson(Object? value) =>
      value is Map ? TravelSegment.fromJson(Json.asMap(value)) : null;

  final String id;
  final String dayId;

  /// The **itinerary item** id of the origin stop — not a `places.id`, and not
  /// a Google place id, despite the name.
  final String fromPlaceId;

  /// The itinerary item id of the destination stop.
  final String toPlaceId;

  /// The leg between stops `n` and `n + 1` has `order == n`.
  final int order;

  /// The mode actually routed — never "AUTO". When the server picks, it falls
  /// back (transit → drive, a long walk → drive) until one works; when the
  /// traveller picks, it does not, and a failure stays [RouteStatus.failed].
  final TravelMode travelMode;
  final TravelModeSource travelModeSource;
  final RouteStatus routeStatus;

  /// Why a failed leg failed; null on a calculated one, and on failures from
  /// servers older than the field.
  final RouteFailureReason? failureReason;

  /// All four measures are null together when [routeStatus] is
  /// [RouteStatus.failed] — the provider was down, or a stop has no coordinates.
  final int? durationSeconds;
  final int? durationMinutes;
  final int? distanceMeters;
  final double? distanceKilometers;
  final DateTime? calculatedAt;

  bool get isCalculated => routeStatus == RouteStatus.calculated;

  bool get hasFailed => routeStatus == RouteStatus.failed;

  /// A stop has no location, so no mode can route the leg.
  bool get lacksCoordinates =>
      hasFailed && failureReason == RouteFailureReason.noCoordinates;

  /// The provider found no route in [travelMode]; another mode might.
  bool get hasNoRoute =>
      hasFailed && failureReason == RouteFailureReason.noRoute;

  /// Worth `POST /trips/:tripId/travel-segments/retry`: the provider failed,
  /// or an older server did not say why. A missing location or a mode with no
  /// route fails the same way again, and the server skips the latter anyway.
  bool get isRetryable =>
      hasFailed &&
      failureReason != RouteFailureReason.noCoordinates &&
      failureReason != RouteFailureReason.noRoute;

  /// The server chose [travelMode]; worth a small "แนะนำ" mark.
  bool get isRecommended => travelModeSource == TravelModeSource.auto;
}

/// The result of `POST /routes/calculate`.
@immutable
class RouteCalculation {
  const RouteCalculation({
    required this.travelMode,
    this.durationSeconds,
    this.durationMinutes,
    this.distanceMeters,
    this.distanceKilometers,
    this.calculatedAt,
  });

  factory RouteCalculation.fromJson(Map<String, dynamic> json) =>
      RouteCalculation(
        travelMode: TravelMode.from(json['travelMode']) ?? TravelMode.drive,
        durationSeconds: Json.integer(json, 'durationSeconds'),
        durationMinutes: Json.integer(json, 'durationMinutes'),
        distanceMeters: Json.integer(json, 'distanceMeters'),
        distanceKilometers: Json.number(json, 'distanceKilometers'),
        calculatedAt: Json.timestamp(json, 'calculatedAt'),
      );

  final TravelMode travelMode;
  final int? durationSeconds;
  final int? durationMinutes;
  final int? distanceMeters;
  final double? distanceKilometers;

  /// On a cache hit this is when the route was *first* calculated, so it also
  /// tells you how stale the traffic estimate is.
  final DateTime? calculatedAt;
}

/// One end of a route calculation.
@immutable
class RouteWaypoint {
  const RouteWaypoint({
    required this.latitude,
    required this.longitude,
    this.placeId,
  });

  final double latitude;
  final double longitude;

  /// Accepted but unused for routing — coordinates always win, so that the
  /// cache key and the calculated route cannot disagree.
  final String? placeId;

  Map<String, dynamic> toJson() => Json.compact(<String, dynamic>{
        'lat': latitude,
        'lng': longitude,
        'placeId': placeId,
      });
}
