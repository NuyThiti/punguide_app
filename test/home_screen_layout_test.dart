import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/core/theme/app_colors.dart';
import 'package:pluno/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:pluno/features/home/presentation/home_screen.dart';
import 'package:pluno/features/home/presentation/widgets/home_assistant_fab.dart';
import 'package:pluno/features/home/presentation/widgets/destination_card.dart';
import 'package:pluno/features/home/presentation/widgets/home_filter_bar.dart';
import 'package:pluno/features/home/presentation/widgets/pun_guide_tabs.dart';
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

    // The hero asks the question now; the two white entry cards it used to
    // carry went with the redesign, so ไปกัน and ปันไกด์ are the nav's alone.
    expect(find.text('PunGuide'), findsOneWidget);
    // The greeting the wordmark replaced.
    expect(find.text('อยากไปไหน บอกเรามาเลย'), findsNothing);
    expect(find.text('ไปกัน'), findsOneWidget);
    expect(find.text('ปันไกด์'), findsOneWidget);
    // One each: the category chips that used to double every heading went
    // with the redesign, leaving the tab row as Home's only filter.
    expect(find.text('จุดหมายยอดนิยม'), findsOneWidget);
    // ทั้งหมด is up, so the creators rail is the busiest creators of the
    // whole feed — the Ai name belongs to the Ai ทริป cut alone.
    expect(find.text('ครีเอเตอร์ยอดนิยม'), findsOneWidget);
    expect(find.text('Ai ครีเอเตอร์'), findsNothing);
    // The wall's own heading, which unlike the rails' two offers no
    // ดูทั้งหมด — there is nowhere further to go.
    expect(find.text('ปันไกด์ยอดนิยมทั้งหมด'), findsOneWidget);
    expect(find.text('ดูทั้งหมด'), findsNWidgets(2));
    // The four tabs, ทั้งหมด first and lit.
    for (final label in ['ทั้งหมด', 'ทริป', 'Ai ทริป', 'ไกด์บุ๊ก']) {
      expect(
        find.descendant(
          of: find.byType(PunGuideTabs),
          matching: find.text(label),
        ),
        findsOneWidget,
        reason: label,
      );
    }
    // ไกด์บุ๊ก sits last, after Ai ทริป.
    double tabX(String label) => tester
        .getCenter(find
            .descendant(
              of: find.byType(PunGuideTabs),
              matching: find.text(label),
            )
            .first)
        .dx;
    expect(tabX('ไกด์บุ๊ก'), greaterThan(tabX('Ai ทริป')));
    expect(tabX('Ai ทริป'), greaterThan(tabX('ทริป')));
    Finder inNav(String label) => find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text(label),
        );
    expect(inNav('หน้าหลัก'), findsOneWidget);
    expect(inNav('ไปกัน'), findsOneWidget);
    // The fourth slot is ปันไกด์ whether or not Puntok is behind it.
    expect(inNav('ปันไกด์'), findsOneWidget);
    expect(inNav('โปรไฟล์'), findsOneWidget);
    // ทั้งหมด is the tab in force, so the wall is already showing.
    expect(find.text(_trips.first.title), findsOneWidget);
    // Once on the card, and once more on the creators rail, which is built
    // from the same creators the rows carry.
    expect(find.text('makitravels'), findsNWidgets(2));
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
    await _showPlans(tester);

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

    expect(tester.takeException(), isNull);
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

  testWidgets('the tab row pins below the status bar once scrolled past',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _harness([for (var i = 0; i < 10; i++) feedTrip(id: 'trip-$i')]),
    );
    await tester.pumpAndSettle();

    // At rest there is one tab row, sitting below the hero.
    expect(find.byType(PunGuideTabs), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    // The pinned copy has appeared and cleared the 59pt status bar. The
    // in-list copy has been scrolled off and disposed, so there is still
    // exactly one.
    expect(find.byType(PunGuideTabs), findsOneWidget);
    final chips = find.descendant(
      of: find.byType(PunGuideTabs),
      matching: find.text('ทั้งหมด'),
    );
    final pinned = tester.getTopLeft(chips);
    expect(pinned.dy, greaterThanOrEqualTo(59));

    // Scrolling further leaves it exactly where it is.
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(chips), pinned);
  });

  testWidgets('the tabs cut the whole page, rails and all', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Three rows that share nothing: a different destination and a different
    // creator each, so a rail cut by the tab can only be carrying the rows
    // that tab kept.
    await tester.pumpWidget(_harness(<TripListItem>[
      TripListItem.fromJson(feedTripJson(
        id: 'plan',
        title: 'แผนสามวัน',
        destination: 'เชียงใหม่, ไทย',
        country: 'ไทย',
        creatorName: 'planner',
      )),
      TripListItem.fromJson(feedTripJson(
        id: 'guide',
        title: 'คู่มือเยาวราช',
        type: 'content',
        destination: 'โตเกียว, ญี่ปุ่น',
        country: 'ญี่ปุ่น',
        creatorName: 'writer',
      )),
      TripListItem.fromJson(feedTripJson(
        id: 'wizard',
        title: 'แผนจากวิซาร์ด',
        planMode: 'ai',
        destination: 'ปูซาน, เกาหลีใต้',
        country: 'เกาหลีใต้',
        creatorName: 'botplanner',
      )),
    ]));
    await tester.pumpAndSettle();

    // ทั้งหมด is the tab the design opens on: every row is on the wall, and
    // every row's destination and creator is on the rails above it.
    expect(find.text('คู่มือเยาวราช'), findsOneWidget);
    expect(find.text('แผนสามวัน'), findsOneWidget);
    expect(find.text('แผนจากวิซาร์ด'), findsOneWidget);
    expect(find.byType(DestinationCard), findsNWidgets(3));
    expect(find.text('ครีเอเตอร์ยอดนิยม'), findsOneWidget);

    // ไกด์บุ๊ก is the write-ups alone — and so are the rails: the one
    // destination written about, and the one person who wrote it.
    await _tapTab(tester, 'ไกด์บุ๊ก');
    expect(find.text('คู่มือเยาวราช'), findsOneWidget);
    expect(find.text('แผนสามวัน'), findsNothing);
    expect(find.byType(DestinationCard), findsOneWidget);
    expect(find.text('ญี่ปุ่น'), findsOneWidget);
    expect(find.text('ไทย'), findsNothing);
    expect(find.text('writer'), findsWidgets);
    expect(find.text('planner'), findsNothing);

    // ทริป takes the plans the wizard did not make. The fixture carries no
    // planMode at all, which is what a row stored before the column existed
    // looks like.
    await _showPlans(tester);
    expect(find.text('แผนสามวัน'), findsOneWidget);
    expect(find.text('คู่มือเยาวราช'), findsNothing);
    expect(find.text('แผนจากวิซาร์ด'), findsNothing);
    expect(find.text('ไทย'), findsOneWidget);
    expect(find.text('ญี่ปุ่น'), findsNothing);
    // Still the plain heading: these are not AI creators.
    expect(find.text('ครีเอเตอร์ยอดนิยม'), findsOneWidget);
    expect(find.text('Ai ครีเอเตอร์'), findsNothing);

    // Ai ทริป is `planMode: ai`, and nothing else. This is the one tab whose
    // rail really is made of AI creators, so it is the one that says so.
    await _tapTab(tester, 'Ai ทริป');
    expect(find.text('แผนจากวิซาร์ด'), findsOneWidget);
    expect(find.text('แผนสามวัน'), findsNothing);
    expect(find.text('เกาหลีใต้'), findsOneWidget);
    expect(find.text('botplanner'), findsWidgets);
    expect(find.text('Ai ครีเอเตอร์'), findsOneWidget);
    expect(find.text('ครีเอเตอร์ยอดนิยม'), findsNothing);

    // ทั้งหมด puts the whole page back.
    await _tapTab(tester, 'ทั้งหมด');
    expect(find.text('แผนสามวัน'), findsOneWidget);
    expect(find.text('คู่มือเยาวราช'), findsOneWidget);
    expect(find.text('แผนจากวิซาร์ด'), findsOneWidget);
    expect(find.byType(DestinationCard), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(HomeSectionHeader),
        matching: find.text('จุดหมายยอดนิยม'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the nav says สร้างทริป under the button and โปรไฟล์ at the end',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    expect(find.text('สร้างทริป'), findsOneWidget);
    expect(find.text('โปรไฟล์'), findsOneWidget);

    // The button must not sit on top of its own label.
    final fab = tester.getRect(find.byKey(AppBottomNav.createButtonKey));
    final label = tester.getRect(find.text('สร้างทริป'));
    expect(fab.bottom, lessThanOrEqualTo(label.top));
  });

  testWidgets('the lit tab is coral and carries the dot; the rest are grey',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness(_trips));
    await tester.pumpAndSettle();

    Color? labelColour(String text) => tester
        .widget<Text>(find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text(text),
        ))
        .style
        ?.color;

    expect(labelColour('หน้าหลัก'), AppColors.navActive);
    expect(labelColour('ไปกัน'), AppColors.navLabelIdle);
    expect(labelColour('ปันไกด์'), AppColors.navLabelIdle);
    expect(labelColour('โปรไฟล์'), AppColors.navLabelIdle);
    expect(labelColour('สร้างทริป'), AppColors.navLabelIdle);

    // Exactly one tab wears the mark, and the glyphs under the idle words are
    // the same artwork held back rather than a flat grey.
    final opacities = tester
        .widgetList<Opacity>(find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.byType(Opacity),
        ))
        .map((o) => o.opacity)
        .toList();
    expect(opacities.where((o) => o == 1), hasLength(1));
    expect(opacities.where((o) => o == 0.6), hasLength(3));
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

    final adapter = homeAdapter(<Map<String, dynamic>>[feedTripJson()]);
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
    expect(queries.single, <String, dynamic>{'sort': 'popular'});

    // ทั้งหมด sends no category at all — the unfiltered feed is the one
    // shape that worked before the parameter existed.
    expect(
      adapter.queriesOf('GET /trips/popular-destinations').single,
      <String, dynamic>{'limit': 10},
    );
    expect(
      adapter.queriesOf('GET /trips/top-creators').single,
      <String, dynamic>{'limit': 10},
    );
  });

  testWidgets('every section of the page carries the same category',
      (tester) async {
    _phone(tester);

    final adapter = homeAdapter(<Map<String, dynamic>>[feedTripJson()]);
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

    await _tapTab(tester, 'Ai ทริป');

    // The wall and both rails, all three asking the same question. A tab
    // that reached only one of them is the bug this guards.
    expect(
      adapter.queriesOf('GET /trips').last,
      <String, dynamic>{'category': 'ai_trip', 'sort': 'popular'},
    );
    expect(
      adapter.queriesOf('GET /trips/popular-destinations').last,
      <String, dynamic>{'category': 'ai_trip', 'limit': 10},
    );
    expect(
      adapter.queriesOf('GET /trips/top-creators').last,
      <String, dynamic>{'category': 'ai_trip', 'limit': 10},
    );
  });

  testWidgets('a Home card wears no distance chip', (tester) async {
    _phone(tester);

    await tester.pumpWidget(
      // A row the server did measure: Home must still leave the chip off.
      _harness([feedTrip(id: 'near', distanceKm: 2.3)]),
    );
    await tester.pumpAndSettle();
    await _showPlans(tester);

    expect(find.text(feedTrip(id: 'near').title), findsOneWidget);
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
    await _showPlans(tester);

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
    // With no trips there is nothing to derive either rail from, so both
    // sections drop out entirely — heading and all.
    expect(find.text('จุดหมายยอดนิยม'), findsNothing);
    expect(find.text('ครีเอเตอร์ยอดนิยม'), findsNothing);
    expect(find.text('Ai ครีเอเตอร์'), findsNothing);
  });
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Brings the ปันไกด์ tab row into view and taps one of its tabs.
///
/// The wall opens on ทั้งหมด — every test that wants one kind alone on
/// screen has to say so.
Future<void> _tapTab(WidgetTester tester, String label) async {
  // Scrolling the row into view can pin a second copy of it over the feed;
  // the later one in the tree is the copy actually on screen.
  Finder tab() => find
      .descendant(
        of: find.byType(PunGuideTabs),
        matching: find.text(label),
      )
      .last;
  await tester.ensureVisible(tab());
  await tester.pumpAndSettle();
  await tester.tap(tab());
  await tester.pumpAndSettle();
}

Future<void> _showPlans(WidgetTester tester) => _tapTab(tester, 'ทริป');
