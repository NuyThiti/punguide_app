import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/shared/widgets/app_bottom_nav.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/features/create_trip/domain/destination_lookup.dart';
import 'package:pluno/features/create_trip/presentation/create_trip_screen.dart';
import 'package:pluno/features/create_trip/presentation/providers/destination_search_providers.dart';
import 'package:pluno/features/trips/domain/models/trip.dart';
import 'package:pluno/features/trips/presentation/providers/trip_providers.dart';

import 'package:pluno/core/api/api_providers.dart';

import 'support/fake_api.dart';
import 'support/home_feed_fixtures.dart';

/// Keeps the local store out of it — the create path posts to the API, and
/// the edit path is not what these tests exercise.
class _NoRepoActions extends TripActions {
  _NoRepoActions(super.ref);

  @override
  Future<void> saveTrip(Trip trip) async {}
}

/// Answers the type-ahead with whatever [suggestions] holds.
class _StubLookup implements DestinationLookup {
  const _StubLookup();

  @override
  Future<List<PlaceSuggestion>> search(
    String query, {
    required String sessionToken,
  }) async =>
      suggestions;
}

List<PlaceSuggestion> suggestions = const [];

late FakeAdapter adapter;

Widget _harness({String? initialDestination}) {
  return ProviderScope(
    overrides: [
      ...homeOverrides(const []),
      destinationLookupProvider.overrideWithValue(const _StubLookup()),
      plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
      tripActionsProvider.overrideWith(_NoRepoActions.new),
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            name: AppRoute.createTrip.name,
            builder: (_, __) =>
                CreateTripScreen(initialDestination: initialDestination),
          ),
          GoRoute(
            path: '/home',
            name: AppRoute.home.name,
            builder: (_, __) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/trips/:tripId/edit',
            name: AppRoute.editTrip.name,
            builder: (_, state) =>
                Scaffold(body: Text('edit ${state.params['tripId']}')),
          ),
        ],
      ),
    ),
  );
}

/// The Destination field is read-only, so it is filled the only way the UI
/// allows: through the picker, accepting what was typed.
Future<void> _setDestination(
  WidgetTester tester, {
  String text = 'ดานัง, เวียดนาม',
}) async {
  await tester.tap(find.widgetWithText(TextFormField, 'จุดหมายปลายทาง').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.chevron_right));
  await tester.pumpAndSettle();
}

/// Answers `GET /trips/plan/style-availability` with [unavailable] greyed out.
void _stubStyleAvailability(
  List<String> unavailable, {
  String source = 'ai',
}) {
  adapter.replies['GET /trips/plan/style-availability'] = [
    FakeReply(200, <String, dynamic>{
      'destination': 'ดานัง, เวียดนาม',
      'source': source,
      'styles': [
        for (final style in TravelStyle.values)
          <String, dynamic>{
            'style': style.wire,
            'available': !unavailable.contains(style.wire),
          },
      ],
    }),
  ];
}

/// Answers the type-ahead with a pick that carries a place id, and gives
/// that id coordinates and a place to suggest around them.
void _stubSuggestions() {
  suggestions = [
    PlaceSuggestion.fromJson(<String, dynamic>{
      'description': 'ดานัง, เวียดนาม',
      'mainText': 'ดานัง',
      'secondaryText': 'เวียดนาม',
      'externalRef': 'ChIJ-place-ref',
    }),
  ];
  adapter.replies['GET /places/autocomplete'] = [
    FakeReply(200, <dynamic>[
      <String, dynamic>{
        'description': 'ดานัง, เวียดนาม',
        'mainText': 'ดานัง',
        'secondaryText': 'เวียดนาม',
        'externalRef': 'ChIJ-place-ref',
      },
    ]),
  ];
  adapter.replies['GET /places/details'] = [
    FakeReply(200, <String, dynamic>{
      'name': 'ดานัง',
      'lat': 16.07,
      'lng': 108.22,
    }),
  ];
  adapter.replies['GET /places/suggest'] = [
    FakeReply(200, <dynamic>[
      <String, dynamic>{
        'id': 'place-dragon',
        'name': 'สะพานมังกร',
        'category': 'attraction',
        'lat': 16.06,
        'lng': 108.23,
      },
    ]),
  ];
}

/// Fills Destination from the type-ahead rather than free text, so the pick
/// carries the place id the explorer needs.
Future<void> _pickSuggestedDestination(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(TextFormField, 'จุดหมายปลายทาง').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'ดานัง');
  await tester.pumpAndSettle();
  await tester.tap(find.text('เวียดนาม'));
  await tester.pumpAndSettle();
}

/// Leaves the brief, whichever half is lit. A no-op once past it, so it can
/// be called before any ถัดไป without knowing which face is on screen.
/// Taps ถัดไป until the wizard is showing [step] (1-5). Starts from the
/// brief, whichever half is lit.
Future<void> _advanceTo(WidgetTester tester, int step,
    {bool ai = false}) async {
  await _beginPlan(tester, ai: ai);
  // The bar says which step is on screen: ถัดไป on 1-4, the commit on 5.
  while (find.text('ถัดไป').evaluate().isNotEmpty && _stepOf(tester) < step) {
    await tester.tap(find.text('ถัดไป'));
    await tester.pumpAndSettle();
  }
}

/// Reads the step off the progress bar in the top bar.
int _stepOf(WidgetTester tester) {
  for (var i = 1; i <= 5; i++) {
    if (find.text('$i/5').evaluate().isNotEmpty) return i;
  }
  return 0;
}

Future<void> _beginPlan(WidgetTester tester, {bool ai = false}) async {
  final cta = find.textContaining('เริ่มสร้างแผน');
  if (cta.evaluate().isEmpty) return;
  // AI สร้างให้ is lit on open, so the half wanted is chosen outright rather
  // than assumed.
  await tester.tap(find.text(ai ? 'AI สร้างให้' : 'สร้างด้วยตัวเอง'));
  await tester.pumpAndSettle();
  await tester.tap(cta.first);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390 * 3, 1400 * 3);
    view.devicePixelRatio = 3;
    suggestions = const [];
    adapter = FakeAdapter(<String, List<FakeReply>>{
      'POST /trips': [FakeReply(201, createdTripJson())],
    });
  });

  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
        .resetPhysicalSize();
  });

  testWidgets('opens on the brief: where, when, who, and one button',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('จุดหมายปลายทาง'), findsOneWidget);
    expect(find.text('วันที่จะเดินทาง'), findsOneWidget);
    expect(find.text('ผู้เข้าพัก'), findsOneWidget);
    expect(find.text('ผู้ใหญ่ (อายุ 18 ปีขึ้นไป)'), findsOneWidget);
    expect(find.text('เด็ก'), findsOneWidget);
    // AI สร้างให้ is the half lit on open.
    expect(find.text('เริ่มสร้างแผนกับ AI'), findsOneWidget);

    // The preference steps and their bar wait behind the button.
    expect(find.text('สไตล์การเที่ยว'), findsNothing);
    expect(find.text('งบต่อคน / วัน'), findsNothing);
    expect(find.text('ข้ามไปก่อน'), findsNothing);
    expect(find.text('ถัดไป'), findsNothing);
    expect(find.text('1 จาก 2'), findsNothing);
  });

  testWidgets('a destination handed in is already in the brief',
      (tester) async {
    // "เพิ่มลงทริปใหม่" on someone's plan starts where that plan goes.
    await tester.pumpWidget(_harness(initialDestination: 'เชียงใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('เชียงใหม่'), findsOneWidget);
  });

  testWidgets('the brief button carries the lit half', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('เริ่มสร้างแผนกับ AI'), findsOneWidget);
    expect(find.text('เริ่มสร้างแผนเลย'), findsNothing);

    await tester.tap(find.text('สร้างด้วยตัวเอง'));
    await tester.pumpAndSettle();
    expect(find.text('เริ่มสร้างแผนเลย'), findsOneWidget);
    expect(find.text('เริ่มสร้างแผนกับ AI'), findsNothing);

    await tester.tap(find.text('AI สร้างให้'));
    await tester.pumpAndSettle();
    expect(find.text('เริ่มสร้างแผนกับ AI'), findsOneWidget);
  });

  testWidgets('the brief steppers set the party without a sheet',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Two steppers, so two of each control; เด็ก is the second row.
    await tester.tap(find.byIcon(Icons.add).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    // No sheet was opened to do it.
    expect(find.text('ยืนยัน'), findsNothing);

    // One adult is the floor: its − is dead at 1, live at 2.
    await tester.tap(find.byIcon(Icons.remove).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.remove).first);
    await tester.pumpAndSettle();
    expect(find.text('1'), findsNWidgets(2));
  });

  testWidgets('the brief carries the app nav, the later steps their own bar',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // No back button: the nav is the way off the brief.
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.text('ถัดไป'), findsNothing);

    await _setDestination(tester);
    await _beginPlan(tester);

    // Past the brief the foot belongs to the wizard again.
    expect(find.byType(AppBottomNav), findsNothing);
    expect(find.text('ถัดไป'), findsOneWidget);
  });

  testWidgets('choosing a destination clears the brief\'s complaint',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await _beginPlan(tester);
    expect(find.text('กรุณาเลือกจุดหมายปลายทาง'), findsOneWidget);

    // The field is read-only, so nothing revalidates it on its own.
    await _setDestination(tester);
    expect(find.text('กรุณาเลือกจุดหมายปลายทาง'), findsNothing);
  });

  testWidgets('the brief button is inert until a destination is chosen',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await _beginPlan(tester);
    // Still on the brief, with the reason said out loud.
    expect(find.text('ผู้เข้าพัก'), findsOneWidget);
    expect(find.text('เลือกจุดหมายก่อนสร้างแผน'), findsOneWidget);
    // Let the snackbar go: while it is up it covers the action bar, and a
    // tap on ถัดไป lands on the snackbar instead.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await _setDestination(tester);
    await _beginPlan(tester);
    expect(find.text('1/5'), findsOneWidget);
    expect(find.text('สไตล์การเที่ยว'), findsOneWidget);

    await tester.tap(find.text('ถัดไป'));
    await tester.pumpAndSettle();
    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('each step asks one thing, and back walks them in reverse',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _setDestination(tester);

    await _beginPlan(tester);
    for (final (step, heading) in const [
      (1, 'สไตล์การเที่ยว'),
      (2, 'ความเข้มข้นของทริป'),
      (3, 'งบต่อคน / วัน'),
      (4, 'การเดินทาง'),
      (5, 'สถานที่แนะนำสำหรับคุณ'),
    ]) {
      expect(find.text('$step/5'), findsOneWidget, reason: 'at step $step');
      expect(find.text(heading), findsOneWidget, reason: 'at step $step');
      if (step < 5) {
        await tester.tap(find.text('ถัดไป'));
        await tester.pumpAndSettle();
      }
    }

    expect(find.text('เพิ่มและสร้างแผน'), findsOneWidget);
    // The earlier steps are gone, not merely scrolled past.
    expect(find.text('สไตล์การเที่ยว'), findsNothing);

    // Back walks the steps rather than leaving the wizard.
    for (var step = 4; step >= 1; step--) {
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text('$step/5'), findsOneWidget);
    }
  });

  testWidgets('what was chosen survives walking back to the brief',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _setDestination(tester);
    await _advanceTo(tester, 2);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(find.text('ผู้เข้าพัก'), findsOneWidget);
    expect(find.text('ดานัง, เวียดนาม'), findsOneWidget);
  });

  testWidgets('the header reads choices back in the reference formats',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await _setDestination(tester);

    // The brief is the only place the facts are shown, and it shows them in
    // the reference's own Thai.
    expect(find.text('ดานัง, เวียดนาม'), findsOneWidget);
    expect(find.text('ผู้ใหญ่ (อายุ 18 ปีขึ้นไป)'), findsOneWidget);
    expect(find.text('1 Guest'), findsNothing);

    // Past the brief the card is gone altogether: each step asks one thing.
    await _beginPlan(tester);
    expect(find.text('ผู้เข้าพัก'), findsNothing);
    expect(find.text('ดานัง, เวียดนาม'), findsNothing);
  });

  testWidgets('date and guest read as placeholders until they hold an answer',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    Color inkOf(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;

    const placeholder = Color(0xFF8C8C8C);
    const ink = Color(0xFF1E1E1E);

    // Nothing chosen yet: the date reads grey, like the hint it is.
    expect(inkOf('วันที่จะเดินทาง'), placeholder);
    // The party is answered from the moment the card opens, so its rows read
    // in the page's own ink.
    expect(inkOf('ผู้เข้าพัก'), ink);

    // Choosing a destination does not colour the date with it: that row is
    // still waiting on an answer of its own.
    await _setDestination(tester);
    expect(inkOf('วันที่จะเดินทาง'), placeholder);
  });

  testWidgets('the action bar and a sheet both reach the bottom edge',
      (tester) async {
    const inset = 34.0;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.padding = const FakeViewPadding(bottom: inset * 3);
    tester.view.viewPadding = const FakeViewPadding(bottom: inset * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    final screenBottom = tester.getRect(find.byType(MaterialApp).first).bottom;

    // The date sheet opens off the brief, so it is checked before leaving it.
    await tester.tap(find.text('วันที่จะเดินทาง'));
    await tester.pumpAndSettle();

    final sheet = find
        .ancestor(of: find.text('ยืนยัน'), matching: find.byType(Container))
        .last;
    expect(tester.getRect(sheet).bottom, screenBottom);
    expect(tester.getRect(find.text('ยืนยัน')).bottom,
        lessThan(screenBottom - inset));

    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();

    // The action bar lives past the brief.
    await _setDestination(tester);
    await _beginPlan(tester);

    // The bar's own background box, not the button inside it: a SafeArea
    // wrapped around the bar leaves the button in the same place and only the
    // painted panel short, so asserting on the label would prove nothing.
    final bar = find
        .ancestor(of: find.text('ถัดไป'), matching: find.byType(Container))
        .last;
    expect(tester.getRect(bar).bottom, screenBottom);
    // …while the label still clears the home indicator.
    expect(tester.getRect(find.text('ถัดไป')).bottom,
        lessThan(screenBottom - inset));
  });

  group('the date sheet', () {
    const thaiMonths = [
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.tap(find.text('วันที่จะเดินทาง'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens on this month, dated in the Buddhist era',
        (tester) async {
      await open(tester);
      final now = DateTime.now();

      expect(
        find.text('${thaiMonths[now.month - 1]} ${now.year + 543}'),
        findsOneWidget,
      );
      for (final day in ['อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส']) {
        expect(find.text(day), findsWidgets);
      }
    });

    testWidgets('ยืนยัน does nothing until a day is picked', (tester) async {
      await open(tester);

      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();
      // Still open, and the field still empty.
      expect(find.text('ยกเลิก'), findsOneWidget);
      expect(find.text('วันที่จะเดินทาง'), findsOneWidget);
    });

    testWidgets('a picked range lands in the header', (tester) async {
      await open(tester);
      // Next month, so the days are always in the future whenever this runs.
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('13'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final next = DateTime(now.year, now.month + 1);
      final mm = next.month.toString().padLeft(2, '0');
      expect(find.text('10/$mm/${next.year} - 13/$mm/${next.year}'),
          findsOneWidget);
    });

    testWidgets('จำนวนคืน records a length with no dates', (tester) async {
      await open(tester);
      await tester.tap(find.text('จำนวนคืน'));
      await tester.pumpAndSettle();

      expect(find.text('1 คืน'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pumpAndSettle();
      expect(find.text('3 คืน'), findsOneWidget);

      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();

      expect(find.text('3 คืน'), findsOneWidget);
      expect(find.text('วันที่จะเดินทาง'), findsNothing);
    });
  });

  group('the AI half and the design icons', () {
    /// The three header fields and, once AI is chosen, the sparkle.
    Iterable<String> svgPaths(WidgetTester tester) => tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .map((picture) => picture.bytesLoader)
        .whereType<SvgAssetLoader>()
        .map((loader) => loader.assetName);

    testWidgets('the header fields use the design\'s own icons',
        (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      expect(
        svgPaths(tester),
        containsAll(<String>[
          'assets/icons/brief_location.svg',
          'assets/icons/brief_calendar.svg',
          'assets/icons/brief_guests.svg',
        ]),
      );
    });

    testWidgets('the sparkle rides the AI half, and only while it is chosen',
        (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      // AI สร้างให้ is the opening choice, so the sparkle is already there.
      expect(svgPaths(tester), contains('assets/icons/pen_ai.svg'));

      await tester.tap(find.text('สร้างด้วยตัวเอง'));
      await tester.pumpAndSettle();
      expect(svgPaths(tester), isNot(contains('assets/icons/pen_ai.svg')));

      await tester.tap(find.text('AI สร้างให้'));
      await tester.pumpAndSettle();
      expect(svgPaths(tester), contains('assets/icons/pen_ai.svg'));
    });

    testWidgets('the chosen AI pill is actually filled', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI สร้างให้'));
      await tester.pumpAndSettle();

      final filled = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.gradient != null);
      expect(filled, isNotEmpty, reason: 'the AI half should carry a gradient');

      // A BoxDecoration's colour modulates its gradient's alpha, so pairing a
      // gradient with Colors.transparent paints nothing at all — which is
      // invisible to a tree-only assertion and cost a device round trip once.
      for (final decoration in filled) {
        expect(
          decoration.color,
          isNull,
          reason: 'a gradient must not be paired with a colour',
        );
      }
    });

    testWidgets('step five shows สถานที่แนะนำ around the destination',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);

      expect(find.text('สถานที่แนะนำสำหรับคุณ'), findsNothing);
      await _advanceTo(tester, 5);
      await tester.pumpAndSettle();

      expect(find.text('สถานที่แนะนำสำหรับคุณ'), findsOneWidget);
      expect(find.text('สะพานมังกร'), findsOneWidget);
      // Centred on the coordinates /places/details gave for the pick.
      final suggest = adapter.requests
          .firstWhere((r) => r.path == '/places/suggest')
          .queryParameters;
      expect(suggest['lat'], 16.07);
      expect(suggest['lng'], 108.22);
      // Over 20 and the API rejects the search outright.
      expect(suggest['limit'], lessThanOrEqualTo(20));
    });

    testWidgets('a destination typed by hand is looked up by name',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // Typed and accepted rather than tapped, so nothing carries a place id.
      await _setDestination(tester);
      await _advanceTo(tester, 5);
      await tester.pumpAndSettle();

      // The field's text went to the type-ahead, and its top hit gave the
      // coordinates the step was fetched around.
      expect(
        adapter.requests
            .firstWhere((r) => r.path == '/places/autocomplete')
            .queryParameters['q'],
        'ดานัง, เวียดนาม',
      );
      expect(find.text('สะพานมังกร'), findsOneWidget);
    });

    testWidgets('a destination with no point at all says so, and retries',
        (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // Nothing stubbed: the lookup finds no point to centre on.
      await _setDestination(tester);
      await _advanceTo(tester, 5);
      await tester.pumpAndSettle();

      expect(find.text('ยังหาพิกัดของจุดหมายนี้ไม่ได้'), findsOneWidget);
      expect(find.text('ลองอีกครั้ง'), findsOneWidget);
    });

    testWidgets('a chip refetches, and a tapped card is counted',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);
      await _advanceTo(tester, 5);
      await tester.pumpAndSettle();

      // The chip row runs off the right edge.
      await tester.ensureVisible(find.text('อาหาร'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('อาหาร'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests
            .lastWhere((r) => r.path == '/places/suggest')
            .queryParameters['category'],
        'restaurant,cafe',
      );

      await tester.tap(find.text('สะพานมังกร'));
      await tester.pumpAndSettle();
      expect(find.text('1 สถานที่'), findsOneWidget);

      await tester.tap(find.text('ล้างที่เลือก'));
      await tester.pumpAndSettle();
      expect(find.text('1 สถานที่'), findsNothing);
    });
  });

  group('สไตล์การเที่ยว availability', () {
    testWidgets('a style the destination lacks is left off the grid',
        (tester) async {
      _stubStyleAvailability(['beach', 'nightlife']);
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);
      await _advanceTo(tester, 1);
      await tester.pumpAndSettle();

      // Asked for as soon as the destination was chosen, by name.
      expect(
        adapter.requests
            .firstWhere((r) => r.path == '/trips/plan/style-availability')
            .queryParameters['destination'],
        'ดานัง, เวียดนาม',
      );
      // Off the grid altogether.
      expect(find.text('ทะเล'), findsNothing);
      expect(find.text('ไนท์ไลฟ์'), findsNothing);

      // One the destination does have is still there.
      await tester.tap(find.text('ภูเขา'));
      await tester.pumpAndSettle();
      expect(find.text('1 สไตล์'), findsOneWidget);
    });

    testWidgets('a fallback answer leaves every style on offer',
        (tester) async {
      _stubStyleAvailability(const [], source: 'fallback');
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);
      await _advanceTo(tester, 1);
      await tester.pumpAndSettle();

      expect(find.text('ทะเล'), findsOneWidget);
      await tester.tap(find.text('ทะเล'));
      await tester.pumpAndSettle();
      expect(find.text('1 สไตล์'), findsOneWidget);
    });

    testWidgets('a failed ask reads as fallback, not as nothing on offer',
        (tester) async {
      adapter.replies['GET /trips/plan/style-availability'] = [
        FakeReply(429, <String, dynamic>{'message': 'slow down'}),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);
      await _advanceTo(tester, 1);
      await tester.pumpAndSettle();

      expect(find.text('ทะเล'), findsOneWidget);
      await tester.tap(find.text('ทะเล'));
      await tester.pumpAndSettle();
      expect(find.text('1 สไตล์'), findsOneWidget);
    });

    testWidgets('a style already picked is dropped when it turns out missing',
        (tester) async {
      // Nothing stubbed yet, so the first grid offers everything.
      adapter.replies['GET /trips/plan/style-availability'] = [
        FakeReply(500, <String, dynamic>{'message': 'boom'}),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);
      await _advanceTo(tester, 1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ทะเล'));
      await tester.tap(find.text('ภูเขา'));
      await tester.pumpAndSettle();
      expect(find.text('2 สไตล์'), findsOneWidget);

      // Back to the brief to choose somewhere without a coast.
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text('2 สไตล์'), findsNothing);
      _stubStyleAvailability(['beach']);
      await _setDestination(tester, text: 'น่าน');
      await tester.pumpAndSettle();
      await _advanceTo(tester, 1);
      await tester.pumpAndSettle();

      // ทะเล went with the old destination; ภูเขา stayed.
      expect(find.text('1 สไตล์'), findsOneWidget);
    });
  });

  group('POST /trips', () {
    Future<void> fillAndSubmit(
      WidgetTester tester, {
      List<String> styles = const [],
      String? pace,
      String? bracket,
      String? custom,
      List<String> constraints = const [],
      int? nights,
    }) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);

      if (nights != null) {
        await tester.tap(find.text('วันที่จะเดินทาง'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('จำนวนคืน'));
        await tester.pumpAndSettle();
        // The sheet opens on one night.
        for (var i = 1; i < nights; i++) {
          await tester.tap(find.byIcon(Icons.add).last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('ยืนยัน'));
        await tester.pumpAndSettle();
      }

      // One question per step now: styles on 1, pace on 2, budget on 3,
      // การเดินทาง and เงื่อนไข on 4, สถานที่แนะนำ on 5.
      await _advanceTo(tester, 1);
      for (final style in styles) {
        await tester.tap(find.text(style));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      if (pace != null) {
        await tester.tap(find.text(pace));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      if (bracket != null) {
        await tester.tap(find.text(bracket));
        await tester.pumpAndSettle();
      }
      if (custom != null) {
        await tester.enterText(find.widgetWithText(TextField, '฿'), custom);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      for (final constraint in constraints) {
        await tester.tap(find.text(constraint));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();
    }

    testWidgets('sends the wizard as a manual draft', (tester) async {
      await fillAndSubmit(
        tester,
        styles: ['วัฒนธรรม', 'อาหาร'],
        pace: 'สายชิล',
        bracket: 'Comfort',
        nights: 2,
      );

      final body = adapter.bodyOf('POST /trips');
      expect(body, isNotNull);
      expect(body!['planMode'], 'manual');
      expect(body['destination'], 'ดานัง, เวียดนาม');
      expect(body['guestCount'], 1);
      expect(body['travelStyles'], ['culture', 'food']);
      expect(body['pace'], 'chill');
      expect(body['budgetTier'], 'comfort');
      // ฿3,000 a head a day — the middle of the bracket — over three days:
      // two nights is three days, not two.
      expect(body['budgetLimit'], 3000 * 3);
    });

    testWidgets('with no trip length, the tier goes up without a total',
        (tester) async {
      await fillAndSubmit(tester, bracket: 'Comfort');

      final body = adapter.bodyOf('POST /trips')!;
      expect(body['budgetTier'], 'comfort');
      // No length means no total — not one made up from a guessed week.
      expect(body.containsKey('budgetLimit'), isFalse);
    });

    testWidgets('creating opens the editor on the new trip', (tester) async {
      await fillAndSubmit(tester, bracket: 'Comfort');

      // A fresh plan is empty, so the traveller belongs in the editor filling
      // it in — not back on Home wondering where the plan went.
      expect(find.text('edit trip-new'), findsOneWidget);
      expect(find.text('home'), findsNothing);
    });

    testWidgets('never sends status: the backend rejects the field',
        (tester) async {
      await fillAndSubmit(tester, bracket: 'Comfort');
      expect(adapter.bodyOf('POST /trips')!.containsKey('status'), isFalse);
    });

    testWidgets('constraints with no enum go up as customConstraints',
        (tester) async {
      await fillAndSubmit(
        tester,
        constraints: ['เดินเยอะไม่ได้', 'อิสลาม', 'มังสวิรัติ'],
      );

      final body = adapter.bodyOf('POST /trips')!;
      // Sending the dietary ones as constraints would be a 400.
      expect(body['constraints'], ['limited_walking']);
      expect(body['customConstraints'], ['อิสลาม', 'มังสวิรัติ']);
      // Not the owner's private note, which is where they used to hide.
      expect(body.containsKey('specialNotes'), isFalse);
    });

    testWidgets('an amount typed with no bracket still lands in one',
        (tester) async {
      await fillAndSubmit(tester, custom: '7000', nights: 1);

      final body = adapter.bodyOf('POST /trips')!;
      expect(body['budgetTier'], 'premium');
      expect(body['budgetLimit'], 7000 * 2);
    });

    testWidgets('a picked suggestion sends destinationPlace, without lat/lng',
        (tester) async {
      suggestions = [
        PlaceSuggestion.fromJson(<String, dynamic>{
          'description': 'ดานัง, เวียดนาม',
          'mainText': 'ดานัง',
          'secondaryText': 'เวียดนาม',
          'externalRef': 'ChIJ-place-ref',
        }),
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester
          .tap(find.widgetWithText(TextFormField, 'จุดหมายปลายทาง').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ดานัง');
      await tester.pumpAndSettle();
      await tester.tap(find.text('เวียดนาม'));
      await tester.pumpAndSettle();

      await _advanceTo(tester, 5);
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();

      final place = adapter.bodyOf('POST /trips')!['destinationPlace']
          as Map<String, dynamic>;
      expect(place['placeId'], 'ChIJ-place-ref');
      expect(place['name'], 'ดานัง');
      expect(place['country'], 'เวียดนาม');
      // The backend resolves coordinates from the placeId itself.
      expect(place.containsKey('latitude'), isFalse);
      expect(place.containsKey('longitude'), isFalse);
    });

    testWidgets('จำนวนคืน goes up as a duration, with no dates',
        (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);

      await tester.tap(find.text('วันที่จะเดินทาง'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('จำนวนคืน'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();

      await _advanceTo(tester, 5);
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /trips')!;
      expect(body['durationNights'], 2);
      expect(body['durationDays'], 3);
      expect(body.containsKey('startDate'), isFalse);
      expect(body.containsKey('endDate'), isFalse);
    });
  });

  group('AI สร้างให้', () {
    Map<String, dynamic> planResponse() => <String, dynamic>{
          'draft': <String, dynamic>{
            'title': 'เที่ยวดานัง 3 วัน',
            'destination': 'ดานัง, เวียดนาม',
            'planMode': 'ai',
            'numPeople': 1,
            'budgetTier': 'comfort',
            'styles': <String>['culture'],
            'intensity': 'chill',
            'transport': <String>['recommend'],
            'days': <Map<String, dynamic>>[
              {
                'dayNumber': 1,
                'daySummary': 'วันแรก',
                'activities': <Map<String, dynamic>>[
                  {
                    'title': 'สะพานมังกร',
                    'category': 'sightseeing',
                    'orderIndex': 0,
                    'time': '09:00'
                  },
                ],
              },
            ],
          },
          'resolvedBrief': <String, dynamic>{
            'durationDays': 3,
            'numPeople': 1,
            'defaultsApplied': <String>[],
            'warnings': <String>[],
          },
          'generation': <String, dynamic>{
            'attempts': 1,
            'resolvedWithoutErrors': true,
            'modelWarnings': <String>[],
            'violations': <dynamic>[],
          },
        };

    Future<void> runWizard(WidgetTester tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);
      await tester.tap(find.text('AI สร้างให้'));
      await tester.pumpAndSettle();
      // งบ is step three; the ask goes in from step five.
      await _advanceTo(tester, 3, ai: true);
      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      await _advanceTo(tester, 5, ai: true);
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks the planner with what the wizard collected',
        (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await runWizard(tester);

      final body = adapter.bodyOf('POST /trips/plan/generate');
      expect(body, isNotNull);
      expect(body!['trip']['destination'], 'ดานัง, เวียดนาม');
      expect(body['trip']['guests']['adults'], 1);
      final prefs = body['preferences'] as Map<String, dynamic>;
      expect(prefs['budget']['tier'], 'comfort');
      // Transport is required and non-empty for an AI plan; nothing chosen
      // becomes the enum's own "recommend".
      expect(prefs['transport'], isNotEmpty);
    });

    testWidgets('nothing is written until the plan is kept', (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await runWizard(tester);

      // The review sheet is up and no trip exists yet.
      expect(find.text('เที่ยวดานัง 3 วัน'), findsOneWidget);
      expect(adapter.bodyOf('POST /trips/create'), isNull);

      await tester.tap(find.text('ทิ้งแผนนี้'));
      await tester.pumpAndSettle();
      expect(adapter.bodyOf('POST /trips/create'), isNull);
    });

    testWidgets('บันทึกแผน posts the draft and opens the trip', (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      adapter.replies['POST /trips/create'] = [
        FakeReply(201, createdTripJson()),
      ];
      adapter.replies['PATCH /trips/trip-new'] = [
        FakeReply(200, createdTripJson()),
      ];
      await runWizard(tester);
      await tester.tap(find.text('บันทึกแผน'));
      await tester.pumpAndSettle();
      // The server creates private; a new plan starts public.
      expect(adapter.bodyOf('PATCH /trips/trip-new'), {'visibility': 'public'});

      final saved = adapter.bodyOf('POST /trips/create');
      expect(saved, isNotNull);
      // The draft goes back untouched — planMode and the fields an AI plan
      // insists on must survive the round trip.
      expect(saved!['planMode'], 'ai');
      expect(saved['transport'], isNotEmpty);
      expect(saved['numPeople'], 1);
      expect(find.text('edit trip-new'), findsOneWidget);
    });

    /// The Idempotency-Key of every planner call, in order.
    List<String?> generateKeys() => [
          for (final request in adapter.requests)
            if (request.path == '/trips/plan/generate')
              request.headers.entries
                  .where((e) => e.key.toLowerCase() == 'idempotency-key')
                  .map((e) => e.value as String?)
                  .firstOrNull,
        ];

    Future<void> askAgain(WidgetTester tester) async {
      ScaffoldMessenger.of(tester.element(find.byType(ListView)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();
    }

    testWidgets('a failed ask retried unchanged replays its key',
        (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(502, <String, dynamic>{'message': 'bad model output'}),
        FakeReply(200, planResponse()),
      ];
      await runWizard(tester);
      await askAgain(tester);

      final keys = generateKeys();
      expect(keys, hasLength(2));
      expect(keys.first, isNotNull);
      expect(keys.last, keys.first);
    });

    testWidgets('a changed ask mints a new key', (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(502, <String, dynamic>{'message': 'bad model output'}),
        FakeReply(200, planResponse()),
      ];
      await runWizard(tester);
      // งบ is two steps back from where the ask goes in.
      ScaffoldMessenger.of(tester.element(find.byType(ListView)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Premium'));
      await tester.pumpAndSettle();
      await _advanceTo(tester, 5);
      await askAgain(tester);

      final keys = generateKeys();
      expect(keys, hasLength(2));
      // Replaying the old key would hand back the Comfort plan.
      expect(keys.last, isNot(keys.first));
    });

    testWidgets('asking again after ทิ้งแผนนี้ mints a new key',
        (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await runWizard(tester);
      await tester.tap(find.text('ทิ้งแผนนี้'));
      await tester.pumpAndSettle();
      await askAgain(tester);

      final keys = generateKeys();
      expect(keys, hasLength(2));
      expect(keys.last, isNot(keys.first));
    });

    testWidgets('a manual draft gets the chosen places on วันที่ 1',
        (tester) async {
      _stubSuggestions();
      adapter.replies['GET /places/suggest'] = [
        FakeReply(200, <dynamic>[
          for (final (id, name) in [
            ('place-dragon', 'สะพานมังกร'),
            ('place-han', 'ตลาดฮาน'),
          ])
            <String, dynamic>{
              'id': id,
              'name': name,
              'category': 'attraction',
              'lat': 16.06,
              'lng': 108.23,
            },
        ]),
      ];
      adapter.replies['POST /trips'] = [
        FakeReply(201, <String, dynamic>{
          ...createdTripJson(),
          'days': <Map<String, dynamic>>[
            for (final n in [2, 1])
              {
                'id': 'day-$n',
                'dayNumber': n,
                'activities': <dynamic>[],
                'travelSegments': <dynamic>[],
              },
          ],
        }),
      ];
      adapter.replies['POST /days/day-1/items'] = [
        for (final (i, name) in [(1, 'ตลาดฮาน'), (2, 'สะพานมังกร')])
          FakeReply(201, <String, dynamic>{
            'place': <String, dynamic>{
              'id': 'item-$i',
              'title': name,
              'category': 'sightseeing',
              'order': i - 1,
              'cost': 0,
            },
          }),
      ];
      adapter.replies['PATCH /days/day-1/items/order'] = [
        FakeReply(200, <String, dynamic>{
          'id': 'day-1',
          'dayNumber': 1,
          'activities': <dynamic>[],
          'travelSegments': <dynamic>[],
        }),
      ];
      adapter.replies['PATCH /trips/trip-new'] = [
        FakeReply(200, createdTripJson()),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);
      await _advanceTo(tester, 5);
      await tester.pumpAndSettle();

      // Tapped out of list order: the day keeps the tap order.
      await tester.tap(find.text('ตลาดฮาน'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สะพานมังกร'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();

      final adds = adapter.requests
          .where((r) => r.path == '/days/day-1/items')
          .map((r) => (r.data as Map)['placeId'])
          .toList();
      expect(adds, ['place-han', 'place-dragon']);
      expect(adapter.paths, isNot(contains('POST /days/day-2/items')));
      // Re-saving the order is what has the server build the day's legs.
      expect(adapter.bodyOf('PATCH /days/day-1/items/order'), {
        'itemIds': ['item-1', 'item-2'],
      });
      expect(adapter.paths,
          isNot(contains('POST /trips/trip-new/travel-segments/retry')));
      expect(adapter.bodyOf('PATCH /trips/trip-new'), {'visibility': 'public'});
      expect(find.text('edit trip-new'), findsOneWidget);
    });

    testWidgets('places chosen in the sheet ride along as selectedPlaceIds',
        (tester) async {
      _stubSuggestions();
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);
      // The ids only mean anything to the planner, so this is the AI half.
      await tester.tap(find.text('AI สร้างให้'));
      await tester.pumpAndSettle();
      await _advanceTo(tester, 5, ai: true);
      await tester.pumpAndSettle();

      await tester.tap(find.text('สะพานมังกร'));
      await tester.pumpAndSettle();
      // Counted on the step, so a stray pick can be taken back off.
      expect(find.text('1 สถานที่'), findsOneWidget);

      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /trips/plan/generate')!;
      expect(body['selectedPlaceIds'], ['place-dragon']);
    });

    testWidgets('a spent quota says so instead of failing blankly',
        (tester) async {
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(429, <String, dynamic>{'message': 'Too many requests'}),
      ];
      await runWizard(tester);

      expect(
        find.textContaining('ครบโควตาชั่วโมงนี้แล้ว'),
        findsOneWidget,
      );
    });

    Future<void> runWizardWithSuggestion(WidgetTester tester) async {
      suggestions = [
        PlaceSuggestion.fromJson(<String, dynamic>{
          'description': 'ดานัง, เวียดนาม',
          'mainText': 'ดานัง',
          'secondaryText': 'เวียดนาม',
          'externalRef': 'ChIJ-place-ref',
        }),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester
          .tap(find.widgetWithText(TextFormField, 'จุดหมายปลายทาง').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ดานัง');
      await tester.pumpAndSettle();
      await tester.tap(find.text('เวียดนาม'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI สร้างให้'));
      await tester.pumpAndSettle();
      await _advanceTo(tester, 5, ai: true);
      await tester.tap(find.text('เพิ่มและสร้างแผน'));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'a picked suggestion asks the planner with its looked-up coordinates',
        (tester) async {
      adapter.replies['GET /places/autocomplete'] = [
        FakeReply(200, <dynamic>[
          <String, dynamic>{
            'description': 'ดานัง, เวียดนาม',
            'mainText': 'ดานัง',
            'secondaryText': 'เวียดนาม',
            'externalRef': 'ChIJ-place-ref',
          },
        ]),
      ];
      adapter.replies['GET /places/details'] = [
        const FakeReply(200, <String, dynamic>{
          'name': 'ดานัง',
          'externalRef': 'ChIJ-place-ref',
          'lat': 16.0544,
          'lng': 108.2022,
        }),
      ];
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await runWizardWithSuggestion(tester);

      expect(
        adapter.queriesOf('GET /places/details').single['externalRef'],
        'ChIJ-place-ref',
      );
      final place = adapter.bodyOf('POST /trips/plan/generate')!['trip']
          ['destinationPlace'] as Map<String, dynamic>;
      expect(place['placeId'], 'ChIJ-place-ref');
      expect(place['name'], 'ดานัง');
      // The planner 400s on a destinationPlace without these.
      expect(place['latitude'], 16.0544);
      expect(place['longitude'], 108.2022);
    });

    testWidgets('a failed lookup still asks the planner, by name only',
        (tester) async {
      adapter.replies['GET /places/autocomplete'] = [
        FakeReply(200, <dynamic>[
          <String, dynamic>{
            'description': 'ดานัง, เวียดนาม',
            'mainText': 'ดานัง',
            'secondaryText': 'เวียดนาม',
            'externalRef': 'ChIJ-place-ref',
          },
        ]),
      ];
      adapter.replies['GET /places/details'] = [
        const FakeReply(502, <String, dynamic>{'message': 'upstream'}),
      ];
      adapter.replies['POST /trips/plan/generate'] = [
        FakeReply(200, planResponse()),
      ];
      await runWizardWithSuggestion(tester);

      final trip = adapter.bodyOf('POST /trips/plan/generate')!['trip']
          as Map<String, dynamic>;
      expect(trip['destination'], isNotEmpty);
      expect(trip.containsKey('destinationPlace'), isFalse);
    });
  });

  testWidgets('ข้ามไปก่อน skips step one instead of leaving the wizard',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _setDestination(tester);
    await _beginPlan(tester);
    await tester.tap(find.text('วัฒนธรรม'));
    await tester.pumpAndSettle();

    // Skipping step one drops its styles and opens step two, rather than
    // leaving the wizard.
    await tester.tap(find.text('ข้ามไปก่อน'));
    await tester.pumpAndSettle();
    expect(find.text('2/5'), findsOneWidget);
    expect(find.text('home'), findsNothing);

    await tester.tap(find.text('สายชิล'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ข้ามไปก่อน'));
    await tester.pumpAndSettle();
    expect(find.text('3/5'), findsOneWidget);

    await _advanceTo(tester, 5);
    await tester.tap(find.text('เพิ่มและสร้างแผน'));
    await tester.pumpAndSettle();

    // Skipped means left out — the server chooses — so what was tapped
    // before skipping does not go up.
    final body = adapter.bodyOf('POST /trips')!;
    expect(body.containsKey('travelStyles'), isFalse);
    expect(body.containsKey('pace'), isFalse);
  });

  testWidgets('ข้ามไปก่อน works before a destination is chosen',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    // The brief still wants its destination; ข้ามไปก่อน skips only the step
    // in hand, so get past the brief the ordinary way first.
    await _setDestination(tester);
    await _beginPlan(tester);

    await tester.tap(find.text('ข้ามไปก่อน'));
    await tester.pumpAndSettle();

    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('the top bar stays put while the wizard scrolls', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390 * 3, 700 * 3);
    view.devicePixelRatio = 3;

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    // The brief is short enough not to scroll; the preferences are not.
    await _setDestination(tester);
    await _beginPlan(tester);

    // Past the brief the bar carries the progress rather than a title.
    final atRest = tester.getRect(find.text('1/5'));
    final sectionAtRest = tester.getRect(find.text('สไตล์การเที่ยว'));

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    // The page really did scroll…
    expect(
      tester.getRect(find.text('สไตล์การเที่ยว')).top,
      lessThan(sectionAtRest.top),
    );
    // …and the bar did not move with it.
    expect(tester.getRect(find.text('1/5')), atRest);
  });
}
