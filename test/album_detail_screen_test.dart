import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/features/auth/domain/auth_session.dart';
import 'package:pluno/features/auth/presentation/providers/auth_providers.dart';
import 'package:pluno/features/profile/presentation/album_detail_screen.dart';
import 'package:pluno/shared/widgets/cover_image.dart';
import 'package:pluno/features/profile/presentation/providers/profile_providers.dart';
import 'package:pluno/features/trip_detail/presentation/share_trip.dart';
import 'package:share_plus/share_plus.dart';

import 'support/fake_api.dart';

/// The trip itself. Its `contents` carry a single embedded picture on
/// purpose: the gallery holds more, and the grid must follow the gallery.
Map<String, dynamic> _tripJson({
  int totalImages = 4,
  bool hasMore = true,
  List<Map<String, dynamic>>? contents,
  String type = 'content',
  List<Map<String, dynamic>> days = const <Map<String, dynamic>>[],
}) =>
    <String, dynamic>{
      'id': 'album-1',
      'ownerId': 'u1',
      'type': type,
      'title': 'รวมคาเฟ่ลับย่านพระนคร',
      'destination': 'พระนคร, กรุงเทพฯ',
      'status': 'shared',
      'schedule': <String, dynamic>{},
      'totalBudget': 0,
      'tags': <String>[],
      'visibility': 'public',
      'remixCount': 0,
      'mediaSummary': <String, dynamic>{
        'totalImages': totalImages,
        'hasMore': hasMore,
        'galleryEndpoint': '/trips/album-1/media',
      },
      'isSaved': false,
      'isLiked': false,
      'likeCount': 0,
      'days': days,
      'contents': contents ??
          <Map<String, dynamic>>[
            _section('เช้า', <String>['m-1']),
          ],
      'createdAt': '2026-10-12T00:00:00.000Z',
      'updatedAt': '2026-10-12T00:00:00.000Z',
    };

Map<String, dynamic> _galleryPage({
  required int page,
  required List<String> ids,
  int total = 4,
  int limit = 30,
}) =>
    <String, dynamic>{
      'tripId': 'album-1',
      'total': total,
      'page': page,
      'limit': limit,
      'items': <Map<String, dynamic>>[
        for (final id in ids)
          <String, dynamic>{
            'id': id,
            'isCover': false,
            'urls': <String, dynamic>{
              'large': 'https://cdn.test/$id-large.jpg',
              'thumbnail': 'https://cdn.test/$id-thumb.jpg',
            },
          },
      ],
    };

FakeAdapter _adapter({
  List<FakeReply>? gallery,
  Map<String, dynamic>? trip,
  Map<String, List<FakeReply>> extra = const <String, List<FakeReply>>{},
}) =>
    FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/album-1': <FakeReply>[FakeReply(200, trip ?? _tripJson())],
      'GET /trips/album-1/media': gallery ??
          <FakeReply>[
            FakeReply(200, _galleryPage(page: 1, ids: <String>['a', 'b'])),
          ],
      ...extra,
    });

/// What the share sheet would have been handed.
final _shared = <ShareParams>[];

/// A content section headed [title] with one picture per id.
Map<String, dynamic> _section(String title, List<String> ids) =>
    <String, dynamic>{
      'title': title,
      'content': '',
      'images': <Map<String, dynamic>>[
        for (final id in ids)
          <String, dynamic>{
            'mediaId': id,
            'urls': <String, dynamic>{
              'large': 'https://cdn.test/$id-large.jpg',
              'thumbnail': 'https://cdn.test/$id-thumb.jpg',
            },
          },
      ],
    };

/// A post written under อาหาร and เที่ยว, plus a heading with no picture
/// (no chip) and an untitled one (named by its place).
FakeAdapter _sectionedAdapter() => _adapter(
      trip: _tripJson(contents: [
        _section('อาหาร', <String>['f1', 'f2', 'f3', 'f4']),
        _section('เที่ยว', <String>['t1', 't2', 't3', 't4', 't5', 't6']),
        _section('การเดินทาง', <String>[]),
        _section('', <String>['u1']),
      ]),
    );

int _tiles(WidgetTester tester) => find
    .byWidgetPredicate(
      (w) => w is CoverImage && w.source.contains('-thumb.jpg'),
    )
    .evaluate()
    .length;

Widget _harness(FakeAdapter adapter) {
  return ProviderScope(
    overrides: <Override>[
      plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
      authSessionProvider
          .overrideWith((ref) => AuthController(AuthSession.demo)),
      shareSheetProvider
          .overrideWithValue((params) async => _shared.add(params)),
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            name: AppRoute.albumDetail.name,
            builder: (_, __) => const AlbumDetailScreen(albumId: 'album-1'),
          ),
          GoRoute(
            path: '/profile',
            name: AppRoute.profile.name,
            builder: (_, __) => const Scaffold(body: Text('profile-stub')),
          ),
        ],
      ),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

List<String> _paths(FakeAdapter adapter) =>
    adapter.requests.map((r) => '${r.method} ${r.path}').toList();

void main() {
  testWidgets('the pictures come from the gallery, not from contents',
      (tester) async {
    _phone(tester);
    final adapter = _adapter();

    await tester.pumpWidget(_harness(adapter));
    await tester.pumpAndSettle();

    expect(_paths(adapter), contains('GET /trips/album-1/media'));

    // Two tiles from the gallery — the single picture embedded in `contents`
    // is not what the grid is built from.
    expect(find.byType(CoverImage), findsWidgets);
    final gallery =
        adapter.requests.firstWhere((r) => r.path == '/trips/album-1/media');
    expect(gallery.queryParameters['page'], 1);
    expect(gallery.queryParameters['limit'], albumGalleryPageSize);
  });

  testWidgets("a plan's borrowed stop photos still fill the album",
      (tester) async {
    _phone(tester);
    final adapter = _adapter(gallery: <FakeReply>[
      FakeReply(200, <String, dynamic>{
        'tripId': 'album-1',
        'total': 2,
        'page': 1,
        'limit': albumGalleryPageSize,
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'a',
            'isCover': true,
            'urls': <String, dynamic>{
              'large': 'https://cdn.test/a-large.jpg',
              'thumbnail': 'https://cdn.test/a-thumb.jpg',
            },
          },
          // Not a media row: `id` is the stop's, and it cannot be edited,
          // deleted or made the cover. The album only ever shows it.
          <String, dynamic>{
            'id': 'stop-1',
            'isStopPhoto': true,
            'source': 'activity',
            'sourceActivityId': 'stop-1',
            'dayNumber': 2,
            'isCover': false,
            'urls': <String, dynamic>{
              'large': 'https://cdn.test/places/p1/photo',
              'thumbnail': 'https://cdn.test/places/p1/photo',
            },
          },
        ],
      }),
    ]);

    await tester.pumpWidget(_harness(adapter));
    await tester.pumpAndSettle();

    expect(find.text('12 Oct 2026 • 2 รูป'), findsOneWidget);
    expect(find.byType(CoverImage), findsWidgets);
    expect(find.text('อัลบั้มนี้ยังไม่มีรูป'), findsNothing);
  });

  testWidgets('the header counts every picture the trip holds, not the page',
      (tester) async {
    _phone(tester);

    // Four in all, two on this page.
    await tester.pumpWidget(_harness(_adapter()));
    await tester.pumpAndSettle();

    expect(find.text('12 Oct 2026 • 4 รูป'), findsOneWidget);
  });

  testWidgets('more pages are offered and append', (tester) async {
    _phone(tester);
    final adapter = _adapter(gallery: <FakeReply>[
      FakeReply(200, _galleryPage(page: 1, ids: <String>['a', 'b'], limit: 2)),
      FakeReply(200, _galleryPage(page: 2, ids: <String>['c', 'd'], limit: 2)),
    ]);

    await tester.pumpWidget(_harness(adapter));
    await tester.pumpAndSettle();

    // page 1 of 2 with limit 2 and total 4: there is more.
    expect(find.text('โหลดรูปเพิ่ม'), findsOneWidget);

    await tester.tap(find.text('โหลดรูปเพิ่ม'));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.where((r) => r.path == '/trips/album-1/media').length,
      2,
    );
    // The walk is spent, so the button goes.
    expect(find.text('โหลดรูปเพิ่ม'), findsNothing);
  });

  testWidgets('a single full page offers nothing more', (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(
      _adapter(gallery: <FakeReply>[
        FakeReply(
          200,
          _galleryPage(page: 1, ids: <String>['a', 'b'], total: 2),
        ),
      ]),
    ));
    await tester.pumpAndSettle();

    expect(find.text('โหลดรูปเพิ่ม'), findsNothing);
  });

  testWidgets('an empty gallery says so', (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(
      _adapter(
        trip: _tripJson(totalImages: 0, hasMore: false),
        gallery: <FakeReply>[
          FakeReply(200, _galleryPage(page: 1, ids: <String>[], total: 0)),
        ],
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('อัลบั้มนี้ยังไม่มีรูป'), findsOneWidget);
    expect(find.text('12 Oct 2026 • 0 รูป'), findsOneWidget);
  });

  testWidgets('a failed gallery offers to try again without losing the header',
      (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(
      _adapter(gallery: <FakeReply>[const FakeReply(500, <String, dynamic>{})]),
    ));
    await tester.pumpAndSettle();

    expect(find.text('โหลดรูปไม่สำเร็จ'), findsOneWidget);
    expect(find.text('ลองอีกครั้ง'), findsOneWidget);
    // The trip loaded, so its title and summary count still show.
    expect(find.text('รวมคาเฟ่ลับย่านพระนคร'), findsOneWidget);
    expect(find.text('12 Oct 2026 • 4 รูป'), findsOneWidget);
  });

  testWidgets('a failed trip read offers to try again', (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(FakeAdapter(<String, List<FakeReply>>{
      'GET /trips/album-1': <FakeReply>[
        const FakeReply(500, <String, dynamic>{})
      ],
    })));
    await tester.pumpAndSettle();

    expect(find.text('เปิดอัลบั้มไม่สำเร็จ'), findsOneWidget);
  });

  testWidgets('Share hands the album link to the share sheet', (tester) async {
    _phone(tester);
    _shared.clear();
    final adapter = _adapter(extra: <String, List<FakeReply>>{
      'POST /trips/album-1/share': <FakeReply>[
        FakeReply(201, <String, dynamic>{
          'id': 'share-1',
          'shareUrl': 'https://paigun-punguide.vercel.app/shared-trips/tok',
          'shareToken': 'tok',
          'accessLevel': 'view',
          'isActive': true,
        }),
      ],
    });

    await tester.pumpWidget(_harness(adapter));
    await tester.pumpAndSettle();

    // The old design's actions are gone.
    expect(find.text('Share Album'), findsNothing);
    expect(find.text('Select'), findsNothing);

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text('แชร์ไปแอปอื่น'), findsOneWidget);
    await tester.tap(find.text('อื่น ๆ'));
    await tester.pumpAndSettle();

    expect(_paths(adapter), contains('POST /trips/album-1/share'));
    expect(_shared, hasLength(1));
    expect(
      _shared.single.text,
      'รวมคาเฟ่ลับย่านพระนคร\n'
      'https://paigun-punguide.vercel.app/shared-trips/tok',
    );
  });

  testWidgets('a failed share link says so', (tester) async {
    _phone(tester);
    _shared.clear();

    await tester.pumpWidget(_harness(_adapter(extra: <String, List<FakeReply>>{
      'POST /trips/album-1/share': <FakeReply>[
        const FakeReply(500, <String, dynamic>{}),
      ],
    })));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    expect(_shared, isEmpty);
    expect(find.text('สร้างลิงก์แชร์ไม่สำเร็จ ลองอีกครั้ง'), findsOneWidget);
  });

  testWidgets("the chips are the post's own headings", (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(_sectionedAdapter()));
    await tester.pumpAndSettle();

    expect(find.text('ทั้งหมด (4)'), findsOneWidget);
    expect(find.text('อาหาร (4)'), findsOneWidget);
    expect(find.text('เที่ยว (6)'), findsOneWidget);
    expect(find.text('หัวข้อที่ 4 (1)'), findsOneWidget);
    // A heading with no picture gets no chip.
    expect(find.textContaining('การเดินทาง'), findsNothing);

    // ทั้งหมด is the gallery, not the sections: its two pictures.
    expect(_tiles(tester), 2);

    await tester.tap(find.text('อาหาร (4)'));
    await tester.pumpAndSettle();
    // The section's own pictures, complete without paging the gallery.
    expect(_tiles(tester), 4);

    // The test font is wide enough to push later chips off a phone; the row
    // scrolls sideways for exactly that.
    await tester.ensureVisible(find.text('เที่ยว (6)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เที่ยว (6)'));
    await tester.pumpAndSettle();
    expect(_tiles(tester), 6);

    await tester.ensureVisible(find.text('ทั้งหมด (4)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ทั้งหมด (4)'));
    await tester.pumpAndSettle();
    expect(_tiles(tester), 2);
  });

  testWidgets('a trip with no written sections shows only ทั้งหมด',
      (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(_adapter(
      trip: _tripJson(contents: <Map<String, dynamic>>[]),
    )));
    await tester.pumpAndSettle();

    expect(find.text('ทั้งหมด (4)'), findsOneWidget);
    expect(find.textContaining('(1)'), findsNothing);
  });

  testWidgets('a plan sorts its pictures into its days', (tester) async {
    _phone(tester);

    Map<String, dynamic> photo(String id, {int? day, String? stop}) =>
        <String, dynamic>{
          'id': id,
          'isCover': false,
          if (day != null) 'dayNumber': day,
          if (stop != null) 'sourceActivityId': stop,
          'urls': <String, dynamic>{
            'large': 'https://cdn.test/$id-large.jpg',
            'thumbnail': 'https://cdn.test/$id-thumb.jpg',
          },
        };
    Map<String, dynamic> day(int n, List<String> stops) => <String, dynamic>{
          'id': 'day-$n',
          'dayNumber': n,
          'date': '',
          'activities': [
            for (final stop in stops)
              <String, dynamic>{
                'id': stop,
                'time': '',
                'title': stop,
                'category': 'food',
                'order': 0,
                'cost': 0,
              },
          ],
        };

    await tester.pumpWidget(_harness(_adapter(
      trip: _tripJson(
        type: 'plan_trip',
        totalImages: 5,
        hasMore: false,
        contents: <Map<String, dynamic>>[],
        days: [
          day(1, <String>['s1']),
          day(2, <String>['s2']),
          day(3, <String>['s3']),
        ],
      ),
      gallery: <FakeReply>[
        FakeReply(200, <String, dynamic>{
          'tripId': 'album-1',
          'total': 5,
          'page': 1,
          'limit': albumGalleryPageSize,
          'items': [
            // Day 2 by the gallery's own dayNumber, twice.
            photo('a', day: 2),
            photo('b', day: 2),
            // Day 1 by the stop it was filed against.
            photo('c', stop: 's1'),
            // Tied to no day: only under ทั้งหมด.
            photo('d'),
            photo('e', stop: 'gone'),
          ],
        }),
      ],
    )));
    await tester.pumpAndSettle();

    expect(find.text('ทั้งหมด (5)'), findsOneWidget);
    expect(find.text('วันที่ 1 (1)'), findsOneWidget);
    expect(find.text('วันที่ 2 (2)'), findsOneWidget);
    // Day 3 has no picture, so no chip.
    expect(find.textContaining('วันที่ 3'), findsNothing);
    expect(_tiles(tester), 5);

    await tester.ensureVisible(find.text('วันที่ 2 (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('วันที่ 2 (2)'));
    await tester.pumpAndSettle();
    expect(_tiles(tester), 2);
  });

  testWidgets('headings that share a title share a chip', (tester) async {
    _phone(tester);

    await tester.pumpWidget(_harness(_adapter(
      trip: _tripJson(contents: [
        _section('อาหาร', <String>['f1', 'f2']),
        _section('เที่ยว', <String>['t1']),
        _section('อาหาร', <String>['f3']),
      ]),
    )));
    await tester.pumpAndSettle();

    expect(find.text('อาหาร (3)'), findsOneWidget);
    expect(find.text('เที่ยว (1)'), findsOneWidget);
  });
}
