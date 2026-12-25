import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/config/feature_flags.dart';
import 'package:pluno/features/home/presentation/widgets/pun_guide_card.dart';
import 'package:pluno/features/home/presentation/widgets/pun_guide_tabs.dart';
import 'package:pluno/shared/widgets/ai_badges.dart';

import 'support/home_feed_fixtures.dart';

/// A card wide enough that nothing on the cover is dropped for want of room —
/// the badges are what is under test, not the squeeze.
Widget _card(TripListItem trip) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 220,
            child: PunGuideCard(trip: trip, onTap: () {}),
          ),
        ),
      ),
    );

void main() {
  group('what the wire says', () {
    test('a row with no AI keys at all is read as nobody and nothing', () {
      final trip = TripListItem.fromJson(feedTripJson());

      expect(trip.isAiGenerated, isFalse);
      expect(trip.creator?.isAiCreator, isFalse);
      expect(trip.planMode, isNull);
    });

    test('null is not true: an explicit null reads as human', () {
      final trip = TripListItem.fromJson(<String, dynamic>{
        ...feedTripJson(),
        'isAiGenerated': null,
      });

      expect(trip.isAiGenerated, isFalse);
    });

    test('the post flag and the account flag are read apart', () {
      final post = TripListItem.fromJson(
        feedTripJson(isAiGenerated: true),
      );
      final account = TripListItem.fromJson(
        feedTripJson(isAiCreator: true),
      );

      expect(post.isAiGenerated, isTrue);
      expect(post.creator?.isAiCreator, isFalse);
      expect(account.isAiGenerated, isFalse);
      expect(account.creator?.isAiCreator, isTrue);
    });

    test('the open trip keeps the owner flag under `customer`', () {
      final trip = ApiTrip.fromJson(<String, dynamic>{
        'id': 't-1',
        'ownerId': 'u-1',
        'title': 'ทริปของ hanasan',
        'destination': 'เชียงใหม่',
        'isAiGenerated': true,
        'customer': <String, dynamic>{
          'id': 'u-1',
          'name': 'hanasan',
          'isAiCreator': true,
        },
        'schedule': <String, dynamic>{},
        'mediaSummary': <String, dynamic>{},
      });

      expect(trip.isAiGenerated, isTrue);
      expect(trip.customer?.isAiCreator, isTrue);
    });

    test('a profile says whether the account is virtual', () {
      Map<String, dynamic> json({bool? flag}) => <String, dynamic>{
            'id': 'u-1',
            'username': 'hanasan',
            if (flag != null) 'isAiCreator': flag,
          };

      expect(PublicUserProfile.fromJson(json()).isAiCreator, isFalse);
      expect(
        PublicUserProfile.fromJson(json(flag: true)).isAiCreator,
        isTrue,
      );
    });

    test('the feed can ask for only AI posts, or only human ones', () {
      expect(
        const TripFeedQuery(isAiGenerated: true).toQuery()['isAiGenerated'],
        isTrue,
      );
      expect(
        const TripFeedQuery(isAiGenerated: false).toQuery()['isAiGenerated'],
        isFalse,
      );
      // Unasked, so the wall keeps showing both — the key is not sent at all.
      expect(
        const TripFeedQuery().toQuery()['isAiGenerated'],
        isNull,
      );
    });
  });

  group('which plan tab a trip lands in', () {
    /// Every plan belongs to exactly one of the two plan tabs, and to no
    /// other — this is what keeps ทริป a cut of the wall rather than the
    /// whole of it.
    void expectsTab(TripListItem trip, PunGuideTab expected) {
      for (final tab in PunGuideTab.values) {
        if (tab == PunGuideTab.all) continue;
        expect(
          tab.matches(trip),
          tab == expected,
          reason: '${trip.id} under ${tab.label}',
        );
      }
    }

    test('a plan a person laid out by hand is a plain plan', () {
      expectsTab(
        feedTrip(id: 'by-hand', planMode: 'manual'),
        PunGuideTab.planTrip,
      );
    });

    test('a plan older than the planMode column is a plain plan', () {
      expectsTab(feedTrip(id: 'old'), PunGuideTab.planTrip);
    });

    test('the wizard does not move a plan — it is still the traveller\'s', () {
      // A person who used a tool. The assistant laying out the days does not
      // make the trip the assistant's, and the Ai tab is about authorship.
      expectsTab(
        feedTrip(id: 'wizard', planMode: 'ai'),
        PunGuideTab.planTrip,
      );
    });

    test('an AI Influencer having written it is what moves a plan', () {
      // Planned by hand as far as the column knows, but nobody was ever
      // there. This is the one question the two plan tabs split on.
      expectsTab(
        feedTrip(id: 'influencer', planMode: 'manual', isAiGenerated: true),
        PunGuideTab.aiPlanTrip,
      );
    });

    test('a virtual account alone does not move a plan', () {
      // The *account* being an AI says nothing about this plan: a real
      // person's plan remixed onto one would still be theirs.
      expectsTab(
        feedTrip(id: 'account', isAiCreator: true),
        PunGuideTab.planTrip,
      );
    });

    test('an AI Influencer post is still a guide book, not a plan', () {
      final post = TripListItem.fromJson(
        feedTripJson(id: 'post', type: 'content', isAiGenerated: true),
      );
      expectsTab(post, PunGuideTab.guideBook);
    });
  });

  group('what the card shows', () {
    testWidgets('a human post wears none of the three marks', (tester) async {
      await tester.pumpWidget(_card(feedTrip()));
      await tester.pumpAndSettle();

      expect(find.byKey(PunGuideCard.aiDiscKey), findsNothing);
      expect(find.byType(AiCreatorMark), findsNothing);
      expect(find.byType(AiPlanChip), findsNothing);
    });

    testWidgets('an AI Influencer post wears the Ai disc on the cover',
        (tester) async {
      await tester.pumpWidget(_card(feedTrip(isAiGenerated: true)));
      await tester.pumpAndSettle();

      // A disc, not the worded pill: the redrawn card's corner has no room
      // for "สร้างโดย AI" beside everything else it holds. The open post
      // still spells it out — see the detail hero.
      expect(find.byKey(PunGuideCard.aiDiscKey), findsOneWidget);
      // Beside the type disc, in the corner the eye starts in.
      final badge = tester.getRect(find.byKey(PunGuideCard.aiDiscKey));
      final disc = tester.getRect(find.byKey(PunGuideCard.typeBadgeKey));
      expect(badge.left, greaterThan(disc.left));
      expect((badge.center.dy - disc.center.dy).abs(), lessThan(4));
    });

    testWidgets('a virtual account is marked on its face', (tester) async {
      await tester.pumpWidget(_card(feedTrip(isAiCreator: true)));
      await tester.pumpAndSettle();

      expect(find.byType(AiCreatorMark), findsOneWidget);
      // The account is not the post: nothing claims an AI wrote this.
      expect(find.byKey(PunGuideCard.aiDiscKey), findsNothing);
    });

    testWidgets('no plan wears the wizard chip while the flag is down',
        (tester) async {
      // [kAiPlanChipEnabled] is off: the chip is built but not shipped,
      // because it reads too close to the "Ai ทริป" tab. Flip the flag and
      // this expectation is the one to turn around.
      for (final mode in <String?>['ai', null, 'manual', 'remixed']) {
        await tester.pumpWidget(_card(feedTrip(planMode: mode)));
        await tester.pumpAndSettle();

        expect(
          find.byType(AiPlanChip),
          kAiPlanChipEnabled && mode == 'ai' ? findsOneWidget : findsNothing,
          reason: 'planMode=$mode',
        );
      }
    });

    testWidgets('the wizard alone still puts no authorship mark on a card',
        (tester) async {
      await tester.pumpWidget(_card(feedTrip(planMode: 'ai')));
      await tester.pumpAndSettle();

      // A real traveller made it: no authorship mark of either kind.
      expect(find.byKey(PunGuideCard.aiDiscKey), findsNothing);
      expect(find.byType(AiCreatorMark), findsNothing);
    });

    testWidgets('the marks a card can wear at once do not collide', (tester) async {
      await tester.pumpWidget(
        _card(
          feedTrip(
            isAiGenerated: true,
            isAiCreator: true,
            planMode: 'ai',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(PunGuideCard.aiDiscKey), findsOneWidget);
      expect(find.byType(AiCreatorMark), findsOneWidget);
      expect(
        find.byType(AiPlanChip),
        kAiPlanChipEnabled ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
