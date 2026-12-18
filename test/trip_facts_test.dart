import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/shared/models/trip_facts.dart';

import 'support/home_feed_fixtures.dart';

void main() {
  group('what a card prints for money', () {
    test('the price is the head\'s share, not the trip total', () {
      // The bug this guards: `totalBudget` is the whole trip, and the card
      // used to print it with "/คน" after it. A plan costed at ฿5,300 for
      // two reads ฿2,650 a head — the same figure the open trip shows.
      final trip = feedTrip(totalBudget: 5300, guestCount: 2);

      expect(trip.guestCount, 2);
      expect(tripFactsParts(trip), contains('฿2,650 /คน'));
      expect(tripFactsParts(trip), isNot(contains('฿5,300 /คน')));
    });

    test('a row with no head count prints the total unchanged', () {
      // An older API, or a row cached before the field existed. One person is
      // the only reading that cannot invent a discount.
      final trip = feedTrip(totalBudget: 3000);

      expect(trip.guestCount, 1);
      expect(tripFactsParts(trip), contains('฿3,000 /คน'));
    });

    test('a head count of zero is read as one, not divided by', () {
      final trip = TripListItem.fromJson(
        feedTripJson(totalBudget: 1200)..['guestCount'] = 0,
      );

      expect(trip.guestCount, 1);
      expect(tripFactsParts(trip), contains('฿1,200 /คน'));
    });

    test('a plan that adds up to nothing is free however many go', () {
      final trip = feedTrip(totalBudget: 0, guestCount: 4);

      expect(tripFactsParts(trip), contains('ฟรี / คน'));
    });

    test('the share rounds to whole baht', () {
      // ฿1,000 three ways is ฿333.33 — the band has no room for satang and
      // the design never showed them.
      final trip = feedTrip(totalBudget: 1000, guestCount: 3);

      expect(tripFactsParts(trip), contains('฿333 /คน'));
    });

    test('a post prints its places and never a price', () {
      // A post has no plan of its own, so dividing anything would be
      // dividing the trip it talks about.
      final trip = feedTrip(type: 'content', totalBudget: 5300, guestCount: 2);

      expect(
        tripFactsParts(trip).where((part) => part.contains('฿')),
        isEmpty,
      );
    });

    test('saving a trip carries its head count across', () {
      // `withSaved` rebuilds the row field by field, so a forgotten line
      // there would quietly double every saved card's price.
      final trip = feedTrip(totalBudget: 5300, guestCount: 2);

      expect(trip.withSaved(true).guestCount, 2);
      expect(tripFactsParts(trip.withSaved(true)), contains('฿2,650 /คน'));
    });
  });
}
