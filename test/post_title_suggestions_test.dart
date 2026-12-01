import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/features/create_post/domain/models/post_draft.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_title_field.dart';

import 'support/fake_api.dart';

Future<Future<PostTitleResult?> Function()> _open(
  WidgetTester tester,
  FakeAdapter adapter, {
  PostPlace? place,
  List<TravelStyle> styles = const [],
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  PostTitleResult? result;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      plunoApiProvider.overrideWith((ref) async => fakeApi(adapter)),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await showPostTitleSheet(context,
                title: '', styles: styles, place: place),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () async => result;
}

void main() {
  testWidgets('suggested names fill the title', (tester) async {
    final adapter = FakeAdapter({
      'POST /ai/title-suggestions': [
        const FakeReply(200, {
          'suggestions': ['แจกพิกัดสนามหลวง', 'สนามหลวงสายชิล'],
          'source': 'ai',
        }),
      ],
    });
    final result = await _open(tester, adapter,
        place: const PostPlace(id: 'p1', name: 'สนามหลวง'),
        styles: const [TravelStyle.cafe]);

    await tester.tap(find.text('แนะนำชื่อ'));
    await tester.pumpAndSettle();
    final body = adapter.bodyOf('POST /ai/title-suggestions')!;
    expect(body['location'], 'สนามหลวง');
    expect(body['category'], 'คาเฟ่');
    expect(body.containsKey('description'), isFalse);
    expect(find.text('แนะนำใหม่'), findsOneWidget);

    await tester.tap(find.text('สนามหลวงสายชิล'));
    await tester.pump();
    await tester.tap(find.byKey(postTitleConfirmKey));
    await tester.pumpAndSettle();
    expect((await result())!.title, 'สนามหลวงสายชิล');
  });

  testWidgets('without a place it asks for one and calls nothing',
      (tester) async {
    final adapter = FakeAdapter({});
    await _open(tester, adapter);
    await tester.tap(find.text('แนะนำชื่อ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('เลือกสถานที่ก่อน'), findsOneWidget);
    expect(adapter.paths, isEmpty);
  });

  testWidgets('the hourly limit says to try later', (tester) async {
    final adapter = FakeAdapter({
      'POST /ai/title-suggestions': [
        const FakeReply(429, {'message': 'Too Many Requests'}),
      ],
    });
    await _open(tester, adapter,
        place: const PostPlace(id: 'p1', name: 'สนามหลวง'));
    await tester.tap(find.text('แนะนำชื่อ'));
    await tester.pumpAndSettle();
    expect(find.text('ขอชื่อบ่อยเกินไป ลองใหม่ภายหลัง'), findsOneWidget);
  });
}
