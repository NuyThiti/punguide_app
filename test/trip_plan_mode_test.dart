import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/pluno_api.dart';

import 'support/home_feed_fixtures.dart';

/// `planMode` reached `GET /trips` on 2026-12-14 — as a filter on the way out
/// and as a field on every card on the way back.
void main() {
  group('TripListItem.planMode', () {
    test('reads the card field', () {
      final trip = TripListItem.fromJson(feedTripJson(planMode: 'ai'));
      expect(trip.planMode, PlanMode.ai);
    });

    test('is null on a row stored before the column existed', () {
      expect(TripListItem.fromJson(feedTripJson()).planMode, isNull);
      // Unknown, not "made by hand": the server sends nothing at all.
      expect(TripListItem.fromJson(feedTripJson()).planMode,
          isNot(PlanMode.manual));
    });

    test('survives a bookmark toggle', () {
      final trip = TripListItem.fromJson(feedTripJson(planMode: 'remixed'));
      expect(trip.withSaved(true).planMode, PlanMode.remixed);
      // The same patch used to drop these two on the floor.
      expect(trip.withSaved(true).commentCount, trip.commentCount);
      expect(trip.withSaved(true).moderation, trip.moderation);
    });
  });

  group('TripFeedQuery.planModes', () {
    test('is left out entirely when nothing was asked for', () {
      expect(const TripFeedQuery().toQuery()['planMode'], isNull);
    });

    test('several are comma-joined, which the server ORs', () {
      const query = TripFeedQuery(
        type: TripType.planTrip,
        planModes: [PlanMode.ai, PlanMode.manual],
      );
      expect(query.toQuery()['planMode'], 'ai,manual');
      expect(query.toQuery()['type'], 'plan_trip');
    });

    test('rides through copyWith, which only re-sorts and paginates', () {
      const query = TripFeedQuery(planModes: [PlanMode.ai]);
      expect(
        query.copyWith(sort: FeedSort.popular).toQuery()['planMode'],
        'ai',
      );
    });
  });
}
