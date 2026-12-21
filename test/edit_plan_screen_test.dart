import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/location_access/presentation/providers/location_providers.dart';
import 'package:pluno/features/location_access/domain/location_service.dart';
import 'package:pluno/features/location_access/data/location_permission_store.dart';
import 'package:pluno/shared/widgets/cover_image.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_audience_chip.dart';
import 'package:pluno/features/create_trip/presentation/widgets/location_picker_sheet.dart';
import 'package:pluno/features/create_trip/presentation/widgets/travel_leg_sheet.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/constants/app_constants.dart';
import 'package:pluno/features/create_trip/domain/plan_labels.dart';
import 'package:pluno/features/create_trip/presentation/widgets/budget_sheets.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/features/create_trip/presentation/edit_trip_screen.dart';
import 'package:pluno/features/create_trip/presentation/widgets/add_place_sheet.dart';
import 'package:pluno/features/create_trip/presentation/widgets/photo_choice_sheet.dart';
import 'package:pluno/features/create_trip/presentation/widgets/trip_identity_sheet.dart';
import 'package:pluno/features/create_trip/presentation/create_trip_screen.dart';
import 'package:pluno/features/create_trip/presentation/widgets/plan_budget_tab.dart';

import 'support/fake_api.dart';

late FakeAdapter adapter;

/// A trip with dates, a brief and a two-stop first day — enough for every
/// number the hero prints.
Map<String, dynamic> _tripJson({
  List<Map<String, dynamic>>? days,
  Map<String, dynamic>? schedule,
}) =>
    <String, dynamic>{
      'id': 'trip-1',
      'ownerId': 'u1',
      'title': 'หลวงพระบาง, ลาว',
      'destination': 'หลวงพระบาง, ลาว',
      'status': 'draft',
      'schedule': schedule ??
          <String, dynamic>{
            'startDate': '2026-08-20',
            'endDate': '2026-08-22',
            'durationDays': 3,
            'durationNights': 2,
          },
      'budgetLimit': 60000,
      'totalBudget': 0,
      'brief': <String, dynamic>{
        'intensity': 'active',
        'transport': <String>['public_transit'],
        'styles': <String>['culture', 'food', 'nightlife'],
      },
      'isSaved': false,
      'isLiked': false,
      'likeCount': 0,
      'remixCount': 0,
      'days': days ?? const <Map<String, dynamic>>[],
      'createdAt': '2026-09-09T00:00:00.000Z',
      'updatedAt': '2026-09-09T00:00:00.000Z',
    };

/// วันที่ 1 with two stops: the second describes how the traveller got there,
/// and the server measured the same leg.
List<Map<String, dynamic>> _filledDay() => [
      <String, dynamic>{
        'id': 'd1',
        'dayNumber': 1,
        'date': '2026-08-20',
        'activities': <Map<String, dynamic>>[
          {
            'id': 's1',
            'title': 'วัดเชียงทอง',
            'category': 'sightseeing',
            'order': 0,
            'time': '08:30',
            'notes': 'วัดคู่บ้านคู่เมือง ศิลปะล้านช้าง',
            'cost': 300,
          },
          {
            'id': 's2',
            'title': 'ตลาดมืด',
            'category': 'food',
            'order': 1,
            'time': '18:00',
            'cost': 0,
            'travelFromPrevious': {
              'type': 'rental_car',
              'durationMin': 15,
              'costAmount': 3500,
            },
          },
        ],
        'travelSegments': <Map<String, dynamic>>[
          {
            'id': 'seg1',
            'dayId': 'd1',
            'fromPlaceId': 's1',
            'toPlaceId': 's2',
            'order': 0,
            'travelMode': 'DRIVE',
            'routeStatus': 'CALCULATED',
            'durationMinutes': 12,
          },
        ],
      },
    ];

/// วันที่ 1 with two stops whose leg the server could not route. [located]
/// gives both stops coordinates; without them routing can never succeed.
List<Map<String, dynamic>> _failedLegDay({bool located = true}) => [
      <String, dynamic>{
        'id': 'd1',
        'dayNumber': 1,
        'date': '2026-08-20',
        'activities': <Map<String, dynamic>>[
          {
            'id': 's1',
            'title': 'วัดเชียงทอง',
            'category': 'sightseeing',
            'order': 0,
            'time': '08:30',
            'cost': 0,
            if (located)
              'location': {'name': 'วัดเชียงทอง', 'lat': 19.89, 'lng': 102.14},
          },
          {
            'id': 's2',
            'title': 'ตลาดมืด',
            'category': 'food',
            'order': 1,
            'time': '18:00',
            'cost': 0,
            'location': {'name': 'ตลาดมืด', 'lat': 19.88, 'lng': 102.13},
          },
        ],
        'travelSegments': <Map<String, dynamic>>[
          {
            'id': 'seg1',
            'dayId': 'd1',
            'fromPlaceId': 's1',
            'toPlaceId': 's2',
            'order': 0,
            'travelMode': 'DRIVE',
            'routeStatus': 'FAILED',
          },
        ],
      },
    ];

/// Day 1 from [_filledDay] plus a second day, to prove the picker swaps them.
List<Map<String, dynamic>> _twoDays() => [
      ..._filledDay(),
      <String, dynamic>{
        'id': 'd2',
        'dayNumber': 2,
        'date': '2026-08-21',
        'activities': <Map<String, dynamic>>[
          {
            'id': 's3',
            'title': 'น้ำตกกวางสี',
            'category': 'activity',
            'order': 0,
            'time': '10:00',
            'cost': 250,
            'notes': 'น้ำใสสีเทอร์ควอยซ์ ไปเช้าคนน้อย',
          },
        ],
      },
    ];

Map<String, dynamic> _budgetJson(List<Map<String, dynamic>> items) =>
    <String, dynamic>{
      'totalBudget': 0,
      'byCategory': const <Map<String, dynamic>>[],
      'byDay': const <Map<String, dynamic>>[],
      'items': items,
    };

/// A trip that has spent money: a cap, three categories and two days, which
/// is everything the สรุปงบ tab draws.
///
/// The cap is 24,000 on purpose — the hero's own งบ/วัน tile reads 20,000 on
/// this trip, so a 20,000 cap would make every assertion ambiguous.
Map<String, dynamic> _spentBudgetJson() => <String, dynamic>{
      'budgetLimit': 24000,
      'totalBudget': 15200,
      'byCategory': const <Map<String, dynamic>>[
        {'category': 'hotel', 'amount': 8000, 'percentage': 53, 'itemCount': 1},
        {'category': 'food', 'amount': 4200, 'percentage': 28, 'itemCount': 2},
        {
          'category': 'transport',
          'amount': 3000,
          'percentage': 19,
          'itemCount': 1,
        },
      ],
      'byDay': const <Map<String, dynamic>>[
        {'dayId': 'd1', 'dayNumber': 1, 'date': '2026-08-20', 'amount': 9200},
        {'dayId': 'd2', 'dayNumber': 2, 'date': '2026-08-21', 'amount': 6000},
      ],
      'items': const <Map<String, dynamic>>[
        {
          'id': 'a1',
          'title': 'Villa Maly',
          'category': 'hotel',
          'amount': 8000,
          'source': 'accommodation',
          'dayNumber': 1,
        },
        {
          'id': 'e1',
          'title': 'ตลาดมืด',
          'category': 'food',
          'amount': 1200,
          'source': 'expense',
          'dayNumber': 1,
        },
        {
          'id': 'e2',
          'title': 'ค่าน้ำมันขาไป',
          'category': 'transport',
          'amount': 3000,
          'source': 'expense',
          'dayNumber': 2,
        },
        {
          'id': 'e3',
          'title': 'ข้าวซอย',
          'category': 'food',
          'amount': 3000,
          'source': 'expense',
          'dayNumber': 2,
        },
      ],
    };

Widget _harness() => ProviderScope(
      overrides: [
        plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              name: AppRoute.editTrip.name,
              builder: (_, __) => const EditTripScreen(tripId: 'trip-1'),
            ),
            GoRoute(
              path: '/detail/:tripId',
              name: AppRoute.tripDetail.name,
              builder: (_, __) => const Scaffold(body: Text('detail page')),
            ),
            GoRoute(
              path: '/remix/:tripId',
              name: AppRoute.remixTrip.name,
              builder: (_, __) => const Scaffold(body: Text('remix page')),
            ),
            GoRoute(
              path: '/brief/:tripId',
              name: AppRoute.editTripBrief.name,
              builder: (_, __) => const Scaffold(body: Text('brief page')),
            ),
          ],
        ),
      ),
    );

/// The value inside one hero stat tile. The tiles share their digits with the
/// numbered badges on the stop thumbnails, so a bare find.text is ambiguous.
void expectStat(WidgetTester tester, String label, String value) {
  final tile =
      find.ancestor(of: find.text(label), matching: find.byType(Column)).first;
  expect(
    find.descendant(of: tile, matching: find.text(value)),
    findsOneWidget,
    reason: '$label should read $value',
  );
}

/// Opens สรุปงบ on a trip that has spent money.
Future<void> openBudgetTab(
  WidgetTester tester, {
  Map<String, dynamic>? trip,
  Map<String, dynamic>? budget,
}) async {
  // Taller than a phone on purpose: the tab stacks the stat cards, the
  // category card and a card per day, and a lazy list never builds what it
  // cannot show — which would hide the later days from the finders rather
  // than prove anything about them.
  tester.view.physicalSize = const Size(393 * 3, 2000 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  adapter.replies['GET /trips/trip-1'] = [
    FakeReply(200, trip ?? _tripJson(days: _twoDays()))
  ];
  adapter.replies['GET /trips/trip-1/budget'] = [
    FakeReply(200, budget ?? _spentBudgetJson())
  ];

  await tester.pumpWidget(_harness());
  await tester.pumpAndSettle();
  await tester.tap(find.text('สรุปงบ'));
  await tester.pumpAndSettle();
}

/// Text inside the tab itself, so the hero's own figures never match.
Finder inBudgetTab(String text) => find.descendant(
      of: find.byType(PlanBudgetTab),
      matching: find.text(text),
    );

/// Long-presses [handle], then walks the drag to [to] in small steps — a
/// single big move reports one position, which a DragTarget cannot track.
Future<void> dragStopTo(WidgetTester tester, Finder handle, Offset to) async {
  final from = tester.getCenter(handle);
  final gesture = await tester.startGesture(from);
  await tester.pump(const Duration(milliseconds: 700));
  const steps = 12;
  for (var i = 1; i <= steps; i++) {
    await gesture.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump(const Duration(milliseconds: 30));
  }
  await gesture.up();
}

/// Opens the first stop's ⋯ menu and picks [label] (แก้ไข or ลบ) from it.
Future<void> openStopAction(WidgetTester tester, String label) async {
  final more = find.byIcon(Icons.more_horiz).first;
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(
    of: find.byKey(stopMenuSheetKey),
    matching: find.text(label),
  ));
  await tester.pumpAndSettle();
}

void main() {
  /// The body of the latest `METHOD /path` request — the automatic cover
  /// may have sent the same one first.
  Map<String, dynamic>? lastBodyOf(String key) {
    final matches =
        adapter.requests.where((r) => '${r.method} ${r.path}' == key);
    return matches.isEmpty
        ? null
        : Map<String, dynamic>.from(matches.last.data as Map);
  }

  setUp(() {
    adapter = FakeAdapter({
      'GET /trips/trip-1': [FakeReply(200, _tripJson())],
      // A trip with stop photos and no cover sets one on open.
      'POST /trips/trip-1/media/from-place': [
        FakeReply(201, <String, dynamic>{
          'mediaId': 'm-auto',
          'urls': {
            'large': 'https://cdn.example.com/auto.jpg',
            'thumbnail': 'x'
          },
        })
      ],
      'PUT /trips/trip-1/cover': [FakeReply(200, _tripJson())],
      'GET /trips/trip-1/budget': [
        FakeReply(
          200,
          _budgetJson([
            <String, dynamic>{
              'id': 'a1',
              'title': 'Villa Maly',
              'category': 'hotel',
              'amount': 4200,
              'source': 'accommodation',
            },
          ]),
        ),
      ],
    });
  });

  testWidgets('the hero prints the trip facts off the API trip',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('สร้างทริป'), findsOneWidget);
    expect(find.text('หลวงพระบาง, ลาว'), findsOneWidget);
    expect(find.text('20/08/2026 - 22/08/2026'), findsOneWidget);
    expect(find.text('3 วัน 2 คืน'), findsOneWidget);
  });

  testWidgets('the brief comes back as chips in pace, transport, style order',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    for (final label in [
      'สายจัดเต็ม',
      'รถสาธารณะ',
      'วัฒนธรรม',
      'อาหาร',
      'ไนท์ไลฟ์'
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('the budget stat is per day, not the stored trip total',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // 60,000 over three days.
    expect(find.text('฿20,000'), findsOneWidget);
    expect(find.text('งบ/วัน'), findsOneWidget);
  });

  testWidgets('stops are counted by category, lodging off the budget summary',
      (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(
        200,
        _tripJson(days: [
          <String, dynamic>{
            'id': 'd1',
            'dayNumber': 1,
            'date': '2026-08-20',
            'activities': <Map<String, dynamic>>[
              {'id': 's1', 'title': 'วัดเชียงทอง', 'category': 'sightseeing'},
              {'id': 's2', 'title': 'ปีนภูสี', 'category': 'activity'},
              {'id': 's3', 'title': 'ตลาดเช้า', 'category': 'food'},
            ],
          },
        ]),
      ),
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expectStat(tester, 'ที่เที่ยว', '2'); // sightseeing + activity
    expectStat(tester, 'ร้านอาหาร', '1');
    expectStat(tester, 'ที่พัก', '1'); // off the budget summary
  });

  testWidgets('an unfilled plan still gets a row per day', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // A chip per day, and the first day's card.
    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('วันที่ 2'), findsOneWidget);
    expect(find.text('วันที่ 3'), findsOneWidget);
    expect(find.text('Thu, 20 Aug'), findsOneWidget);
    expect(find.text('Sat, 22 Aug'), findsNothing);

    await tester.tap(find.text('วันที่ 3'));
    await tester.pumpAndSettle();
    expect(find.text('Sat, 22 Aug'), findsOneWidget);
    expect(find.text('Thu, 20 Aug'), findsNothing);
    // One add button, beside the visibility chip — not one per day.
    expect(find.byKey(addPlaceButtonKey), findsOneWidget);
  });

  testWidgets('ตารางแผน no longer carries the explore banner', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ'), findsNothing);
  });

  testWidgets('ตารางแผน collapses and ที่พักของคุณ opens', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The schedule starts open, lodging starts closed.
    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('Villa Maly'), findsNothing);

    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pumpAndSettle();
    expect(find.text('วันที่ 1'), findsNothing);

    await tester.tap(find.byIcon(Icons.expand_more).first);
    await tester.pumpAndSettle();
    expect(find.text('Villa Maly'), findsOneWidget);
  });

  testWidgets('a failed budget read leaves the itinerary standing',
      (tester) async {
    adapter.replies['GET /trips/trip-1/budget'] = [
      FakeReply(500, <String, dynamic>{'message': 'boom'}),
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('ที่พัก'), findsOneWidget);
  });

  testWidgets('the overflow menu no longer offers the brief wizard',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(planMenuButtonKey));
    await tester.pumpAndSettle();

    expect(find.text('Remix Trip'), findsOneWidget);
    expect(find.text('แก้ไขรายละเอียดทริป'), findsNothing);
  });

  testWidgets('Remix Trip leaves for the remix route', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Remix lives in the plan menu, behind the top bar's hamburger.
    expect(find.text('Remix Trip'), findsNothing);
    await tester.tap(find.byTooltip('เมนู'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remix Trip'));
    await tester.pumpAndSettle();

    expect(find.text('remix page'), findsOneWidget);
  });

  testWidgets('a missing trip says so instead of throwing', (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(404, <String, dynamic>{'message': 'not found'}),
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('ไม่พบทริปนี้'), findsOneWidget);
  });

  testWidgets('the page lays out on a phone viewport without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.byKey(addPlaceButtonKey), findsOneWidget);
    expect(find.text('ตารางแผน'), findsOneWidget);
  });

  testWidgets('the hero survives a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 700 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('ร้านอาหาร'), findsOneWidget);
    expect(find.text('งบ/วัน'), findsOneWidget);
  });

  testWidgets('สภาพอากาศ is not offered as a tab', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('จัดแผน'), findsOneWidget);
    expect(find.text('ทริปของฉัน'), findsOneWidget);
    expect(find.text('สรุปงบ'), findsOneWidget);
    expect(find.text('สภาพอากาศ'), findsNothing);
  });

  testWidgets('a stop shows its time, note, cost and position', (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('08:30 AM'), findsOneWidget);
    expect(find.text('06:00 PM'), findsOneWidget);
    expect(find.text('วัดเชียงทอง'), findsOneWidget);
    expect(find.text('วัดคู่บ้านคู่เมือง ศิลปะล้านช้าง'), findsOneWidget);
    expect(find.text('฿300'), findsOneWidget);
    // The numbered badge on each thumbnail.
    expect(find.text('1'), findsWidgets);
    expect(find.text('2'), findsWidgets);
  });

  testWidgets("the traveller's own leg beats the server's measurement",
      (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // travelFromPrevious wins: รถเช่า / 15 นาที, not the segment's 12.
    expect(find.text('รถเช่า • 15 นาที • ฿3,500'), findsOneWidget);
  });

  testWidgets('a leg with no description falls back to the measured segment',
      (tester) async {
    final days = _filledDay();
    (days[0]['activities'] as List)[1].remove('travelFromPrevious');
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: days))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('ขับรถ • 12 นาที'), findsOneWidget);
  });

  testWidgets('every stop control reports that it is not wired yet',
      (tester) async {
    // Tall enough that the whole day fits, so no control is under the
    // SnackBar the previous tap left on screen.
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Each tap replaces the last message, so settle between them: the new
    // SnackBar is queued behind the outgoing one and misses a single pump.
    // ลบ, แก้ไข and เพิ่มการเดินทาง are wired now and have tests of their own.
    // The drag handle is wired now and has a test of its own; a plain tap on
    // it does nothing, which is what a drag affordance should do.
    await tester.tap(find.byIcon(Icons.drag_handle).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('จัดเรียง'), findsNothing);
  });

  testWidgets('an empty day still shows only its header', (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Day 1's only leg is already described, and nothing follows its last
    // stop, so there is no add-travel row.
    expect(find.text('เพิ่มการเดินทาง'), findsNothing);
    // The trip claims three days and only day 1 has a row, but all three are
    // listed — a day with no row is still a day you can add to.
    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('วันที่ 2'), findsOneWidget);
    expect(find.text('วันที่ 3'), findsOneWidget);
  });

  testWidgets('a filled day lays out on a phone without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('วัดเชียงทอง'), findsOneWidget);
  });

  testWidgets('ทริปของฉัน drops the hero and heading for the map and days',
      (tester) async {
    // A short viewport leaves the sliver below the fold unbuilt, so nothing
    // under the map would be findable.
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    // No hero and no heading row: the tab opens straight onto the map.
    expect(find.text('ร้านอาหาร'), findsNothing);
    expect(find.text('แก้ไขทริป'), findsNothing);
    expect(find.byKey(addPlaceButtonKey), findsNothing);
    // Tests run with no --dart-define=MAPS_API_KEY, so the card must fall
    // back rather than build a GoogleMap the SDK would throw on.
    expect(find.text('แผนที่ยังไม่ได้ตั้งค่า'), findsOneWidget);
    expect(find.byType(GoogleMap), findsNothing);
    expect(find.text('เพิ่มวัน'), findsOneWidget);
    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('วันที่ 2'), findsOneWidget);
  });

  testWidgets('the day picker changes which stops are listed', (tester) async {
    // A short viewport leaves the sliver below the fold unbuilt, so nothing
    // under the map would be findable.
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    expect(find.text('วัดเชียงทอง'), findsOneWidget);
    expect(find.text('น้ำตกกวางสี'), findsNothing);

    await tester.tap(find.text('วันที่ 2'));
    await tester.pumpAndSettle();

    expect(find.text('วัดเชียงทอง'), findsNothing);
    expect(find.text('น้ำตกกวางสี'), findsOneWidget);
    expect(find.text('น้ำใสสีเทอร์ควอยซ์ ไปเช้าคนน้อย'), findsOneWidget);
  });

  testWidgets('each day here has its own + เพิ่มกิจกรรม, adding to that day',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    expect(find.text('เพิ่มกิจกรรมในวันที่ 1'), findsOneWidget);

    await tester.tap(find.text('วันที่ 2'));
    await tester.pumpAndSettle();
    final add = find.byKey(addActivityButtonKey);
    expect(find.text('เพิ่มกิจกรรมในวันที่ 2'), findsOneWidget);

    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();

    // The sheet opens on the day the picker was showing, not the first.
    expect(find.byType(AddPlaceSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AddPlaceSheet),
        matching: find.text('Fri, 21 Aug'),
      ),
      findsWidgets,
    );
  });

  testWidgets('a stop here shows its time in orange with leg and cost chips',
      (tester) async {
    // A short viewport leaves the sliver below the fold unbuilt, so nothing
    // under the map would be findable.
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    // The leg chip drops the cost — that has a chip of its own here.
    expect(find.text('รถเช่า • 15 นาที'), findsOneWidget);
    expect(find.text('฿300'), findsOneWidget);
    expect(find.text('฿0'), findsOneWidget);

    final time = tester.widget<Text>(find.text('08:30 AM'));
    expect(time.style?.color, const Color(0xFFF4703A));
  });

  testWidgets('only จัดแผน shows the hero', (tester) async {
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    expect(find.text('ร้านอาหาร'), findsOneWidget);

    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();
    expect(find.text('ร้านอาหาร'), findsNothing);

    await tester.tap(find.text('สรุปงบ'));
    await tester.pumpAndSettle();
    expect(find.text('งบ/วัน'), findsNothing);

    await tester.tap(find.text('จัดแผน'));
    await tester.pumpAndSettle();
    expect(find.text('ร้านอาหาร'), findsOneWidget);
  });

  testWidgets('dragging a stop sends the whole day in its new order',
      (tester) async {
    // Tall enough that both stops of day 1 are built and draggable.
    tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      // Twice: the page reads the trip, and reads it again after the reorder
      // lands so the legs come back recalculated.
      FakeReply(200, _tripJson(days: _filledDay())),
      FakeReply(200, _tripJson(days: _filledDay())),
    ];
    adapter.replies['PATCH /days/d1/items/order'] = [
      FakeReply(200, _filledDay().first)
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Day 1 reads s1 then s2; drag the second one above the first.
    final handles = find.byIcon(Icons.drag_handle);
    expect(handles, findsNWidgets(2));

    // Press and hold to grab the row, then travel in steps to the upper half
    // of the first stop — which means "drop before it".
    await dragStopTo(
      tester,
      handles.last,
      tester.getTopLeft(find.text('วัดเชียงทอง').first) + const Offset(20, 4),
    );
    // The request and the reload leave the framework, so they need real turns.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();

    // The endpoint wants every stop of that day, in the order they now sit.
    expect(adapter.bodyOf('PATCH /days/d1/items/order'), {
      'itemIds': ['s2', 's1'],
    });
  });

  group('เวลาไม่เรียงหลังย้าย', () {
    /// Day 1 as the server returns it once s2 has been dragged above s1:
    /// 18:00 now comes before 08:30.
    List<Map<String, dynamic>> swappedDay() {
      final days = _filledDay();
      final stops = days.first['activities'] as List<Map<String, dynamic>>;
      final swapped = stops.reversed.toList();
      for (var i = 0; i < swapped.length; i++) {
        swapped[i]['order'] = i;
      }
      days.first['activities'] = swapped;
      return days;
    }

    Map<String, dynamic> stopJson(String id) => <String, dynamic>{
          'id': id,
          'title': id,
          'category': 'sightseeing',
          'order': 0,
          'cost': 0,
        };

    Future<void> dragSecondAboveFirst(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay())),
        FakeReply(200, _tripJson(days: swappedDay())),
      ];
      adapter.replies['PATCH /days/d1/items/order'] = [
        FakeReply(200, _filledDay().first)
      ];
      adapter.replies['PATCH /items/s1'] = [FakeReply(200, stopJson('s1'))];
      adapter.replies['PATCH /items/s2'] = [FakeReply(200, stopJson('s2'))];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await dragStopTo(
        tester,
        find.byIcon(Icons.drag_handle).last,
        tester.getTopLeft(find.text('วัดเชียงทอง').first) + const Offset(20, 4),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('a move that breaks the clock order warns inline, no modal',
        (tester) async {
      await dragSecondAboveFirst(tester);

      // The move itself went through untouched.
      expect(adapter.bodyOf('PATCH /days/d1/items/order'), {
        'itemIds': ['s2', 's1'],
      });
      expect(find.byKey(timeOrderNoticeKey), findsOneWidget);
      expect(find.text('เวลาในวันที่ 1 ไม่เรียงตามลำดับ'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('ปรับเวลาอัตโนมัติ'), findsOneWidget);
      expect(find.text('แก้ไขเอง'), findsOneWidget);
      expect(find.text('เลิกทำ'), findsOneWidget);
      // No time was written for the traveller.
      expect(adapter.paths.any((p) => p.startsWith('PATCH /items/')), isFalse);
    });

    testWidgets('ปรับเวลาอัตโนมัติ hands the day\'s times out in the new order',
        (tester) async {
      await dragSecondAboveFirst(tester);

      await tester.tap(find.text('ปรับเวลาอัตโนมัติ'));
      await tester.pumpAndSettle();

      // Same two times, now in clock order down the new sequence.
      expect(adapter.bodyOf('PATCH /items/s2'), {'startTime': '08:30'});
      expect(adapter.bodyOf('PATCH /items/s1'), {'startTime': '18:00'});
      expect(
          find.text('ปรับเวลาวันที่ 1 ให้เรียงตามลำดับแล้ว'), findsOneWidget);
      // The snackbar offers the old times back.
      expect(
        find.descendant(
            of: find.byType(SnackBar), matching: find.text('เลิกทำ')),
        findsOneWidget,
      );
    });

    testWidgets('เลิกทำ sends the day back to its old order', (tester) async {
      await dragSecondAboveFirst(tester);

      await tester.tap(find.text('เลิกทำ'));
      await tester.pumpAndSettle();

      expect(lastBodyOf('PATCH /days/d1/items/order'), {
        'itemIds': ['s1', 's2'],
      });
      expect(adapter.paths.any((p) => p.startsWith('PATCH /items/')), isFalse);
    });

    testWidgets('closing it keeps the order as the traveller set it',
        (tester) async {
      await dragSecondAboveFirst(tester);

      await tester.tap(find.byTooltip('คงลำดับนี้ไว้'));
      await tester.pumpAndSettle();

      expect(find.byKey(timeOrderNoticeKey), findsNothing);
      expect(adapter.paths.any((p) => p.startsWith('PATCH /items/')), isFalse);
      expect(
        adapter.paths.where((p) => p == 'PATCH /days/d1/items/order').length,
        1,
      );
    });
  });

  test('timesOutOfOrder skips stops without a time', () {
    Activity at(String id, String? time) => Activity(
          id: id,
          title: id,
          category: ActivityCategory.sightseeing,
          order: 0,
          cost: 0,
          time: time,
        );
    expect(timesOutOfOrder([at('a', '09:00'), at('b', null), at('c', '10:00')]),
        isFalse);
    expect(timesOutOfOrder([at('a', '10:45'), at('b', '09:00')]), isTrue);
    // The screenshot's day: 10:45, 09:00, 12:15 becomes 09:00, 10:45, 12:15.
    expect(
      retimeInOrder([
        at('wat-pho', '10:45'),
        at('palace', '09:00'),
        at('olive', '12:15'),
        at('free', null),
      ]),
      {'wat-pho': '09:00', 'palace': '10:45'},
    );
  });

  testWidgets('a stop opens its writing and offers นำทาง, then closes again',
      (tester) async {
    // Tall on purpose: the cards sit under the map and the day picker, and a
    // lazy list does not build what it cannot show.
    tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    // Closed, the only action a card offers is to open it.
    expect(find.text('นำทาง'), findsNothing);

    await tester.tap(find.text('รายละเอียด').first);
    await tester.pumpAndSettle();

    expect(find.text('นำทาง'), findsOneWidget);
    expect(find.text('ย่อรายละเอียด'), findsOneWidget);

    // It is a design row with nowhere to go yet, and says so rather than
    // doing nothing.
    await tester.tap(find.text('นำทาง'));
    await tester.pumpAndSettle();
    expect(find.text('นำทางยังไม่เปิดใช้งาน'), findsOneWidget);

    await tester.tap(find.text('ย่อรายละเอียด'));
    await tester.pumpAndSettle();
    expect(find.text('นำทาง'), findsNothing);
  });

  testWidgets('ทริปของฉัน lays out on a phone without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    expect(find.text('แผนที่ยังไม่ได้ตั้งค่า'), findsOneWidget);
  });

  testWidgets('a photo added to a stop shows on its card, over the place photo',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const uploaded = 'https://cdn.example.com/media/s1-thumb.jpg';
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];
    // The stop's own upload only lives in the gallery, tagged with its id.
    adapter.replies['GET /trips/trip-1/media'] = [
      FakeReply(200, {
        'tripId': 'trip-1',
        'total': 2,
        'page': 1,
        'limit': 200,
        'items': [
          {
            'id': 'm2',
            'source': 'activity',
            'sourceActivityId': 's1',
            'urls': {
              'large': 'https://cdn.example.com/l.jpg',
              'thumbnail': uploaded
            },
          },
          {
            'id': 'm1',
            'source': 'activity',
            'sourceActivityId': 's1',
            'urls': {
              'large': 'https://cdn.example.com/old-l.jpg',
              'thumbnail': 'https://cdn.example.com/old.jpg',
            },
          },
        ],
      })
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    bool showsUpload(Widget w) => w is CoverImage && w.source == uploaded;
    // Newest first, so the latest upload is the one on the card.
    expect(find.byWidgetPredicate(showsUpload), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) =>
          w is CoverImage && w.source == 'https://cdn.example.com/old.jpg'),
      findsNothing,
    );

    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate(showsUpload), findsOneWidget);
  });

  group('เปลี่ยนรูปภาพ', () {
    const placePhoto = 'https://api.example.com/places/p1/photo';
    const google1 = 'https://api.example.com/places/google/g/photos/1';
    const google2 = 'https://api.example.com/places/google/g/photos/2';

    /// วันที่ 1 with its first stop linked to place p1.
    List<Map<String, dynamic>> placedDay() {
      final days = _filledDay();
      final stops = days.first['activities'] as List<Map<String, dynamic>>;
      stops.first['location'] = <String, dynamic>{
        'placeId': 'p1',
        'name': 'วัดเชียงทอง',
        'lat': 19.89,
        'lng': 102.14,
        'imageUrl': placePhoto,
      };
      return days;
    }

    Finder inPhotoSheet(String text) => find.descendant(
          of: find.byKey(photoChoiceSheetKey),
          matching: find.text(text),
        );

    bool shows(Widget w, String url) => w is CoverImage && w.source == url;

    testWidgets('adding picks several Google photos at once, with no pencil',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];
      adapter.replies['GET /places/p1'] = [
        FakeReply(200, <String, dynamic>{
          'id': 'p1',
          'name': 'วัดเชียงทอง',
          'photos': [google1, google2],
        })
      ];
      adapter.replies['PATCH /items/s1'] = [
        FakeReply(200, <String, dynamic>{
          'id': 's1',
          'title': 'วัดเชียงทอง',
          'category': 'sightseeing',
          'order': 0,
          'cost': 300,
        })
      ];
      adapter.replies['POST /trips/trip-1/media/from-place'] = [
        FakeReply(201, <String, dynamic>{
          'mediaId': 'm1',
          'urls': {'large': google2, 'thumbnail': google2},
        })
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();
      await openStopAction(tester, 'แก้ไข');

      // The edit form opens on the photo the stop already has — with no
      // pencil on it, or on any photo.
      final cover = find.byKey(photoCoverKey);
      expect(
        find.descendant(
            of: cover,
            matching: find.byWidgetPredicate((w) => shows(w, placePhoto))),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.edit), findsNothing);

      await tester.ensureVisible(find.byKey(photoAddKey));
      await tester.tap(find.byKey(photoAddKey));
      await tester.pumpAndSettle();

      expect(inPhotoSheet('เพิ่มรูปภาพ'), findsOneWidget);
      expect(inPhotoSheet('รูปภาพของคุณ'), findsOneWidget);
      expect(inPhotoSheet('อัปโหลดรูป'), findsOneWidget);
      // No web search until there is an API behind it.
      expect(inPhotoSheet('ค้นหาบนเว็บ'), findsNothing);
      // Nothing to add yet, so nothing to confirm.
      expect(find.byKey(photoChoiceConfirmKey), findsNothing);

      await tester.tap(inPhotoSheet('เลือกรูปภาพ'));
      await tester.pumpAndSettle();
      expect(adapter.paths, contains('GET /places/p1'));

      // Each tap adds to the picks, numbered in order.
      await tester.tap(find.byWidgetPredicate((w) => shows(w, google2)));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate((w) => shows(w, google1)));
      await tester.pumpAndSettle();
      expect(inPhotoSheet('1'), findsOneWidget);
      expect(inPhotoSheet('2'), findsOneWidget);
      expect(inPhotoSheet('เพิ่ม 2 รูป'), findsOneWidget);

      await tester.tap(find.byKey(photoChoiceConfirmKey));
      await tester.pumpAndSettle();

      expect(find.byKey(photoChoiceSheetKey), findsNothing);
      // Both join the stop, removable; the place's own photo steps aside.
      expect(find.byKey(photoRemoveKey), findsNWidgets(2));
      expect(
        find.descendant(
            of: find.byKey(photoCoverKey),
            matching: find.byWidgetPredicate((w) => shows(w, google2))),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.edit), findsNothing);

      await tester.tap(find.text('บันทึก'));
      await tester.pumpAndSettle();

      // One call for the stop: from-place cannot take a particular photo
      // yet. (The other is the trip's automatic cover, tied to no stop.)
      final forStop = adapter.requests
          .where((r) =>
              'POST ${r.path}' == 'POST /trips/trip-1/media/from-place' &&
              (r.data as Map)['activityId'] == 's1')
          .toList();
      expect(forStop, hasLength(1));
      expect((forStop.single.data as Map)['placeId'], 'p1');
    });

    testWidgets('a stop with no place says Google needs one', (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();

      final well = find.byKey(photoWellKey);
      await tester.ensureVisible(well);
      await tester.pumpAndSettle();
      await tester.tap(well);
      await tester.pumpAndSettle();
      await tester.tap(inPhotoSheet('เลือกรูปภาพ'));
      await tester.pumpAndSettle();

      expect(inPhotoSheet('เลือกสถานที่ก่อน เพื่อดูรูปจาก Google'),
          findsOneWidget);
      expect(adapter.paths.any((p) => p.startsWith('GET /places/')), isFalse);
    });
  });

  group('แก้ไขข้อมูลทริป', () {
    Finder inSheet(Finder matching) => find.descendant(
          of: find.byKey(tripIdentitySheetKey),
          matching: matching,
        );

    Future<void> openSheet(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson()..['guestCount'] = 2)
      ];
      adapter.replies['PATCH /trips/trip-1'] = [FakeReply(200, _tripJson())];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // Both live in the top bar's menu.
      await tester.tap(find.byKey(planMenuButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(editIdentityButtonKey));
      await tester.pumpAndSettle();
    }

    testWidgets('opens on the trip as it is, in the create page rows',
        (tester) async {
      await openSheet(tester);

      expect(inSheet(find.text('แก้ไขข้อมูลทริป')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(inSheet(find.byType(TextField)))
            .controller!
            .text,
        'หลวงพระบาง, ลาว',
      );
      expect(inSheet(find.text('20/08/2026 - 22/08/2026')), findsOneWidget);
      expect(inSheet(find.text('ผู้ใหญ่, 2 คน')), findsOneWidget);
      expect(inSheet(find.byType(TripHeaderInput)), findsNWidgets(4));
    });

    testWidgets('saves only what changed, then reloads the trip',
        (tester) async {
      await openSheet(tester);

      await tester.enterText(inSheet(find.byType(TextField)), 'ทริปหลวงพระบาง');
      await tester.pump();
      await tester.tap(inSheet(find.byKey(tripIdentityGuestsKey)));
      await tester.pumpAndSettle();
      // The guest sheet's last + is its children row.
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pump();
      await tester.tap(find.text('ยืนยัน'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('ผู้ใหญ่ 2, เด็ก 1 คน')), findsOneWidget);

      final reloadsBefore =
          adapter.paths.where((p) => p == 'GET /trips/trip-1').length;
      await tester.tap(inSheet(find.byKey(tripIdentitySaveKey)));
      await tester.pumpAndSettle();

      expect(adapter.bodyOf('PATCH /trips/trip-1'), {
        'title': 'ทริปหลวงพระบาง',
        'guestCount': 3,
      });
      expect(find.byKey(tripIdentitySheetKey), findsNothing);
      expect(find.text('บันทึกข้อมูลทริปแล้ว'), findsOneWidget);
      expect(
        adapter.paths.where((p) => p == 'GET /trips/trip-1').length,
        greaterThan(reloadsBefore),
      );
    });

    testWidgets('styles and pace go up as the brief, only when touched',
        (tester) async {
      await openSheet(tester);

      Future<void> tapInSheet(String text) async {
        final target = inSheet(find.text(text));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pump();
      }

      // The trip's brief is culture, food, nightlife at an active pace.
      await tapInSheet('อาหาร');
      await tapInSheet('ทะเล');
      await tapInSheet('สายชิล');
      await tester.tap(inSheet(find.byKey(tripIdentitySaveKey)));
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('PATCH /trips/trip-1')!;
      expect(body['travelStyles'], ['culture', 'nightlife', 'beach']);
      expect(body['customStyles'], isEmpty);
      expect(body['pace'], 'chill');
      // Nothing else was touched, so nothing else goes up.
      expect(
          body.keys, unorderedEquals(['travelStyles', 'customStyles', 'pace']));
    });

    testWidgets('constraints show on the hero and are edited with the rest',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final trip = _tripJson();
      (trip['brief'] as Map)['constraints'] = ['seniors'];
      (trip['brief'] as Map)['customConstraints'] = ['อิสลาม'];
      adapter.replies['GET /trips/trip-1'] = [FakeReply(200, trip)];
      adapter.replies['PATCH /trips/trip-1'] = [FakeReply(200, trip)];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The enum one by its Thai name, the dietary one as it was typed.
      expect(find.text('มีผู้สูงอายุ'), findsOneWidget);
      expect(find.text('อิสลาม'), findsOneWidget);

      // Both live in the top bar's menu.
      await tester.tap(find.byKey(planMenuButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(editIdentityButtonKey));
      await tester.pumpAndSettle();
      for (final label in ['อิสลาม', 'มีเด็กเล็ก']) {
        final chip = inSheet(find.text(label));
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pump();
      }
      await tester.tap(inSheet(find.byKey(tripIdentitySaveKey)));
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('PATCH /trips/trip-1')!;
      expect(body['constraints'], ['seniors', 'young_children']);
      expect(body['customConstraints'], isEmpty);
      expect(body.keys, unorderedEquals(['constraints', 'customConstraints']));
    });

    testWidgets('an empty name cannot be saved', (tester) async {
      await openSheet(tester);

      await tester.enterText(inSheet(find.byType(TextField)), '   ');
      await tester.pump();

      final save =
          tester.widget<FilledButton>(inSheet(find.byKey(tripIdentitySaveKey)));
      expect(save.onPressed, isNull);
    });
  });

  group('หลายรูปต่อสถานที่', () {
    Map<String, dynamic> galleryOf(List<String> ids) => {
          'tripId': 'trip-1',
          'total': ids.length,
          'page': 1,
          'limit': 200,
          'items': [
            for (final id in ids)
              {
                'id': id,
                'source': 'activity',
                'sourceActivityId': 's1',
                'urls': {
                  'large': 'https://cdn.example.com/$id-l.jpg',
                  'thumbnail': 'https://cdn.example.com/$id-t.jpg',
                },
              },
          ],
        };

    testWidgets('a plan\'s borrowed stop photos are not the stop\'s own',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];
      // Two real uploads, plus the stand-in the server appends for the stop
      // itself: keyed by the *stop's* id, not a media id.
      final gallery = <String, dynamic>{
        ...galleryOf(['m2', 'm1']),
        'total': 3,
      };
      gallery['items'] = <Object>[
        ...gallery['items'] as List,
        <String, Object>{
          'id': 's1',
          'isStopPhoto': true,
          'source': 'activity',
          'sourceActivityId': 's1',
          'dayNumber': 1,
          'urls': <String, Object>{
            'large': 'https://cdn.example.com/places/p1/photo',
            'thumbnail': 'https://cdn.example.com/places/p1/photo',
          },
        },
      ];
      adapter.replies['GET /trips/trip-1/media'] = [FakeReply(200, gallery)];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      // Two, not three: the borrowed one is the place photo the card already
      // shows, and deleting by its id would 404.
      final count = find.byKey(const ValueKey('stop-photo-count-s1'));
      expect(
          find.descendant(of: count, matching: find.text('2')), findsOneWidget);
    });

    testWidgets('the card counts a stop with several photos', (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];
      adapter.replies['GET /trips/trip-1/media'] = [
        FakeReply(200, galleryOf(['m3', 'm2', 'm1']))
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();

      final count = find.byKey(const ValueKey('stop-photo-count-s1'));
      expect(count, findsOneWidget);
      expect(
          find.descendant(of: count, matching: find.text('3')), findsOneWidget);
      // A stop with one photo or none needs no count.
      expect(find.byKey(const ValueKey('stop-photo-count-s2')), findsNothing);
    });

    testWidgets('tapping a stop photo opens all of them full screen',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];
      adapter.replies['GET /trips/trip-1/media'] = [
        FakeReply(200, galleryOf(['m3', 'm2', 'm1']))
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('stop-thumbnail-s1')));
      await tester.pumpAndSettle();

      // Full size, newest first, and the rest a swipe away.
      expect(find.text('1 / 3'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) =>
            w is CoverImage &&
            w.source == 'https://cdn.example.com/m3-l.jpg' &&
            w.fit == BoxFit.contain),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('ปิด'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsNothing);
    });

    testWidgets('the form shows every photo, adds several, and removes one',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final previous = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _MultiPhotoPicker([
        XFile.fromData(Uint8List(4), name: 'a.jpg', mimeType: 'image/jpeg'),
        XFile.fromData(Uint8List(4), name: 'b.jpg', mimeType: 'image/jpeg'),
      ]);
      addTearDown(() => ImagePickerPlatform.instance = previous);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];
      adapter.replies['GET /trips/trip-1/media'] = [
        FakeReply(200, galleryOf(['m3', 'm2', 'm1']))
      ];
      adapter.replies['PATCH /items/s1'] = [
        FakeReply(200, <String, dynamic>{
          'id': 's1',
          'title': 'วัดเชียงทอง',
          'category': 'sightseeing',
          'order': 0,
          'cost': 300,
        })
      ];
      adapter.replies['DELETE /trips/trip-1/media/m3'] = [FakeReply(204, null)];
      final uploaded = <String, dynamic>{
        'mediaId': 'm-new',
        'urls': {'large': 'https://cdn.example.com/n.jpg', 'thumbnail': 'x'},
      };
      adapter.replies['POST /trips/trip-1/media'] = [
        FakeReply(201, uploaded),
        FakeReply(201, uploaded),
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();
      await openStopAction(tester, 'แก้ไข');

      // All three saved photos, newest as the cover — not just the one.
      final remove = find.byKey(photoRemoveKey);
      expect(remove, findsNWidgets(3));
      expect(
        find.descendant(
          of: find.byKey(photoCoverKey),
          matching: find.byWidgetPredicate((w) =>
              w is CoverImage &&
              w.source == 'https://cdn.example.com/m3-l.jpg'),
        ),
        findsOneWidget,
      );

      await tester.tap(remove.first);
      await tester.pumpAndSettle();
      expect(remove, findsNWidgets(2));

      await tester.ensureVisible(find.byKey(photoAddKey));
      await tester.tap(find.byKey(photoAddKey));
      await tester.pumpAndSettle();
      // Several from the device in one go, confirmed together.
      await tester.tap(find.descendant(
          of: find.byKey(photoChoiceSheetKey),
          matching: find.text('อัปโหลดรูป')));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(photoChoiceSheetKey),
              matching: find.text('เพิ่ม 2 รูป')),
          findsOneWidget);
      await tester.tap(find.byKey(photoChoiceConfirmKey));
      await tester.pumpAndSettle();
      expect(remove, findsNWidgets(4));

      await tester.tap(find.text('บันทึก'));
      await tester.pumpAndSettle();

      expect(adapter.paths, contains('DELETE /trips/trip-1/media/m3'));
      expect(
        adapter.paths.where((p) => p == 'POST /trips/trip-1/media').length,
        2,
      );
      expect(adapter.paths, isNot(contains('DELETE /trips/trip-1/media/m2')));
      // The trip had no cover, so the photo just saved becomes it.
      expect(lastBodyOf('PUT /trips/trip-1/cover'), {'mediaId': 'm-new'});
    });

    testWidgets('a trip that has a cover keeps it when a stop gets photos',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final previous = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _MultiPhotoPicker([
        XFile.fromData(Uint8List(4), name: 'a.jpg', mimeType: 'image/jpeg'),
      ]);
      addTearDown(() => ImagePickerPlatform.instance = previous);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(
          200,
          _tripJson(days: _filledDay())
            ..['coverImage'] = <String, dynamic>{
              'mediaId': 'm-cover',
              'urls': {
                'large': 'https://cdn.example.com/cover-l.jpg',
                'thumbnail': 'https://cdn.example.com/cover-t.jpg',
              },
            },
        )
      ];
      adapter.replies['PATCH /items/s1'] = [
        FakeReply(200, <String, dynamic>{
          'id': 's1',
          'title': 'วัดเชียงทอง',
          'category': 'sightseeing',
          'order': 0,
          'cost': 300,
        })
      ];
      adapter.replies['POST /trips/trip-1/media'] = [
        FakeReply(201, <String, dynamic>{
          'mediaId': 'm-new',
          'urls': {'large': 'https://cdn.example.com/n.jpg', 'thumbnail': 'x'},
        }),
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await openStopAction(tester, 'แก้ไข');
      await tester.ensureVisible(find.byKey(photoWellKey));
      await tester.tap(find.byKey(photoWellKey));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byKey(photoChoiceSheetKey),
          matching: find.text('อัปโหลดรูป')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(photoChoiceConfirmKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('บันทึก'));
      await tester.pumpAndSettle();

      expect(adapter.paths, contains('POST /trips/trip-1/media'));
      expect(adapter.paths, isNot(contains('PUT /trips/trip-1/cover')));
    });
  });

  group('รูปปก', () {
    const placePhoto = 'https://api.example.com/places/p1/photo';
    const uploadLarge = 'https://cdn.example.com/media/s2-large.jpg';

    /// วันที่ 1 with its first stop linked to place p1 and no upload.
    List<Map<String, dynamic>> placedDay() {
      final days = _filledDay();
      final stops = days.first['activities'] as List<Map<String, dynamic>>;
      stops.first['location'] = <String, dynamic>{
        'placeId': 'p1',
        'name': 'วัดเชียงทอง',
        'imageUrl': placePhoto,
      };
      return days;
    }

    Finder inCoverSheet(String text) => find.descendant(
          of: find.byKey(coverChoiceSheetKey),
          matching: find.text(text),
        );

    bool shows(Widget w, String url) => w is CoverImage && w.source == url;

    void stubSetCover() {
      adapter.replies['PUT /trips/trip-1/cover'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];
    }

    void tallView(WidgetTester tester) {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
    }

    testWidgets('a trip with no cover shows its first stop photo',
        (tester) async {
      tallView(tester);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();

      // The hero and the stop's own thumbnail.
      expect(find.byWidgetPredicate((w) => shows(w, placePhoto)),
          findsNWidgets(2));
      expect(
        find.byWidgetPredicate((w) => shows(w, AppConstants.defaultCoverImage)),
        findsNothing,
      );
    });

    testWidgets('a trip with no cover saves its first stop photo as one',
        (tester) async {
      tallView(tester);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      // Pulled in from the first stop's place, made the cover — once.
      expect(adapter.bodyOf('POST /trips/trip-1/media/from-place'),
          {'placeId': 'p1'});
      expect(adapter.bodyOf('PUT /trips/trip-1/cover'), {'mediaId': 'm-auto'});
      expect(
        adapter.paths.where((p) => p == 'PUT /trips/trip-1/cover').length,
        1,
      );
    });

    testWidgets('a trip that has a cover is not given another on open',
        (tester) async {
      tallView(tester);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(
          200,
          _tripJson(days: placedDay())
            ..['coverImage'] = <String, dynamic>{
              'mediaId': 'm-cover',
              'urls': {
                'large': 'https://cdn.example.com/cover-l.jpg',
                'thumbnail': 'https://cdn.example.com/cover-t.jpg',
              },
            },
        )
      ];

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(adapter.paths, isNot(contains('PUT /trips/trip-1/cover')));
    });

    testWidgets('a place photo is pulled into the gallery, then set as cover',
        (tester) async {
      tallView(tester);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];
      adapter.replies['POST /trips/trip-1/media/from-place'] = [
        FakeReply(201, <String, dynamic>{
          'mediaId': 'm-place',
          'urls': {'large': placePhoto, 'thumbnail': placePhoto},
        })
      ];
      stubSetCover();

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();
      // Both live in the top bar's menu.
      await tester.tap(find.byKey(planMenuButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(changeCoverButtonKey));
      await tester.pumpAndSettle();

      expect(inCoverSheet('เปลี่ยนรูปปก'), findsOneWidget);
      expect(inCoverSheet('อัปโหลดรูป'), findsOneWidget);
      // The stand-in cover opens selected, captioned with its stop.
      expect(inCoverSheet('วัดเชียงทอง'), findsOneWidget);
      await tester.tap(inCoverSheet('เลือก'));
      await tester.pumpAndSettle();

      expect(find.byKey(coverChoiceSheetKey), findsNothing);
      final body = adapter.bodyOf('POST /trips/trip-1/media/from-place')!;
      expect(body['placeId'], 'p1');
      // Not tied to the stop, so the stop's own photo is left alone.
      expect(body.containsKey('activityId'), isFalse);
      expect(lastBodyOf('PUT /trips/trip-1/cover'), {'mediaId': 'm-place'});
    });

    testWidgets('a stop upload is set as cover as it is', (tester) async {
      tallView(tester);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: placedDay()))
      ];
      final stops =
          _filledDay().first['activities'] as List<Map<String, dynamic>>;
      final secondId = stops[1]['id'] as String;
      final secondTitle = stops[1]['title'] as String;
      adapter.replies['GET /trips/trip-1/media'] = [
        FakeReply(200, {
          'tripId': 'trip-1',
          'total': 1,
          'page': 1,
          'limit': 200,
          'items': [
            {
              'id': 'm-up',
              'source': 'activity',
              'sourceActivityId': secondId,
              'urls': {'large': uploadLarge, 'thumbnail': uploadLarge},
            },
          ],
        })
      ];
      stubSetCover();

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The automatic cover goes out once the gallery is in.
      await tester.pumpAndSettle();
      int fromPlaceCalls() => adapter.paths
          .where((p) => p == 'POST /trips/trip-1/media/from-place')
          .length;
      final before = fromPlaceCalls();
      // Both live in the top bar's menu.
      await tester.tap(find.byKey(planMenuButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(changeCoverButtonKey));
      await tester.pumpAndSettle();

      await tester.tap(find.descendant(
        of: find.byKey(coverChoiceSheetKey),
        matching: find.byWidgetPredicate((w) => shows(w, uploadLarge)),
      ));
      await tester.pumpAndSettle();
      expect(inCoverSheet(secondTitle), findsOneWidget);
      await tester.tap(inCoverSheet('เลือก'));
      await tester.pumpAndSettle();

      // Already in the gallery, so nothing is pulled in for it.
      expect(fromPlaceCalls(), before);
      expect(lastBodyOf('PUT /trips/trip-1/cover'), {'mediaId': 'm-up'});
    });
  });

  group('failed legs', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
    }

    testWidgets('say so and retry, reloading the plan', (tester) async {
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _failedLegDay())),
        FakeReply(200, _tripJson(days: _filledDay())),
      ];
      adapter.replies['POST /trips/trip-1/travel-segments/retry'] = [
        FakeReply(201, [
          {
            'id': 'seg1',
            'dayId': 'd1',
            'fromPlaceId': 's1',
            'toPlaceId': 's2',
            'order': 0,
            'travelMode': 'DRIVE',
            'routeStatus': 'CALCULATED',
            'durationMinutes': 12,
          },
        ]),
      ];
      await open(tester);

      expect(find.text('คำนวณระยะทางไม่สำเร็จ'), findsOneWidget);
      // A failed route has no numbers, so its mode alone must not show.
      expect(find.text('ขับรถ'), findsNothing);

      final retry = find.byKey(retryLegButtonKey);
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      // The reload goes out once the retry's response has landed.
      await tester.pumpAndSettle();
      expect(
          adapter.paths, contains('POST /trips/trip-1/travel-segments/retry'));
      expect(find.text('คำนวณระยะทางไม่สำเร็จ'), findsNothing);
      expect(find.textContaining('15 นาที'), findsWidgets);
    });

    testWidgets('a retry that still fails says so', (tester) async {
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _failedLegDay())),
      ];
      adapter.replies['POST /trips/trip-1/travel-segments/retry'] = [
        FakeReply(201, [
          {
            'id': 'seg1',
            'dayId': 'd1',
            'fromPlaceId': 's1',
            'toPlaceId': 's2',
            'order': 0,
            'travelMode': 'DRIVE',
            'routeStatus': 'FAILED',
          },
        ]),
      ];
      await open(tester);

      final retry = find.byKey(retryLegButtonKey);
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('ยังคำนวณระยะทางบางช่วงไม่ได้ ลองใหม่อีกครั้งภายหลัง'),
          findsOneWidget);
      expect(find.text('คำนวณระยะทางไม่สำเร็จ'), findsOneWidget);
    });

    testWidgets('a stop with no location asks for one, not a retry',
        (tester) async {
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _failedLegDay(located: false))),
      ];
      await open(tester);

      expect(find.text('เพิ่มตำแหน่งเพื่อคำนวณระยะทาง'), findsOneWidget);
      expect(find.byKey(retryLegButtonKey), findsNothing);
    });
  });

  group('วิธีเดินทาง', () {
    Map<String, dynamic> seg({
      String mode = 'WALK',
      String source = 'AUTO',
      String status = 'CALCULATED',
      int? minutes = 7,
      double? km = 0.5,
      String? reason,
    }) =>
        <String, dynamic>{
          if (reason != null) 'failureReason': reason,
          'id': 'seg1',
          'dayId': 'd1',
          'fromPlaceId': 's1',
          'toPlaceId': 's2',
          'order': 0,
          'travelMode': mode,
          'travelModeSource': source,
          'routeStatus': status,
          'durationMinutes': minutes,
          'distanceKilometers': km,
        };

    /// Two located stops whose leg only the server has described.
    List<Map<String, dynamic>> day(Map<String, dynamic> segment) => [
          <String, dynamic>{
            'id': 'd1',
            'dayNumber': 1,
            'date': '2026-08-20',
            'activities': <Map<String, dynamic>>[
              {
                'id': 's1',
                'title': 'วัดโพธิ์',
                'category': 'sightseeing',
                'order': 0,
                'cost': 0,
                'location': {'name': 'วัดโพธิ์', 'lat': 13.74, 'lng': 100.49},
              },
              {
                'id': 's2',
                'title': 'พระบรมมหาราชวัง',
                'category': 'sightseeing',
                'order': 1,
                'cost': 0,
                'location': {'name': 'วัง', 'lat': 13.75, 'lng': 100.49},
              },
            ],
            'travelSegments': [segment],
          },
        ];

    Future<void> open(WidgetTester tester, Map<String, dynamic> segment) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: day(segment))),
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
    }

    testWidgets('a walk the server picked reads as เดิน, marked แนะนำ',
        (tester) async {
      await open(tester, seg());

      expect(find.text('เดิน • 7 นาที • 0.5 กม.'), findsOneWidget);
      expect(find.text('แนะนำ'), findsOneWidget);
      expect(find.text('ขับรถ'), findsNothing);
    });

    testWidgets('a mode the traveller picked carries no แนะนำ mark',
        (tester) async {
      await open(
        tester,
        seg(mode: 'TRANSIT', source: 'USER', minutes: 25, km: 6.3),
      );

      expect(find.text('ขนส่งสาธารณะ • 25 นาที • 6.3 กม.'), findsOneWidget);
      expect(find.text('แนะนำ'), findsNothing);
    });

    testWidgets(
        'the sheet ticks แนะนำอัตโนมัติ and saves a new mode on the tap',
        (tester) async {
      await open(tester, seg());
      adapter.replies['PATCH /travel-segments/seg1/travel-mode'] = [
        FakeReply(
            200, seg(mode: 'TRANSIT', source: 'USER', minutes: 25, km: 6.3)),
      ];

      await tester.tap(find.text('เดิน • 7 นาที • 0.5 กม.'));
      await tester.pumpAndSettle();

      expect(find.byType(TravelLegSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(routeModeResultKey),
          matching: find.text('ระบบแนะนำ: เดิน • 7 นาที • 0.5 กม.'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(routeModeChipKey(TravelMode.transit)));
      await tester.pumpAndSettle();

      expect(adapter.bodyOf('PATCH /travel-segments/seg1/travel-mode'),
          {'travelMode': 'TRANSIT'});
      expect(
        find.descendant(
          of: find.byKey(routeModeResultKey),
          matching: find.text('ขนส่งสาธารณะ • 25 นาที • 6.3 กม.'),
        ),
        findsOneWidget,
      );
      // Saved already — the sheet stays open for the rest of the leg.
      expect(find.byType(TravelLegSheet), findsOneWidget);
      // Nothing of the traveller's own description went up with it.
      expect(adapter.paths, isNot(contains('PATCH /items/s2')));
    });

    testWidgets('แนะนำอัตโนมัติ sends AUTO', (tester) async {
      await open(
          tester, seg(mode: 'DRIVE', source: 'USER', minutes: 4, km: 2.1));
      adapter.replies['PATCH /travel-segments/seg1/travel-mode'] = [
        FakeReply(200, seg()),
      ];

      await tester.tap(find.text('ขับรถ • 4 นาที • 2.1 กม.'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(routeModeChipKey(null)));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(adapter.bodyOf('PATCH /travel-segments/seg1/travel-mode'),
          {'travelMode': 'AUTO'});
      expect(find.text('ระบบแนะนำ: เดิน • 7 นาที • 0.5 กม.'), findsOneWidget);
    });

    testWidgets('no route in the picked mode offers ให้ระบบแนะนำ, not a retry',
        (tester) async {
      await open(
        tester,
        seg(
          mode: 'TRANSIT',
          source: 'USER',
          status: 'FAILED',
          minutes: null,
          km: null,
        ),
      );
      adapter.replies['PATCH /travel-segments/seg1/travel-mode'] = [
        FakeReply(200, seg(mode: 'DRIVE', minutes: 9, km: 3.2)),
      ];

      expect(find.text('ไม่พบเส้นทางขนส่งสาธารณะ'), findsOneWidget);
      expect(find.byKey(retryLegButtonKey), findsNothing);

      final recommend = find.byKey(recommendLegButtonKey);
      await tester.ensureVisible(recommend);
      await tester.pumpAndSettle();
      await tester.tap(recommend);
      await tester.pumpAndSettle();
      // The reload goes out once the PATCH has landed.
      await tester.pumpAndSettle();

      expect(adapter.bodyOf('PATCH /travel-segments/seg1/travel-mode'),
          {'travelMode': 'AUTO'});
      // The plan reloads afterwards.
      expect(
        adapter.paths.where((p) => p == 'GET /trips/trip-1').length,
        greaterThan(1),
      );
    });

    testWidgets('NO_COORDINATES asks for a location and hides the modes',
        (tester) async {
      // Both stops carry coordinates here, so only the server's reason can
      // tell the row that the leg cannot be routed.
      await open(
        tester,
        seg(
          mode: 'DRIVE',
          status: 'FAILED',
          minutes: null,
          km: null,
          reason: 'NO_COORDINATES',
        ),
      );

      expect(find.text('เพิ่มตำแหน่งเพื่อคำนวณระยะทาง'), findsOneWidget);
      expect(find.byKey(retryLegButtonKey), findsNothing);
      expect(find.byKey(recommendLegButtonKey), findsNothing);

      await tester.tap(find.text('เพิ่มตำแหน่งเพื่อคำนวณระยะทาง'));
      await tester.pumpAndSettle();

      expect(find.byKey(routeModeChipKey(null)), findsNothing);
      expect(find.byKey(routeModeChipKey(TravelMode.walk)), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(routeModeResultKey),
          matching: find.textContaining('ยังไม่มีตำแหน่ง'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a recommendation with NO_ROUTE offers neither retry nor AUTO',
        (tester) async {
      await open(
        tester,
        seg(
          mode: 'DRIVE',
          status: 'FAILED',
          minutes: null,
          km: null,
          reason: 'NO_ROUTE',
        ),
      );

      expect(find.text('ไม่พบเส้นทางระหว่างสองจุดนี้'), findsOneWidget);
      expect(find.byKey(retryLegButtonKey), findsNothing);
      expect(find.byKey(recommendLegButtonKey), findsNothing);
    });

    testWidgets('PROVIDER_ERROR on an own pick is worth a retry',
        (tester) async {
      await open(
        tester,
        seg(
          mode: 'WALK',
          source: 'USER',
          status: 'FAILED',
          minutes: null,
          km: null,
          reason: 'PROVIDER_ERROR',
        ),
      );

      expect(find.text('คำนวณระยะทางไม่สำเร็จ'), findsOneWidget);
      expect(find.byKey(retryLegButtonKey), findsOneWidget);
      expect(find.byKey(recommendLegButtonKey), findsNothing);
    });

    testWidgets('ให้ระบบแนะนำ that lands on a stop with no location says so',
        (tester) async {
      await open(
        tester,
        seg(
          mode: 'TRANSIT',
          source: 'USER',
          status: 'FAILED',
          minutes: null,
          km: null,
          reason: 'NO_ROUTE',
        ),
      );
      adapter.replies['PATCH /travel-segments/seg1/travel-mode'] = [
        FakeReply(
          200,
          seg(
            mode: 'DRIVE',
            status: 'FAILED',
            minutes: null,
            km: null,
            reason: 'NO_COORDINATES',
          ),
        ),
      ];

      final recommend = find.byKey(recommendLegButtonKey);
      await tester.ensureVisible(recommend);
      await tester.pumpAndSettle();
      await tester.tap(recommend);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(find.textContaining('ยังไม่มีตำแหน่ง'), findsOneWidget);
    });

    testWidgets('แนะนำการเดินทางใหม่ in the menu re-picks every leg',
        (tester) async {
      await open(tester, seg(mode: 'DRIVE', minutes: 4, km: 0.4));
      adapter.replies['POST /trips/trip-1/travel-segments/recommend'] = [
        FakeReply(200, [seg()]),
      ];

      await tester.tap(find.byKey(planMenuButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(recommendAllLegsButtonKey));
      await tester.pumpAndSettle();

      expect(adapter.paths,
          contains('POST /trips/trip-1/travel-segments/recommend'));
      expect(find.text('อัปเดตวิธีเดินทางตามคำแนะนำแล้ว'), findsOneWidget);
    });
  });

  testWidgets('a stop card has one ⋯ button whose sheet offers แก้ไข and ลบ',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The old inline edit and delete buttons are gone from the card.
    expect(find.byTooltip('ลบสถานที่'), findsNothing);
    expect(find.byTooltip('แก้ไขสถานที่'), findsNothing);

    final more = find.byTooltip('ตัวเลือกสถานที่').first;
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();

    final sheet = find.byKey(stopMenuSheetKey);
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('แก้ไข')),
        findsOneWidget);
    expect(
        find.descendant(of: sheet, matching: find.text('ลบ')), findsOneWidget);

    // Picking แก้ไข closes the menu and opens the stop's own sheet.
    await tester.tap(find.descendant(of: sheet, matching: find.text('แก้ไข')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.text('แก้ไขสถานที่'), findsOneWidget);
  });

  testWidgets(
      '+ เพิ่มสถานที่ sits beside who-can-see and adds to the day shown',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // One row with the visibility chip, even on the narrowest phone.
    final add = find.byKey(addPlaceButtonKey);
    expect(
        tester.getCenter(add).dy,
        moreOrLessEquals(tester.getCenter(find.byType(PostAudienceChip)).dy,
            epsilon: 2));

    // The day picker decides where the stop goes.
    await tester.tap(find.text('วันที่ 2'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(AddPlaceSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AddPlaceSheet),
        matching: find.text('Fri, 21 Aug'),
      ),
      findsWidgets,
    );
  });

  testWidgets('ลบ asks first, then deletes the stop and refreshes the plan',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];
    adapter.replies['DELETE /items/s1'] = [FakeReply(200, null)];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await openStopAction(tester, 'ลบ');
    await tester.pumpAndSettle();
    expect(find.text('ลบสถานที่นี้?'), findsOneWidget);

    // Backing out must not touch the server.
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(adapter.paths.contains('DELETE /items/s1'), isFalse);

    await openStopAction(tester, 'ลบ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ลบ').last);
    await tester.pumpAndSettle();

    expect(adapter.paths.contains('DELETE /items/s1'), isTrue);
    // The plan was re-read, so the list reflects the deletion.
    expect(
      adapter.paths.where((p) => p == 'GET /trips/trip-1').length,
      greaterThan(1),
    );
  });

  testWidgets('a signed-out delete says so instead of failing silently',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];
    adapter.replies['DELETE /items/s1'] = [
      FakeReply(401, {'message': 'Unauthorized'})
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await openStopAction(tester, 'ลบ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ลบ').last);
    await tester.pumpAndSettle();

    expect(find.text('เข้าสู่ระบบก่อนลบสถานที่'), findsOneWidget);
  });

  group('เพิ่มสถานที่', () {
    /// Opens the sheet from วันที่ 1's "+ สถานที่" button.
    Future<void> openSheet(WidgetTester tester) async {
      adapter = FakeAdapter(<String, List<FakeReply>>{
        'GET /trips/trip-1': [FakeReply(200, _tripJson(days: _filledDay()))],
        'POST /days/d1/items': [
          FakeReply(201, <String, dynamic>{
            'activity': <String, dynamic>{
              'id': 'new-stop',
              'title': 'วัดเชียงทอง',
              'order': 2,
            },
          }),
        ],
        'POST /trips/trip-1/itinerary/travel-segments/retry': [
          FakeReply(200, <String, dynamic>{}),
        ],
      });
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      // The day cards sit well below the hero on a phone.
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
    }

    /// Scoped to the sheet: "เพิ่มสถานที่" is both the sheet's title and its
    /// button.
    Finder inSheet(String text) => find.descendant(
          of: find.byType(AddPlaceSheet),
          matching: find.text(text),
        );

    testWidgets('opens as a bottom sheet with the form the design shows',
        (tester) async {
      await openSheet(tester);

      expect(inSheet('เพิ่มสถานที่'), findsNWidgets(2)); // title and button
      expect(inSheet('ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ'), findsOneWidget);
      for (final label in [
        'ชื่อกิจกรรม',
        'วัน',
        'เวลา',
        'ประเภท',
        'ค่าใช้จ่าย (ต่อคน)',
        'เพิ่มโน้ต',
      ]) {
        // "เวลา" is both a label and the empty field's own placeholder, as
        // the design has it.
        expect(inSheet(label), findsWidgets, reason: label);
      }
      expect(inSheet('เพิ่มรูป'), findsOneWidget);
      expect(inSheet('ยกเลิก'), findsOneWidget);
    });

    testWidgets('the add button waits for a name', (tester) async {
      await openSheet(tester);

      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: inSheet('เพิ่มสถานที่').last,
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);

      await tester.enterText(find.byType(TextField).first, 'วัดเชียงทอง');
      await tester.pumpAndSettle();

      final enabled = tester.widget<FilledButton>(
        find.ancestor(
          of: inSheet('เพิ่มสถานที่').last,
          matching: find.byType(FilledButton),
        ),
      );
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('sends the form to the chosen day', (tester) async {
      await openSheet(tester);

      await tester.enterText(find.byType(TextField).first, 'วัดเชียงทอง');
      await tester.pumpAndSettle();
      await tester.tap(inSheet('เพิ่มสถานที่').last);
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /days/d1/items');
      expect(body, isNotNull);
      expect(body!['customName'], 'วัดเชียงทอง');
      // Nothing else was filled in, so nothing else is sent — an untouched
      // cost must not write a ฿0 line.
      expect(body.containsKey('costAmount'), isFalse);
      expect(body.containsKey('startTime'), isFalse);
      expect(body.containsKey('notes'), isFalse);
    });

    testWidgets('every field the form collects reaches the server',
        (tester) async {
      // Two days, so the day picker has somewhere else to send the stop.
      adapter = FakeAdapter(<String, List<FakeReply>>{
        'GET /trips/trip-1': [
          FakeReply(
              200,
              _tripJson(days: [
                ..._filledDay(),
                <String, dynamic>{
                  'id': 'd2',
                  'dayNumber': 2,
                  'date': '2026-08-21',
                  'activities': <Map<String, dynamic>>[],
                },
              ])),
        ],
        'POST /days/d2/items': [
          FakeReply(201, <String, dynamic>{
            'activity': <String, dynamic>{
              'id': 'new',
              'title': 'x',
              'order': 0
            },
          }),
        ],
        'POST /trips/trip-1/itinerary/travel-segments/retry': [
          FakeReply(200, <String, dynamic>{}),
        ],
      });
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();

      await tester.enterText(
          find.widgetWithText(TextField, 'เช่น ทานอาหารเช้า, ชมพระอาทิตย์ตก'),
          'วัดร่องขุ่น');
      await tester.enterText(find.widgetWithText(TextField, '0'), '350');
      await tester.enterText(
          find.widgetWithText(TextField, 'เช่น ออกก่อนเวลา ~5 นาที'),
          'ไปเช้าคนน้อย');
      await tester.pumpAndSettle();

      // Category
      await tester.tap(find.text('ประเภทการเที่ยว'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ร้านอาหาร').last);
      await tester.pumpAndSettle();

      // Move it to วันที่ 2
      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('21 Aug').last);
      await tester.pumpAndSettle();

      await tester.tap(inSheet('เพิ่มสถานที่').last);
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /days/d2/items');
      expect(body, isNotNull, reason: 'the stop should go to the chosen day');
      expect(body!['customName'], 'วัดร่องขุ่น');
      expect(body['costAmount'], 350);
      expect(body['costCurrency'], 'THB');
      expect(body['notes'], 'ไปเช้าคนน้อย');
      expect(body['category'], 'food');
    });

    testWidgets('a stop that was added is not reported as a failure',
        (tester) async {
      adapter = FakeAdapter(<String, List<FakeReply>>{
        'GET /trips/trip-1': [FakeReply(200, _tripJson(days: _filledDay()))],
        'POST /days/d1/items': [
          FakeReply(201, <String, dynamic>{
            'activity': <String, dynamic>{
              'id': 'new',
              'title': 'x',
              'order': 0
            },
          }),
        ],
        // Re-measuring the legs is a courtesy after the write; the stop is
        // already saved whether or not it succeeds.
        'POST /trips/trip-1/travel-segments/retry': [
          FakeReply(500, <String, dynamic>{'message': 'boom'}),
        ],
      });
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();

      await tester.enterText(
          find.widgetWithText(TextField, 'เช่น ทานอาหารเช้า, ชมพระอาทิตย์ตก'),
          'วัดร่องขุ่น');
      await tester.pumpAndSettle();
      await tester.tap(inSheet('เพิ่มสถานที่').last);
      await tester.pumpAndSettle();

      // The stop exists on the server…
      expect(adapter.bodyOf('POST /days/d1/items'), isNotNull);
      // …so the sheet must close rather than accuse the traveller of failing
      // and invite a second tap that adds the stop twice.
      expect(find.byType(AddPlaceSheet), findsNothing);
      expect(find.textContaining('เพิ่มสถานที่ไม่สำเร็จ'), findsNothing);
    });

    testWidgets('สำรวจ hands over to the explorer instead of stacking',
        (tester) async {
      await openSheet(tester);
      await tester.tap(inSheet('สำรวจ'));
      await tester.pumpAndSettle();

      // The form is gone before the explorer opens.
      expect(find.byType(AddPlaceSheet), findsNothing);
    });
  });

  testWidgets('the nav row and the tabs stay put while the plan scrolls',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter = FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/trip-1': [FakeReply(200, _tripJson(days: _filledDay()))],
    });
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    final navAtRest = tester.getRect(find.text('สร้างทริป'));
    final tabsAtRest = tester.getRect(find.text('จัดแผน'));

    // Far enough that the hero is gone and the tabs have reached the top.
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pumpAndSettle();

    final navPinned = tester.getRect(find.text('สร้างทริป'));
    final tabsPinned = tester.getRect(find.text('จัดแผน'));

    // The nav row never moves — it is pinned from the first frame.
    expect(navPinned, navAtRest);
    // The tabs travel up out of the page and come to rest below it.
    expect(tabsPinned.top, lessThan(tabsAtRest.top));
    expect(tabsPinned.top, greaterThanOrEqualTo(navPinned.bottom));

    // Scrolling further leaves both exactly where they are.
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('สร้างทริป')), navPinned);
    expect(tester.getRect(find.text('จัดแผน')), tabsPinned);
  });

  testWidgets('a stop added with no category still counts as a place',
      (tester) async {
    adapter = FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/trip-1': [
        FakeReply(
            200,
            _tripJson(days: [
              <String, dynamic>{
                'id': 'd1',
                'dayNumber': 1,
                'date': '2026-08-20',
                'activities': <Map<String, dynamic>>[
                  // The add form leaves ประเภท empty unless it is picked.
                  {'id': 's1', 'title': 'ร้านลับ', 'order': 0},
                ],
              },
            ])),
      ],
    });
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The plan gained a place, so the hero must not still read zero.
    expectStat(tester, 'ที่เที่ยว', '1');
  });

  testWidgets('a part-filled plan still shows every day it claims',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 2200 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Four days of duration, but only day 1 has an itinerary row — the state
    // a plan is in the moment something is added to its first day.
    adapter = FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/trip-1': [
        FakeReply(
            200,
            _tripJson(
              days: _filledDay(),
              schedule: <String, dynamic>{
                'durationDays': 4,
                'durationNights': 3
              },
            )),
      ],
    });
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // The days with no row yet must still be reachable, or nothing can ever
    // be added to them.
    for (final day in ['วันที่ 1', 'วันที่ 2', 'วันที่ 3', 'วันที่ 4']) {
      expect(find.text(day), findsWidgets, reason: day);
    }
  });

  testWidgets('a plan with no day rows yet creates one before adding',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1600 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Exactly what POST /trips leaves behind: three days of duration, no
    // itinerary rows at all.
    adapter = FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/trip-1': [
        FakeReply(200, _tripJson(days: const <Map<String, dynamic>>[])),
      ],
      'POST /trips/trip-1/days': [
        FakeReply(201, <String, dynamic>{
          'id': 'day-new',
          'dayNumber': 1,
          'activities': <dynamic>[],
        }),
      ],
      'POST /days/day-new/items': [
        FakeReply(201, <String, dynamic>{
          'activity': <String, dynamic>{'id': 's9', 'title': 'x', 'order': 0},
        }),
      ],
      'POST /trips/trip-1/itinerary/travel-segments/retry': [
        FakeReply(200, <String, dynamic>{}),
      ],
    });

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    final add = find.byKey(addPlaceButtonKey);
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();

    // The day was created rather than the traveller being told to go away.
    expect(adapter.bodyOf('POST /trips/trip-1/days'), isNotNull);
    expect(find.byType(AddPlaceSheet), findsOneWidget);
    expect(
      find.textContaining('วันนี้ยังไม่มีในแผน'),
      findsNothing,
    );

    // And the stop goes onto the day that was just made.
    await tester.enterText(find.byType(TextField).first, 'วัดร่องขุ่น');
    await tester.pumpAndSettle();
    await tester.tap(find
        .descendant(
          of: find.byType(AddPlaceSheet),
          matching: find.text('เพิ่มสถานที่'),
        )
        .last);
    await tester.pumpAndSettle();

    expect(adapter.bodyOf('POST /days/day-new/items')?['customName'],
        'วัดร่องขุ่น');
  });

  testWidgets('สรุปงบ prints what was spent, the cap and what is left',
      (tester) async {
    await openBudgetTab(tester);

    expect(inBudgetTab('฿15,200'), findsOneWidget);
    expect(inBudgetTab('฿24,000'), findsOneWidget);
    expect(inBudgetTab('เหลือ ฿8,800 จะเท่างบ'), findsOneWidget);
  });

  testWidgets('a trip over its cap says so rather than showing a minus',
      (tester) async {
    final over = _spentBudgetJson()..['budgetLimit'] = 12000;
    await openBudgetTab(tester, budget: over);

    expect(inBudgetTab('เกินงบ ฿3,200'), findsOneWidget);
  });

  testWidgets('a trip with no cap set does not read as a zero cap',
      (tester) async {
    final none = _spentBudgetJson()..remove('budgetLimit');
    await openBudgetTab(tester, budget: none);

    expect(inBudgetTab('ยังไม่ได้ตั้งงบไว้'), findsOneWidget);
    expect(inBudgetTab('—'), findsOneWidget);
  });

  testWidgets('the pill divides every figure by the head count',
      (tester) async {
    await openBudgetTab(
      tester,
      trip: _tripJson(days: _twoDays())
        ..['customer'] = <String, dynamic>{
          'id': 'u1',
          'name': 'พี่นุ้ย',
          'groupSize': 2,
        },
    );

    // Per person is what the design leads with: 15,200 over two travellers.
    expect(inBudgetTab('฿7,600'), findsOneWidget);
    expect(inBudgetTab('฿15,200'), findsNothing);

    await tester.tap(inBudgetTab('ค่าใช้จ่ายต่อคน'));
    await tester.pumpAndSettle();

    expect(inBudgetTab('฿15,200'), findsOneWidget);
    expect(inBudgetTab('ค่าใช้จ่ายทั้งทริป'), findsOneWidget);
  });

  testWidgets('the legend lists each category with its own amount',
      (tester) async {
    await openBudgetTab(tester);

    expect(inBudgetTab('4 รายการ'), findsOneWidget);
    for (final pair in [
      ['ค่าที่พัก', '฿8,000'],
      ['ค่าอาหาร / ของกิน', '฿4,200'],
      ['ค่าเดินทาง', '฿3,000'],
    ]) {
      expect(inBudgetTab(pair[0]), findsWidgets, reason: pair[0]);
      expect(inBudgetTab(pair[1]), findsWidgets, reason: pair[1]);
    }
  });

  testWidgets('every day of the plan gets a card, spent on or not',
      (tester) async {
    // Everything landed on วันที่ 1; วันที่ 2 is in the plan regardless.
    final firstDayOnly = _spentBudgetJson()
      ..['byDay'] = const <Map<String, dynamic>>[
        {'dayId': 'd1', 'dayNumber': 1, 'date': '2026-08-20', 'amount': 9200},
      ]
      ..['items'] = const <Map<String, dynamic>>[
        {
          'id': 'a1',
          'title': 'Villa Maly',
          'category': 'hotel',
          'amount': 8000,
          'source': 'accommodation',
          'dayNumber': 1,
        },
      ];
    await openBudgetTab(tester, budget: firstDayOnly);

    expect(inBudgetTab('Thu, 20 Aug'), findsOneWidget);
    expect(inBudgetTab('฿9,200'), findsOneWidget);
    // Days 2 and 3 are both in the plan — the trip is three days long — and
    // neither was spent on.
    expect(inBudgetTab('Fri, 21 Aug'), findsOneWidget);
    expect(inBudgetTab('Sat, 22 Aug'), findsOneWidget);
    expect(inBudgetTab('฿0'), findsNWidgets(2));
  });

  testWidgets('opening a day lists its own lines and nothing else',
      (tester) async {
    await openBudgetTab(tester);

    // Day 1 starts open, as the design shows.
    expect(inBudgetTab('รายการค่าใช้จ่าย'), findsOneWidget);
    expect(inBudgetTab('Villa Maly'), findsOneWidget);
    expect(inBudgetTab('ตลาดมืด'), findsOneWidget);
    expect(inBudgetTab('ค่าน้ำมันขาไป'), findsNothing);

    await tester.tap(inBudgetTab('฿6,000'));
    await tester.pumpAndSettle();

    expect(inBudgetTab('ค่าน้ำมันขาไป'), findsOneWidget);
    expect(inBudgetTab('ข้าวซอย'), findsOneWidget);
    expect(inBudgetTab('Villa Maly'), findsNothing);
  });

  testWidgets('ทุกหมวด narrows the open day to one category', (tester) async {
    await openBudgetTab(tester);

    await tester.tap(inBudgetTab('ทุกหมวด'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ค่าอาหาร / ของกิน').last);
    await tester.pumpAndSettle();

    expect(inBudgetTab('ตลาดมืด'), findsOneWidget);
    expect(inBudgetTab('Villa Maly'), findsNothing);
  });

  testWidgets('แก้ไขงบ PATCHes the cap onto the trip, not into the budget',
      (tester) async {
    await openBudgetTab(tester);
    adapter.replies['PATCH /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.tap(inBudgetTab('แก้ไขงบ'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '30000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึกงบ'));
    await tester.pumpAndSettle();

    expect(adapter.bodyOf('PATCH /trips/trip-1')?['budgetLimit'], 30000);
  });

  testWidgets('+ เพิ่มค่าใช้จ่าย files a line under its category and day',
      (tester) async {
    await openBudgetTab(
      tester,
      trip: _tripJson(days: _filledDay())
        ..['customer'] = <String, dynamic>{'groupSize': 2},
    );
    adapter.replies['POST /trips/trip-1/expenses'] = [
      FakeReply(201, <String, dynamic>{
        'id': 'e9',
        'tripId': 'trip-1',
        'title': 'การเดินทาง',
        'amount': 240,
      })
    ];

    await tester.tap(inBudgetTab('เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();

    expect(find.text('รายการที่ 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '120');
    await tester.pumpAndSettle();

    // The type row opens a sheet of its own.
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();
    expect(find.text('เลือกหมวดหมู่'), findsOneWidget);

    await tester
        .tap(find.byKey(expenseCategoryTileKey(ExpenseCategory.transport)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ยืนยัน'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('POST /trips/trip-1/expenses');
    // The field says ต่อคน but TripExpense.amount is counted as-is, so the
    // sheet multiplies by the group of 2 before sending.
    expect(body?['amount'], 240);
    expect(body?['category'], 'transport');
    // No place was picked, so the category names the line.
    expect(body?['title'], 'การเดินทาง');
    // The first day of the plan is preselected, and it has a date.
    expect(body?['date'], '2026-08-20');
  });

  testWidgets('a picked stop becomes the expense title', (tester) async {
    await openBudgetTab(tester, trip: _tripJson(days: _filledDay()));
    adapter.replies['POST /trips/trip-1/expenses'] = [
      FakeReply(201, <String, dynamic>{
        'id': 'e9',
        'tripId': 'trip-1',
        'title': 'วัดเชียงทอง',
        'amount': 300,
      })
    ];

    await tester.tap(inBudgetTab('เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '300');
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();

    // จากสถานที่ในแผน lists the plan's own stops. The dropdown sits on its
    // null item, so ไม่ระบุสถานที่ is what opens it.
    await tester.tap(find.text('ไม่ระบุสถานที่'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('วัดเชียงทอง').last);
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(expenseCategoryTileKey(ExpenseCategory.shopping)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ยืนยัน'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('POST /trips/trip-1/expenses');
    expect(body?['title'], 'วัดเชียงทอง');
    expect(body?['category'], 'shopping');
  });

  testWidgets('the sheet stays blocked until a line has an amount and a type',
      (tester) async {
    await openBudgetTab(tester, trip: _tripJson(days: _filledDay()));

    await tester.tap(inBudgetTab('เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();

    FilledButton confirm() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'เพิ่มค่าใช้จ่าย'));
    expect(confirm().onPressed, isNull);

    // An amount alone is not enough — the category is what files it.
    await tester.enterText(find.byType(TextField).first, '80');
    await tester.pumpAndSettle();
    expect(confirm().onPressed, isNull);

    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(expenseCategoryTileKey(ExpenseCategory.food)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ยืนยัน'));
    await tester.pumpAndSettle();

    expect(confirm().onPressed, isNotNull);
  });

  testWidgets('+ เพิ่มค่าใช้จ่าย adds a second line, and the bin removes it',
      (tester) async {
    await openBudgetTab(tester, trip: _tripJson(days: _filledDay()));

    await tester.tap(inBudgetTab('เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();
    expect(find.text('รายการที่ 2'), findsNothing);

    // The orange add inside the sheet, not the budget tab's button behind it.
    await tester.tap(find.byKey(addExpenseLineKey));
    await tester.pumpAndSettle();
    expect(find.text('รายการที่ 2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline).last);
    await tester.pumpAndSettle();
    expect(find.text('รายการที่ 2'), findsNothing);
  });

  testWidgets('both expense sheets lay out on a narrow phone', (tester) async {
    await openBudgetTab(tester, trip: _tripJson(days: _filledDay()));
    // openBudgetTab uses a tall view; narrow it to the smallest phone the app
    // supports, which is where the mock's side-by-side labels stop fitting.
    tester.view.physicalSize = const Size(320 * 3, 1600 * 3);

    await tester.tap(inBudgetTab('เพิ่มค่าใช้จ่าย'));
    await tester.pumpAndSettle();
    expect(find.text('รายการที่ 1'), findsOneWidget);
    expect(find.text('ต่อคน'), findsOneWidget);
    // The ฿ shows on an untouched field, which prefixText would not do.
    expect(find.text('฿'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();

    // Six tiles wrap to three-up rather than overflowing.
    expect(find.text('จากสถานที่ในแผน'), findsOneWidget);
    expect(find.text('(ไม่บังคับ)'), findsOneWidget);
    for (final category in expenseCategoryTiles) {
      expect(find.byKey(expenseCategoryTileKey(category)), findsOneWidget);
    }
  });

  testWidgets('the map FAB hides the map, and brings it back', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();

    // The map is open to begin with, and the FAB offers to close it.
    expect(find.textContaining('แผนที่ยังไม่ได้ตั้งค่า'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.textContaining('แผนที่ยังไม่ได้ตั้งค่า'), findsNothing);
    expect(find.byIcon(Icons.map_outlined), findsWidgets);
    // Folding the map away must not take the day's stops with it.
    expect(find.text('วันที่ 1'), findsOneWidget);
    expect(find.text('วัดเชียงทอง'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('แผนที่ยังไม่ได้ตั้งค่า'), findsOneWidget);
  });

  testWidgets('the map FAB belongs to ทริปของฉัน alone', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);

    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);

    // Hiding the map then leaving the tab must not strand the FAB.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('จัดแผน'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('the pinned tab bar follows the tab that is showing',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    /// The selected tab is the white-on-green one.
    String selectedTab() => tester
        .widgetList<Text>(find.descendant(
          of: find.byType(AnimatedContainer),
          matching: find.byType(Text),
        ))
        .firstWhere((t) => t.style?.color == Colors.white)
        .data!;

    expect(selectedTab(), 'จัดแผน');

    await tester.tap(find.text('ทริปของฉัน'));
    await tester.pumpAndSettle();
    // The bar is a pinned SliverPersistentHeader, which will happily keep its
    // last build unless the delegate says otherwise.
    expect(selectedTab(), 'ทริปของฉัน');

    await tester.tap(find.text('สรุปงบ'));
    await tester.pumpAndSettle();
    expect(selectedTab(), 'สรุปงบ');
  });

  testWidgets('แก้ไข opens the add form filled in, and PATCHes what changed',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];
    adapter.replies['PATCH /items/s1'] = [
      FakeReply(200, <String, dynamic>{
        'id': 's1',
        'title': 'วัดเชียงทอง',
        'category': 'sightseeing',
        'order': 0,
        'cost': 300,
      })
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await openStopAction(tester, 'แก้ไข');
    await tester.pumpAndSettle();

    // Same sheet as + สถานที่, retitled, with the stop's own values in it.
    expect(find.text('แก้ไขสถานที่'), findsOneWidget);
    expect(find.text('บันทึก'), findsOneWidget);
    // The stop card behind the sheet prints the same time, so look inside it.
    expect(
      find.descendant(
        of: find.byType(AddPlaceSheet),
        matching: find.text('08:30 AM'),
      ),
      findsOneWidget,
    );
    final fields =
        tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.first.controller!.text, 'วัดเชียงทอง');
    expect(fields[1].controller!.text, '300');
    expect(fields.last.controller!.text, 'วัดคู่บ้านคู่เมือง ศิลปะล้านช้าง');

    // Change the notes only.
    await tester.enterText(find.byType(TextField).last, 'ไปก่อน 8 โมง');
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('PATCH /items/s1')!;
    expect(body['notes'], 'ไปก่อน 8 โมง');
    // Untouched fields stay out of the body — a present key means "change it".
    expect(body.containsKey('customName'), isFalse);
    expect(body.containsKey('startTime'), isFalse);
    expect(body.containsKey('costAmount'), isFalse);
    expect(find.text('แก้ไขสถานที่'), findsNothing);
  });

  testWidgets('clearing a note while editing sends a clear, not nothing',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay()))
    ];
    adapter.replies['PATCH /items/s1'] = [
      FakeReply(200, <String, dynamic>{
        'id': 's1',
        'title': 'วัดเชียงทอง',
        'category': 'sightseeing',
        'order': 0,
        'cost': 300,
      })
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await openStopAction(tester, 'แก้ไข');
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('PATCH /items/s1')!;
    expect(body.containsKey('notes'), isTrue);
    expect(body['notes'], isNull);
  });

  /// Day 1 with three stops: s2's leg is filled in, s3's is blank.
  List<Map<String, dynamic>> threeStops() {
    final days = _filledDay();
    (days[0]['activities'] as List).add(<String, dynamic>{
      'id': 's3',
      'title': 'พูสี',
      'category': 'sightseeing',
      'order': 2,
      'cost': 0,
    });
    return days;
  }

  Future<void> openPlan(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: threeStops()))
    ];
    for (final id in ['s2', 's3']) {
      adapter.replies['PATCH /items/$id'] = [
        FakeReply(200, <String, dynamic>{
          'id': id,
          'title': id,
          'category': 'sightseeing',
          'order': 1,
          'cost': 0,
        })
      ];
    }
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
  }

  testWidgets('+ เพิ่มการเดินทาง opens the first blank leg of the day',
      (tester) async {
    await openPlan(tester);

    await tester.tap(find.text('เพิ่มการเดินทาง'));
    await tester.pumpAndSettle();

    // s2's leg is already filled, so the blank one is ตลาดมืด → พูสี.
    expect(find.byType(TravelLegSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TravelLegSheet),
        matching: find.text('จาก ตลาดมืด'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(TravelLegSheet),
        matching: find.text('พูสี'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('saving a leg PATCHes the arriving stop, hours as minutes',
      (tester) async {
    await openPlan(tester);
    await tester.tap(find.text('เพิ่มการเดินทาง'));
    await tester.pumpAndSettle();

    // Nothing to save until a way of travelling is picked.
    FilledButton save() => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'บันทึก'));
    expect(save().onPressed, isNull);

    await tester.tap(find.byKey(travelTypeChipKey(TravelType.tukTuk)));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(TravelLegSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '1.5');
    await tester.tap(find.text('Min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hr').last);
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '120');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('PATCH /items/s3')!;
    expect(body['travelTypeFromPrev'], 'tuk_tuk');
    expect(body['travelTimeFromPrevMin'], 90);
    expect(body['travelCostFromPrevAmount'], 120);
    expect(body['travelCostFromPrevCurrency'], 'THB');
    // Blank fields clear rather than linger from an earlier edit.
    expect(body.containsKey('travelNotesFromPrev'), isTrue);
    expect(body['travelNotesFromPrev'], isNull);
    expect(find.byType(TravelLegSheet), findsNothing);
  });

  testWidgets('tapping a filled leg edits it, prefilled', (tester) async {
    await openPlan(tester);

    await tester.tap(find.text('รถเช่า • 15 นาที • ฿3,500'));
    await tester.pumpAndSettle();

    expect(find.text('แก้ไขการเดินทาง'), findsOneWidget);
    final fields = tester
        .widgetList<TextField>(find.descendant(
          of: find.byType(TravelLegSheet),
          matching: find.byType(TextField),
        ))
        .toList();
    expect(fields[0].controller!.text, '15');
    expect(fields[1].controller!.text, '3500');

    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();
    expect(
        adapter.bodyOf('PATCH /items/s2')?['travelTypeFromPrev'], 'rental_car');
  });

  testWidgets('ใช้กับทุกช่วงที่ว่าง fills every blank leg, and only those',
      (tester) async {
    await openPlan(tester);
    // Open the filled s2 leg; s3 is the one blank leg on the day.
    await tester.tap(find.text('รถเช่า • 15 นาที • ฿3,500'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(travelTypeChipKey(TravelType.walk)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('ใช้กับทุกช่วงที่ว่าง'));
    await tester.pumpAndSettle();

    expect(adapter.bodyOf('PATCH /items/s2')?['travelTypeFromPrev'], 'walk');
    expect(adapter.bodyOf('PATCH /items/s3')?['travelTypeFromPrev'], 'walk');
  });

  testWidgets('+ เพิ่มเติม takes the traveller\'s own word for the leg',
      (tester) async {
    await openPlan(tester);
    await tester.tap(find.text('เพิ่มการเดินทาง'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(travelTypeChipKey(TravelType.other)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(TravelLegSheet),
            matching: find.byType(TextField),
          )
          .first,
      'สองแถว',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('PATCH /items/s3')!;
    expect(body['travelTypeFromPrev'], 'other');
    expect(body['travelCustomTypeFromPrev'], 'สองแถว');
  });

  testWidgets('the travel sheet lays out on a narrow phone', (tester) async {
    // The sheet on its own: the plan page behind it is not laid out for 320pt
    // yet, and this is about the sheet.
    tester.view.physicalSize = const Size(320 * 3, 900 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: TravelLegSheet(
            tripId: 'trip-1',
            from: const LegEnd(position: 1, name: 'สนามบินนานาชาติหลวงพระบาง'),
            to: const LegEnd(position: 2, name: 'Manda de Laos Restaurant'),
            arriving: Activity.fromJson(const <String, dynamic>{
              'id': 's2',
              'title': 'Manda de Laos Restaurant',
              'order': 1,
              'cost': 0,
            }),
            emptyLegs: const <Activity>[],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('ใช้เวลา (ประเมินคร่าวๆได้)'), findsOneWidget);
    expect(find.text('เครื่องบิน'), findsOneWidget);
    expect(find.text('บันทึก'), findsOneWidget);
  });

  testWidgets('dragging a stop onto another day moves it there',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays())),
      FakeReply(200, _tripJson(days: _twoDays())),
    ];
    adapter.replies['PATCH /items/s1/assign'] = [
      FakeReply(200, <String, dynamic>{
        'id': 's1',
        'title': 'วัดเชียงทอง',
        'category': 'sightseeing',
        'order': 0,
        'cost': 300,
      })
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // s1 is first on day 1; day 2 is off screen, so drop it on its chip.
    await dragStopTo(
      tester,
      find.byIcon(Icons.drag_handle).first,
      tester.getCenter(find.text('วันที่ 2')),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();

    // A move, not a reorder: neither day's order endpoint is touched.
    // A chip appends: day 2 already has one stop.
    expect(adapter.bodyOf('PATCH /items/s1/assign'), {
      'tripDayId': 'd2',
      'orderIndex': 1,
    });
    expect(adapter.paths.any((p) => p.contains('/items/order')), isFalse);
  });

  testWidgets('a stop dropped on a day header goes to the end of that day',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays())),
      FakeReply(200, _tripJson(days: _twoDays())),
    ];
    adapter.replies['PATCH /items/s2/assign'] = [
      FakeReply(200, <String, dynamic>{
        'id': 's2',
        'title': 'ตลาดมืด',
        'category': 'food',
        'order': 1,
        'cost': 0,
      })
    ];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await dragStopTo(
      tester,
      find.byIcon(Icons.drag_handle).at(1),
      tester.getCenter(find.text('วันที่ 2').first),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();

    // Day 2 holds one stop, so the end is index 1.
    expect(adapter.bodyOf('PATCH /items/s2/assign'), {
      'tripDayId': 'd2',
      'orderIndex': 1,
    });
  });

  testWidgets('changing the day in the edit sheet moves the stop',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _twoDays()))
    ];
    final stopJson = <String, dynamic>{
      'id': 's1',
      'title': 'วัดเชียงทอง',
      'category': 'sightseeing',
      'order': 0,
      'cost': 300,
    };
    adapter.replies['PATCH /items/s1'] = [FakeReply(200, stopJson)];
    adapter.replies['PATCH /items/s1/assign'] = [FakeReply(200, stopJson)];

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    await openStopAction(tester, 'แก้ไข');
    await tester.pumpAndSettle();

    // Day 1 is "Thu, 20 Aug"; pick day 2.
    await tester.tap(find
        .descendant(
          of: find.byType(AddPlaceSheet),
          matching: find.text('Thu, 20 Aug'),
        )
        .first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fri, 21 Aug').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();

    expect(adapter.bodyOf('PATCH /items/s1/assign'), {'tripDayId': 'd2'});
  });

  testWidgets('เพิ่มการเดินทาง only sits in a blank gap before a next stop',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Day 1: s1 → s2 (leg described) → s3 (leg blank). Day 2: one stop.
    final days = _twoDays();
    (days[0]['activities'] as List).add(<String, dynamic>{
      'id': 's3',
      'title': 'พูสี',
      'category': 'sightseeing',
      'order': 2,
      'cost': 0,
    });
    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: days))
    ];
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    // Exactly one: the blank s2 → s3 gap. Not after พูสี (no next stop), not
    // on the single-stop day 2, and not in place of the described leg.
    expect(find.text('เพิ่มการเดินทาง'), findsOneWidget);
    final add = tester.getTopLeft(find.text('เพิ่มการเดินทาง')).dy;
    expect(add, greaterThan(tester.getTopLeft(find.text('ตลาดมืด')).dy));
    expect(add, lessThan(tester.getTopLeft(find.text('พูสี')).dy));
    expect(find.text('รถเช่า • 15 นาที • ฿3,500'), findsOneWidget);
  });

  testWidgets('ที่พักของคุณ is hidden when the trip has no accommodation',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1/budget'] = [
      FakeReply(200, _budgetJson(const <Map<String, dynamic>>[]))
    ];
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('ที่พักของคุณ'), findsNothing);
    // The schedule below it is unaffected.
    expect(find.text('ตารางแผน'), findsOneWidget);
  });

  testWidgets('the plan shows who can see it, and the sheet changes it',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay())..['visibility'] = 'public')
    ];
    adapter.replies['PATCH /trips/trip-1'] = [
      FakeReply(
          200, _tripJson(days: _filledDay())..['visibility'] = 'followers')
    ];
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.text('Public'), findsOneWidget);

    await tester.tap(find.text('Public'));
    await tester.pumpAndSettle();
    // The composer's sheet, asking about the plan rather than a post.
    expect(find.text('ใครเห็นแผนนี้'), findsOneWidget);
    expect(find.text('Only me'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    await tester.tap(find.text('Followers'));
    await tester.pumpAndSettle();

    expect(adapter.bodyOf('PATCH /trips/trip-1'), {'visibility': 'followers'});
    expect(find.text('ใครเห็นแผนนี้'), findsNothing);
    expect(find.text('Followers'), findsOneWidget);
  });

  testWidgets('a failed visibility change puts the old choice back',
      (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    adapter.replies['GET /trips/trip-1'] = [
      FakeReply(200, _tripJson(days: _filledDay())..['visibility'] = 'private')
    ];
    adapter.replies['PATCH /trips/trip-1'] = [
      FakeReply(401, <String, dynamic>{'message': 'Unauthorized'})
    ];
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Only me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Public'));
    await tester.pumpAndSettle();

    expect(find.text('เข้าสู่ระบบก่อนเปลี่ยนการมองเห็น'), findsOneWidget);
    expect(find.text('Only me'), findsOneWidget);
  });

  group('stop location', () {
    Finder inSheet(String text) => find.descendant(
          of: find.byType(AddPlaceSheet),
          matching: find.text(text),
        );

    Map<String, dynamic> place(String id, String name) => <String, dynamic>{
          'id': id,
          'name': name,
          'address': 'หลวงพระบาง',
          'lat': 19.89,
          'lng': 102.13,
          'imageUrl': '',
        };

    Future<void> openAdd(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: _filledDay()))
      ];
      adapter.replies['GET /places/search'] = [
        FakeReply(
            200, [place('p-wat', 'วัดเชียงทอง'), place('p-x', 'ตลาดเช้า')])
      ];
      adapter.replies['POST /days/d1/items'] = [
        FakeReply(201, <String, dynamic>{
          'activity': <String, dynamic>{'id': 'new', 'title': 'x', 'order': 2},
        })
      ];
      adapter.replies['POST /trips/trip-1/travel-segments/retry'] = [
        FakeReply(200, const <dynamic>[])
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
    }

    Future<void> pickPlace(
        WidgetTester tester, String query, String name) async {
      await tester.tap(find.byKey(const ValueKey('stop-location-field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(LocationPickerSheet),
          matching: find.byType(TextField),
        ),
        query,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find
          .descendant(
            of: find.byType(LocationPickerSheet),
            matching: find.text(name),
          )
          .first);
      await tester.pumpAndSettle();
    }

    testWidgets('a name and a place go up together', (tester) async {
      await openAdd(tester);

      await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ทานอาหารเช้า, ชมพระอาทิตย์ตก'),
        'ใส่บาตรตอนเช้า',
      );
      await pickPlace(tester, 'วัด', 'วัดเชียงทอง');

      // The pick shows in the field, apart from the name.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stop-location-field')),
          matching: find.text('วัดเชียงทอง'),
        ),
        findsOneWidget,
      );

      await tester.tap(inSheet('เพิ่มสถานที่').last);
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /days/d1/items')!;
      expect(body['customName'], 'ใส่บาตรตอนเช้า');
      expect(body['placeId'], 'p-wat');
      // Our own place ids, with photos resolved — never a photo-less record.
      final search =
          adapter.requests.firstWhere((r) => r.path == '/places/search');
      expect(search.queryParameters['resolvePhotos'], true);
    });

    testWidgets('a place alone is enough; the server names the stop',
        (tester) async {
      await openAdd(tester);

      FilledButton add() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'เพิ่มสถานที่'));
      expect(add().onPressed, isNull);

      await pickPlace(tester, 'ตลาด', 'ตลาดเช้า');
      expect(add().onPressed, isNotNull);

      await tester.tap(inSheet('เพิ่มสถานที่').last);
      await tester.pumpAndSettle();

      final body = adapter.bodyOf('POST /days/d1/items')!;
      expect(body['placeId'], 'p-x');
      expect(body.containsKey('customName'), isFalse);
    });

    testWidgets('editing a place-only stop starts with an empty name',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final days = _filledDay();
      final first = (days[0]['activities'] as List)[0] as Map<String, dynamic>;
      first['location'] = <String, dynamic>{
        'name': 'วัดเชียงทอง',
        'placeId': 'p-wat',
        'lat': 19.89,
        'lng': 102.13,
      };
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: days))
      ];
      adapter.replies['GET /places/search'] = [
        FakeReply(200, [place('p-x', 'ตลาดเช้า')])
      ];
      adapter.replies['PATCH /items/s1'] = [
        FakeReply(200, <String, dynamic>{
          'id': 's1',
          'title': 'ตลาดเช้า',
          'order': 0,
          'cost': 300,
        })
      ];
      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();
      await openStopAction(tester, 'แก้ไข');
      await tester.pumpAndSettle();

      // Title == place name, so the stop is just the place: the name field
      // stays empty rather than repeating it.
      expect(
        tester
            .widget<TextField>(find.widgetWithText(
                TextField, 'เช่น ทานอาหารเช้า, ชมพระอาทิตย์ตก'))
            .controller!
            .text,
        isEmpty,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stop-location-field')),
          matching: find.text('วัดเชียงทอง'),
        ),
        findsOneWidget,
      );

      // Removing the place with no name leaves nothing to save.
      await tester.tap(find.byTooltip('เอาสถานที่ออก'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'บันทึก'))
            .onPressed,
        isNull,
      );

      // Picking another place sends only the place.
      await pickPlace(tester, 'ตลาด', 'ตลาดเช้า');
      await tester.tap(find.text('บันทึก'));
      await tester.pumpAndSettle();
      final body = adapter.bodyOf('PATCH /items/s1')!;
      expect(body['placeId'], 'p-x');
      expect(body.containsKey('customName'), isFalse);
    });
  });

  group('Add Location sheet', () {
    Map<String, dynamic> place(String id, String name, double lat) =>
        <String, dynamic>{
          'id': id,
          'name': name,
          'address': 'หลวงพระบาง',
          'lat': lat,
          'lng': 102.13,
          'imageUrl': '',
        };

    Future<void> openPicker(
      WidgetTester tester, {
      required LocationService service,
      List<Map<String, dynamic>>? days,
    }) async {
      tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      adapter.replies['GET /trips/trip-1'] = [
        FakeReply(200, _tripJson(days: days ?? _filledDay()))
      ];
      adapter.replies['GET /places/suggest'] = [
        // Popularity order from the server; the sheet re-sorts by distance.
        FakeReply(200, [
          place('p-far', 'พูสี', 19.9),
          place('p-near', 'วัดเชียงทอง', 19.8901),
        ])
      ];
      await tester.pumpWidget(ProviderScope(
        overrides: [
          plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
          locationServiceProvider.overrideWithValue(service),
          locationPermissionStoreProvider
              .overrideWithValue(InMemoryLocationPermissionStore()),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(routes: [
            GoRoute(
              path: '/',
              name: AppRoute.editTrip.name,
              builder: (_, __) => const EditTripScreen(tripId: 'trip-1'),
            ),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tapAddAndLocation(WidgetTester tester) async {
      final add = find.byKey(addPlaceButtonKey);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stop-location-field')));
      await tester.pumpAndSettle();
    }

    testWidgets('opens as the reference draws it', (tester) async {
      await openPicker(tester, service: const UnsupportedLocationService());
      await tapAddAndLocation(tester);

      expect(find.text('Add Location'), findsOneWidget);
      expect(find.text('ค้นหาสถานที่'), findsOneWidget);
      expect(find.text('Use Current location'), findsOneWidget);
      // A new stop has no place to take off.
      expect(find.text('ลบสถานที่ออกจากจุดนี้'), findsNothing);
    });

    testWidgets('Use Current location lists places nearby, nearest first',
        (tester) async {
      await openPicker(tester, service: _FixedLocation(19.89, 102.13));
      await tapAddAndLocation(tester);

      await tester.tap(find.text('Use Current location'));
      await tester.pumpAndSettle();

      expect(find.text('ใกล้ตำแหน่งของคุณ'), findsOneWidget);
      final near = tester.getTopLeft(find.text('วัดเชียงทอง').last).dy;
      final far = tester.getTopLeft(find.text('พูสี').last).dy;
      expect(near, lessThan(far));

      final suggest =
          adapter.requests.firstWhere((r) => r.path == '/places/suggest');
      expect(suggest.queryParameters['lat'], 19.89);

      // Picking one fills the field with a real place.
      await tester.tap(find
          .descendant(
            of: find.byType(LocationPickerSheet),
            matching: find.text('วัดเชียงทอง'),
          )
          .first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stop-location-field')),
          matching: find.text('วัดเชียงทอง'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('with no way to locate, it says so instead of failing',
        (tester) async {
      // What every phone does today: no location plugin, and signed out
      // here, so there is no stored position to fall back on either.
      await openPicker(tester, service: const UnsupportedLocationService());
      await tapAddAndLocation(tester);

      await tester.tap(find.text('Use Current location'));
      await tester.pumpAndSettle();

      expect(find.text('ยังไม่มีตำแหน่งปัจจุบัน ลองค้นหาด้วยชื่อแทน'),
          findsOneWidget);
      expect(adapter.paths.any((p) => p.contains('/places/suggest')), isFalse);
    });

    testWidgets('ลบสถานที่ออกจากจุดนี้ takes the place off the stop',
        (tester) async {
      final days = _filledDay();
      ((days[0]['activities'] as List)[0] as Map<String, dynamic>)['location'] =
          <String, dynamic>{
        'name': 'วัดเชียงทอง',
        'placeId': 'p-wat',
        'lat': 19.89,
        'lng': 102.13,
      };
      await openPicker(tester,
          service: const UnsupportedLocationService(), days: days);

      await openStopAction(tester, 'แก้ไข');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stop-location-field')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ลบสถานที่ออกจากจุดนี้'));
      await tester.pumpAndSettle();

      expect(find.byType(LocationPickerSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stop-location-field')),
          matching: find.text('เลือกสถานที่'),
        ),
        findsOneWidget,
      );
    });
  });
}

/// A device that grants permission and reports one fixed position.
/// Hands back the same photos for every multi-pick.
class _MultiPhotoPicker extends ImagePickerPlatform {
  _MultiPhotoPicker(this.photos);
  final List<XFile> photos;

  @override
  Future<List<XFile>> getMultiImageWithOptions(
          {MultiImagePickerOptions options =
              const MultiImagePickerOptions()}) async =>
      photos;
}

class _FixedLocation implements LocationService {
  _FixedLocation(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  @override
  Future<LocationPermissionStatus> requestPermission() async =>
      LocationPermissionStatus.granted;

  @override
  Future<LocationFix?> currentFix() async =>
      LocationFix(latitude: latitude, longitude: longitude);
}
