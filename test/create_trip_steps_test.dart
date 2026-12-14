import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

Widget _harness() {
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
            builder: (_, __) => const CreateTripScreen(),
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
Future<void> _setDestination(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(TextFormField, 'Destination').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'ดานัง, เวียดนาม');
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.chevron_right));
  await tester.pumpAndSettle();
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
  await tester.tap(find.widgetWithText(TextFormField, 'Destination').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'ดานัง');
  await tester.pumpAndSettle();
  await tester.tap(find.text('เวียดนาม'));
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

  testWidgets('opens on step one', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('1 จาก 2'), findsOneWidget);
    expect(find.text('สไตล์การเที่ยว'), findsOneWidget);
    expect(find.text('ข้ามไปก่อน'), findsOneWidget);
    expect(find.text('ถัดไป'), findsOneWidget);
    expect(find.text('งบต่อคน / วัน'), findsNothing);
  });

  testWidgets('ถัดไป is inert until a destination is chosen', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text('ถัดไป'));
    await tester.pumpAndSettle();
    expect(find.text('1 จาก 2'), findsOneWidget);

    await _setDestination(tester);
    await tester.tap(find.text('ถัดไป'));
    await tester.pumpAndSettle();
    expect(find.text('2 จาก 2'), findsOneWidget);
  });

  testWidgets('ถัดไป opens step two, ย้อนกลับ comes back', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await _setDestination(tester);

    await tester.tap(find.text('ถัดไป'));
    await tester.pumpAndSettle();

    expect(find.text('2 จาก 2'), findsOneWidget);
    expect(find.text('งบต่อคน / วัน'), findsOneWidget);
    expect(find.text('ที่พัก / โรงแรม'), findsOneWidget);
    expect(find.text('เงื่อนไข / ข้อจำกัด'), findsOneWidget);
    expect(find.text('สร้างแผน'), findsOneWidget);
    expect(find.text('ย้อนกลับ'), findsOneWidget);
    // Step one is gone, not merely scrolled past.
    expect(find.text('สไตล์การเที่ยว'), findsNothing);

    await tester.tap(find.text('ย้อนกลับ'));
    await tester.pumpAndSettle();

    expect(find.text('1 จาก 2'), findsOneWidget);
    expect(find.text('สไตล์การเที่ยว'), findsOneWidget);
    // What was chosen survives the round trip.
    expect(find.text('ดานัง, เวียดนาม'), findsOneWidget);
  });

  testWidgets('the header reads choices back in the reference formats',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('ผู้ใหญ่, 1 คน'), findsOneWidget);
    expect(find.text('1 Guest'), findsNothing);
  });

  testWidgets('date and guest read as placeholders until they hold an answer',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    Color inkOf(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;

    // Nothing chosen yet: both read grey, like the hint they are.
    const placeholder = Color(0xFF8C8C8C);
    const ink = Color(0xFF1E1E1E);
    expect(inkOf('Date'), placeholder);
    expect(inkOf('ผู้ใหญ่, 1 คน'), placeholder);

    // A party the traveller actually picked reads in the page's own ink.
    await tester.tap(find.text('ผู้ใหญ่, 1 คน'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยืนยัน'));
    await tester.pumpAndSettle();

    expect(inkOf('ผู้ใหญ่, 2 คน'), ink);
    // The date is still untouched, so it has not changed with it.
    expect(inkOf('Date'), placeholder);
  });

  testWidgets('the action bar and the guest sheet reach the bottom edge',
      (tester) async {
    const inset = 34.0;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.padding = const FakeViewPadding(bottom: inset * 3);
    tester.view.viewPadding = const FakeViewPadding(bottom: inset * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    final screenBottom = tester.getRect(find.byType(MaterialApp).first).bottom;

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

    await tester.tap(find.text('ผู้ใหญ่, 1 คน'));
    await tester.pumpAndSettle();

    final sheet = find
        .ancestor(of: find.text('ยืนยัน'), matching: find.byType(Container))
        .last;
    expect(tester.getRect(sheet).bottom, screenBottom);
    expect(tester.getRect(find.text('ยืนยัน')).bottom,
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
      await tester.tap(find.text('Date'));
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
      expect(find.text('Date'), findsOneWidget);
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
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('3 คืน'), findsOneWidget);

      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();

      expect(find.text('3 คืน'), findsOneWidget);
      expect(find.text('Date'), findsNothing);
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
          'assets/icons/field_location.svg',
          'assets/icons/field_calendar.svg',
          'assets/icons/field_guests.svg',
        ]),
      );
    });

    testWidgets('the sparkle rides the AI half, and only while it is chosen',
        (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      // สร้างด้วยตัวเอง is the opening choice, so no sparkle yet.
      expect(svgPaths(tester), isNot(contains('assets/icons/ai_sparkle.svg')));

      await tester.tap(find.text('AI จัดแผนให้'));
      await tester.pumpAndSettle();
      expect(svgPaths(tester), contains('assets/icons/ai_sparkle.svg'));

      await tester.tap(find.text('สร้างด้วยตัวเอง'));
      await tester.pumpAndSettle();
      expect(svgPaths(tester), isNot(contains('assets/icons/ai_sparkle.svg')));
    });

    testWidgets('the chosen AI pill is actually filled', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI จัดแผนให้'));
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

    testWidgets('step two carries the explore banner', (tester) async {
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _setDestination(tester);

      expect(find.text('ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ'), findsNothing);
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      expect(find.text('ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ'), findsOneWidget);
      expect(svgPaths(tester), contains('assets/icons/explore_compass.svg'));

      // A destination typed free-hand carries no place id, and nothing in
      // the world matches it either, so there is no point to centre on.
      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();
      expect(
        find.text('ยังหาพิกัดของจุดหมายนี้ไม่ได้ ลองเลือกจุดหมายอีกครั้ง'),
        findsOneWidget,
      );
    });

    testWidgets('a destination typed by hand is looked up by name',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // Typed and accepted rather than tapped, so nothing carries a place id.
      await _setDestination(tester);
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();

      // The field's text went to the type-ahead, and its top hit gave the
      // coordinates the sheet opened on.
      expect(
        adapter.requests
            .firstWhere((r) => r.path == '/places/autocomplete')
            .queryParameters['q'],
        'ดานัง, เวียดนาม',
      );
      expect(find.text('แนะนำสถานที่'), findsOneWidget);
      expect(find.text('สะพานมังกร'), findsOneWidget);
    });

    testWidgets('สำรวจ opens แนะนำสถานที่ around the destination',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();

      expect(find.text('แนะนำสถานที่'), findsOneWidget);
      expect(find.text('สะพานมังกร'), findsOneWidget);
      // The picker hands its choices back; it never writes a stop.
      expect(find.text('ใช้สถานที่นี้'), findsOneWidget);
      expect(find.text('ถัดไป'), findsNothing);

      // Centred on the coordinates /places/details gave for the pick.
      final suggest = adapter.requests
          .firstWhere((r) => r.path == '/places/suggest')
          .queryParameters;
      expect(suggest['lat'], 16.07);
      expect(suggest['lng'], 108.22);
    });

    testWidgets('a dismissed sheet leaves the earlier picks alone',
        (tester) async {
      _stubSuggestions();
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await _pickSuggestedDestination(tester);
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();
      // Only the card's own button picks it, not the card body.
      await tester.tap(find.text('เพิ่มแผน'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ใช้สถานที่นี้'));
      await tester.pumpAndSettle();

      // Reopened, the sheet shows the pick again, and backing out keeps it.
      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();
      expect(find.text('จะส่งให้ AI จัดลงแผนให้'), findsOneWidget);
      await tester.tap(find.text('ยกเลิก'));
      await tester.pumpAndSettle();

      expect(find.text('สถานที่ที่เลือกไว้ 1 แห่ง'), findsOneWidget);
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
        await tester.tap(find.text('Date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('จำนวนคืน'));
        await tester.pumpAndSettle();
        // The sheet opens on one night.
        for (var i = 1; i < nights; i++) {
          await tester.tap(find.byIcon(Icons.add));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('ยืนยัน'));
        await tester.pumpAndSettle();
      }

      for (final style in styles) {
        await tester.tap(find.text(style));
        await tester.pumpAndSettle();
      }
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
      for (final constraint in constraints) {
        await tester.tap(find.text(constraint));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('สร้างแผน'));
      await tester.pumpAndSettle();
    }

    testWidgets('sends the wizard as a manual draft', (tester) async {
      await fillAndSubmit(
        tester,
        styles: ['วัฒนธรรม', 'อาหาร'],
        pace: 'Chill',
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
      await tester.tap(find.widgetWithText(TextFormField, 'Destination').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ดานัง');
      await tester.pumpAndSettle();
      await tester.tap(find.text('เวียดนาม'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สร้างแผน'));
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

      await tester.tap(find.text('Date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('จำนวนคืน'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สร้างแผน'));
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /trips')!;
      expect(body['durationNights'], 2);
      expect(body['durationDays'], 3);
      expect(body.containsKey('startDate'), isFalse);
      expect(body.containsKey('endDate'), isFalse);
    });
  });

  group('AI จัดแผนให้', () {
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
      await tester.tap(find.text('AI จัดแผนให้'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สร้างแผน'));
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
      await runWizard(tester);
      await tester.tap(find.text('บันทึกแผน'));
      await tester.pumpAndSettle();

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
      await tester.tap(find.text('สร้างแผน'));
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
      await tester.tap(find.text('Premium'));
      await tester.pumpAndSettle();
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
      await tester.tap(find.text('AI จัดแผนให้'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('สำรวจ'));
      await tester.pumpAndSettle();
      // Only the card's own button picks it, not the card body.
      await tester.tap(find.text('เพิ่มแผน'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ใช้สถานที่นี้'));
      await tester.pumpAndSettle();

      // Shown on the wizard, so a stray pick can be taken back off.
      expect(find.text('สถานที่ที่เลือกไว้ 1 แห่ง'), findsOneWidget);

      await tester.tap(find.text('สร้างแผน'));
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
      await tester.tap(find.widgetWithText(TextFormField, 'Destination').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ดานัง');
      await tester.pumpAndSettle();
      await tester.tap(find.text('เวียดนาม'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI จัดแผนให้'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สร้างแผน'));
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
    await tester.tap(find.text('วัฒนธรรม'));
    await tester.tap(find.text('Chill'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ข้ามไปก่อน'));
    await tester.pumpAndSettle();

    expect(find.text('2 จาก 2'), findsOneWidget);
    expect(find.text('home'), findsNothing);

    await tester.tap(find.text('สร้างแผน'));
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

    await tester.tap(find.text('ข้ามไปก่อน'));
    await tester.pumpAndSettle();

    expect(find.text('2 จาก 2'), findsOneWidget);
  });

  testWidgets('the top bar stays put while the wizard scrolls', (tester) async {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390 * 3, 700 * 3);
    view.devicePixelRatio = 3;

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    final atRest = tester.getRect(find.text('สร้างทริปของคุณ'));
    final sectionAtRest = tester.getRect(find.text('สไตล์การเที่ยว'));

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    // The page really did scroll…
    expect(
      tester.getRect(find.text('สไตล์การเที่ยว')).top,
      lessThan(sectionAtRest.top),
    );
    // …and the bar did not move with it.
    expect(tester.getRect(find.text('สร้างทริปของคุณ')), atRest);
  });
}
