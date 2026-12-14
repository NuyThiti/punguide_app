import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/core/config/feature_flags.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/core/theme/app_colors.dart';
import 'package:pluno/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:pluno/features/home/presentation/home_screen.dart';
import 'package:pluno/features/home/presentation/widgets/home_assistant_fab.dart';
import 'package:pluno/features/home/presentation/widgets/destination_card.dart';
import 'package:pluno/features/home/presentation/widgets/home_filter_bar.dart';
import 'package:pluno/shared/widgets/app_bottom_nav.dart';

import 'support/home_feed_fixtures.dart';

Widget _harness(List<TripListItem> trips) {
  return ProviderScope(
    overrides: homeOverrides(trips),
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            name: AppRoute.home.name,
            builder: (_, __) => const HomeScreen(),
          ),
          // Where the assistant button goes.
          GoRoute(
            path: '/ai-chat',
            name: AppRoute.aiChat.name,
            builder: (_, __) => const AiChatScreen(),
          ),
        ],
      ),
    ),
  );
}

final _trips = <TripListItem>[
  feedTrip(id: 'lpq'),
  feedTrip(
    id: 'cnx',
    title: 'เชียงใหม่ 2 วัน 1 คืน',
    destination: 'เชียงใหม่, ไทย',
    country: 'ไทย',
    durationDays: 2,
    totalBudget: 550,
    creatorName: 'thitichaya',
  ),
];

void main() {
  testWidgets('home renders the feed without overflow on a phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    // The hero's own "PunGuide" title bar was retired when the nav bar took
    // over the profile entry (36e0aa8); the greeting is the hero's first line
    // now.
    expect(find.text('วันนี้อยากไปหรือปัน ?'), findsOneWidget);
    expect(find.text('ไปกัน'), findsOneWidget);
    expect(find.text('ปันไกด์'), findsOneWidget);
    // Each is both a filter chip and a section heading. "Top PunGuide" also
    // rides on the cards themselves as a badge, so the count depends on the
    // feed — what matters here is that the chip and the heading are both up.
    expect(find.text('Top Destination'), findsNWidgets(2));
    expect(find.text('Top PunGuide'), findsAtLeastNWidgets(2));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Paigun'), findsOneWidget);
    // The create button is the unlabelled bump in the middle of the bar.
    expect(find.text('Puntok'), kPuntokEnabled ? findsOneWidget : findsNothing);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text(_trips.first.title), findsOneWidget);
    expect(find.text('makitravels'), findsOneWidget);
  });

  testWidgets('the destination rail is derived from the feed', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    // One card per country the feed mentions, not a hardcoded list.
    expect(find.text('ลาว'), findsOneWidget);
    expect(find.text('ไทย'), findsOneWidget);
    expect(find.text('ญี่ปุ่น'), findsNothing);
  });

  testWidgets('a row with no cover, schedule or creator still renders',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _harness([
        feedTrip(
          id: 'bare',
          title: 'ทริปที่ยังไม่มีข้อมูลครบ',
          country: null,
          durationDays: null,
          totalBudget: 0,
          coverUrl: null,
          creatorName: null,
          remixCount: 0,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('ทริปที่ยังไม่มีข้อมูลครบ'), findsOneWidget);
    expect(find.text('ผู้ใช้ที่ถูกลบ'), findsOneWidget);
    // No remixes means no badge.
    expect(find.text('Top Remix'), findsNothing);
  });

  testWidgets('home lays out on a narrow phone without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 700 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    // Scroll the PunGuide grid fully into view so every tile gets laid out.
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.text('Top PunGuide'), findsWidgets);
  });

  testWidgets('a two-line trip title still fits its grid tile', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 700 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    const longTitle = 'ทริปหลวงพระบางสายชิล เที่ยวครบ 3 วัน 2 คืน';
    await tester.pumpWidget(
      _harness([
        feedTrip(id: 'a', title: longTitle),
        feedTrip(id: 'b', title: longTitle),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.text(longTitle), findsWidgets);
  });

  testWidgets('the filter chips pin below the status bar once scrolled past',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _harness([for (var i = 0; i < 10; i++) feedTrip(id: 'trip-$i')]),
    );
    await tester.pumpAndSettle();

    // At rest there is one bar, sitting below the hero.
    expect(find.text('Top Destination'), findsNWidgets(2));

    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    // The pinned copy has appeared and cleared the 59pt status bar.
    final chips = find.text('All');
    expect(chips, findsOneWidget);
    final pinned = tester.getTopLeft(chips);
    expect(pinned.dy, greaterThanOrEqualTo(59));

    // Scrolling further leaves it exactly where it is.
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(chips), pinned);
  });

  testWidgets('a type chip narrows the wall and stands the rail down',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(<TripListItem>[
      feedTrip(id: 'plan', title: 'แผนสามวัน'),
      TripListItem.fromJson(
        feedTripJson(id: 'guide', title: 'คู่มือเยาวราช', type: 'content'),
      ),
    ]));
    await tester.pumpAndSettle();

    expect(find.text('แผนสามวัน'), findsOneWidget);
    expect(find.text('คู่มือเยาวราช'), findsOneWidget);

    // The chip row scrolls, so the type chips are off-screen at rest. Find
    // the chip inside the bar — "คู่มือ" is also what a guide's own card says.
    final chip = find.descendant(
      of: find.byType(HomeFilterBar),
      matching: find.text('คู่มือ'),
    );
    await tester.drag(
      find.descendant(
        of: find.byType(HomeFilterBar),
        matching: find.byType(ListView),
      ),
      const Offset(-240, 0),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();

    // Only guides are left, and the destination rail — the answer to
    // "where" — has stood down.
    expect(find.text('คู่มือเยาวราช'), findsOneWidget);
    expect(find.text('แผนสามวัน'), findsNothing);
    expect(find.byType(DestinationCard), findsNothing);
    // And the wall is headed by what was asked for, not by "Top PunGuide".
    expect(
      find.descendant(
        of: find.byType(HomeSectionHeader),
        matching: find.text('คู่มือ'),
      ),
      findsOneWidget,
    );
    // "Top PunGuide" survives as a chip and as a card badge, but not as the
    // heading over a wall it no longer describes.
    expect(
      find.descendant(
        of: find.byType(HomeSectionHeader),
        matching: find.text('Top PunGuide'),
      ),
      findsNothing,
    );
  });

  testWidgets('the nav says Create under the button and Profile at the end',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // The button must not sit on top of its own label.
    final fab = tester.getRect(find.byIcon(Icons.add));
    final label = tester.getRect(find.text('Create'));
    expect(fab.bottom, lessThanOrEqualTo(label.top));
  });

  testWidgets('the lit tab is coral; the rest are grey words over dark glyphs',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    Color? labelColour(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    expect(labelColour('Home'), AppColors.navActive);
    // Idle words are grey — and lighter than the glyphs above them, which is
    // what stops the row reading as disabled.
    expect(labelColour('Paigun'), AppColors.navLabelIdle);
    expect(labelColour('Profile'), AppColors.navLabelIdle);
    expect(labelColour('Create'), AppColors.navLabelIdle);
    expect(AppColors.navLabelIdle.computeLuminance(),
        greaterThan(AppColors.navIconIdle.computeLuminance()));
  });

  testWidgets('the assistant button floats clear of the nav bar',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    final fab = find.byType(HomeAssistantFab);
    expect(fab, findsOneWidget);

    // It must sit above the bar, not behind it.
    final fabBottom = tester.getBottomLeft(fab).dy;
    final navTop = tester.getTopLeft(find.byType(AppBottomNav)).dy;
    expect(fabBottom, lessThan(navTop));

    // Tapping it opens Ai Chat over the feed.
    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(find.byType(AiChatScreen), findsOneWidget);
  });

  testWidgets('home asks for the general feed, with no coordinates',
      (tester) async {
    _phone(tester);

    final adapter = feedAdapter(<Map<String, dynamic>>[feedTripJson()]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: paigunOverrides(adapter),
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                name: AppRoute.home.name,
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Home is the general feed: no lat/lng, so the server never measures and
    // no row comes back with a distance. Where the traveller is standing is
    // the ไปกัน board's business.
    final queries = adapter.queriesOf('GET /trips');
    expect(queries, hasLength(1));
    expect(queries.single, isEmpty);
  });

  testWidgets('a Home card wears no distance chip', (tester) async {
    _phone(tester);

    await tester.pumpWidget(
      // A row the server did measure: Home must still leave the chip off.
      _harness([feedTrip(id: 'near', distanceKm: 2.3)]),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Km'), findsNothing);
  });

  testWidgets('a puntok clip never reaches the wall', (tester) async {
    _phone(tester);

    final adapter = feedAdapter(<Map<String, dynamic>>[
      feedTripJson(id: 'plan', title: 'แผนเที่ยวเชียงใหม่'),
      feedTripJson(id: 'clip', type: 'puntok', title: 'คลิปสั้นเชียงใหม่'),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: paigunOverrides(adapter),
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                name: AppRoute.home.name,
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A clip has no days, no budget and no places, and its cover is a video —
    // the Puntok tab reads those with its own request.
    expect(find.text('แผนเที่ยวเชียงใหม่'), findsOneWidget);
    expect(find.text('คลิปสั้นเชียงใหม่'), findsNothing);
  });

  testWidgets('home renders an empty state when the feed is empty',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(const []));
    await tester.pumpAndSettle();

    expect(find.text('ยังไม่มีทริป'), findsOneWidget);
    // With no trips there is nothing to derive a destination rail from.
    expect(find.text('Top Destination'), findsOneWidget);
  });
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}
