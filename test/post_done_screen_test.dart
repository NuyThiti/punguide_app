import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/features/remix_trip/presentation/post_done_screen.dart';
import 'package:pluno/features/trip_detail/presentation/share_trip.dart';
import 'package:pluno/features/trip_detail/presentation/trip_pdf.dart';
import 'package:share_plus/share_plus.dart';

import 'support/fake_api.dart';

const _link = 'https://paigun-punguide.vercel.app/shared-trips/tok';

Map<String, dynamic> _share() => <String, dynamic>{
      'id': 'share-1',
      'shareUrl': _link,
      'shareToken': 'tok',
      'accessLevel': 'view',
      'isActive': true,
    };

Map<String, dynamic> _trip() => <String, dynamic>{
      'id': 'trip-1',
      'ownerId': 'u1',
      'type': 'content',
      'title': 'ทริปน่าน',
      'destination': 'น่าน',
      'status': 'shared',
      'schedule': <String, dynamic>{},
      'totalBudget': 0,
      'visibility': 'public',
      'remixCount': 0,
      'mediaSummary': <String, dynamic>{},
      'isSaved': false,
      'isLiked': false,
      'likeCount': 0,
      'days': <Object>[],
      'contents': <Object>[],
      'createdAt': '2026-12-01T00:00:00.000Z',
      'updatedAt': '2026-12-01T00:00:00.000Z',
    };

void main() {
  late List<Uri> launched;
  late List<ShareParams> shared;
  late List<String> pdfs;
  late String? clipboard;

  setUp(() {
    launched = [];
    shared = [];
    pdfs = [];
    clipboard = null;
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  });

  FakeAdapter okAdapter() => FakeAdapter({
        'POST /trips/trip-1/share': <FakeReply>[FakeReply(201, _share())],
        'GET /trips/trip-1': <FakeReply>[FakeReply(200, _trip())],
      });

  Future<void> open(
    WidgetTester tester, {
    FakeAdapter? adapter,
    PostDoneReason reason = PostDoneReason.published,
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = adapter ?? okAdapter();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        plunoApiProvider.overrideWith((ref) async => fakeApi(api)),
        externalUrlLauncherProvider.overrideWithValue((uri) async {
          launched.add(uri);
          return true;
        }),
        shareSheetProvider.overrideWithValue((p) async => shared.add(p)),
        tripPdfBuilderProvider.overrideWithValue((trip, link) async {
          pdfs.add('${trip.title}|$link');
          return Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
        }),
      ],
      child: MaterialApp(
        home: PostDoneScreen(tripId: 'trip-1', reason: reason),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, String label) async {
    // The circle sits just above its label.
    final column = find.ancestor(
      of: find.text(label),
      matching: find.byType(Column),
    );
    await tester.tap(
        find.descendant(of: column.first, matching: find.byType(InkWell)));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  testWidgets('lays out on a phone without overflow', (tester) async {
    await open(tester);

    expect(find.text('PunGuide Done!'), findsOneWidget);
    // Default reason: a post's own first publish, not a remix.
    expect(find.text('บันทึกโพสต์เรียบร้อยแล้ว'), findsOneWidget);
    expect(find.text('คัดลอกลิงก์'), findsOneWidget);
    expect(find.text('LINE'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('อื่น ๆ'), findsOneWidget);
    expect(find.text('ปิด'), findsOneWidget);
    expect(find.text('อยู่ต่อ'), findsNothing);
    expect(find.text('ดูทริปของฉัน'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the remix reason shows its own subtitle', (tester) async {
    await open(tester, reason: PostDoneReason.remix);

    expect(find.text('Remix ลงทริปของคุณสำเร็จแล้ว'), findsOneWidget);
    expect(find.text('บันทึกโพสต์เรียบร้อยแล้ว'), findsNothing);
  });

  testWidgets('คัดลอกลิงก์ copies the minted share link', (tester) async {
    final adapter = okAdapter();
    await open(tester, adapter: adapter);

    await tapLabel(tester, 'คัดลอกลิงก์');

    expect(clipboard, _link);
    expect(find.text('คัดลอกลิงก์แล้ว'), findsOneWidget);
    expect(adapter.paths, contains('POST /trips/trip-1/share'));
  });

  testWidgets('LINE opens line.me with the title above the link',
      (tester) async {
    await open(tester);

    await tapLabel(tester, 'LINE');

    expect(launched, hasLength(1));
    expect(launched.single.host, 'line.me');
    expect(launched.single.queryParameters['text'], 'ทริปน่าน\n$_link');
  });

  testWidgets('อื่น ๆ hands the message to the platform sheet',
      (tester) async {
    await open(tester);

    await tapLabel(tester, 'อื่น ๆ');

    expect(shared.single.text, 'ทริปน่าน\n$_link');
  });

  testWidgets('PDF builds the trip into a file and shares it', (tester) async {
    await open(tester);

    await tapLabel(tester, 'PDF');

    expect(pdfs, ['ทริปน่าน|$_link']);
    final params = shared.single;
    expect(params.files, hasLength(1));
    expect(params.files!.single.mimeType, 'application/pdf');
    expect(params.fileNameOverrides, ['ทริปน่าน.pdf']);
  });

  testWidgets('the link is minted once for every button', (tester) async {
    final adapter = okAdapter();
    await open(tester, adapter: adapter);

    await tapLabel(tester, 'คัดลอกลิงก์');
    await tapLabel(tester, 'อื่น ๆ');

    expect(
      adapter.paths.where((p) => p == 'POST /trips/trip-1/share'),
      hasLength(1),
    );
  });

  testWidgets('a failed link says so and shares nothing', (tester) async {
    await open(
      tester,
      adapter: FakeAdapter({
        'POST /trips/trip-1/share': <FakeReply>[
          FakeReply(500, <String, dynamic>{'message': 'boom'}),
        ],
      }),
    );

    await tapLabel(tester, 'อื่น ๆ');

    expect(find.text('สร้างลิงก์แชร์ไม่สำเร็จ ลองอีกครั้ง'), findsOneWidget);
    expect(shared, isEmpty);
  });

  testWidgets('ปิด closes the page', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PostDoneScreen(tripId: 'trip-1'))),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ปิด'));
    await tester.pumpAndSettle();

    expect(find.text('PunGuide Done!'), findsNothing);
    expect(find.text('go'), findsOneWidget);
  });
}
