import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/features/create_post/domain/models/post_draft.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_title_field.dart';
import 'package:pluno/features/create_post/presentation/widgets/title_suggestion_chips.dart';
import 'package:pluno/features/create_post/presentation/providers/title_suggestion_providers.dart';
import 'package:pluno/features/create_post/domain/services/title_suggestion_engine.dart';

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
      // The real templates, read synchronously: an asset read never settles
      // inside the fake-async test clock.
      titleSuggestionEngineProvider.overrideWith((ref) async =>
          TitleSuggestionEngine(TitleSuggestionConfig.fromJsonString(
              File(titleSuggestionsAsset).readAsStringSync()))),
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

Finder _chip(String title) => find.widgetWithText(TitleSuggestionChip, title);

void main() {
  testWidgets('with no place the sheet offers General titles', (tester) async {
    final adapter = FakeAdapter({});
    final result = await _open(tester, adapter);
    await tester.pumpAndSettle();
    expect(_chip('แจกพิกัดที่เที่ยว'), findsOneWidget);
    expect(_chip('วันหยุดไปไหนดี?'), findsOneWidget);
    // Templates with an unknown {province} are skipped, never half-filled.
    expect(find.textContaining('เที่ยวแบบชิล'), findsNothing);

    await tester.ensureVisible(_chip('ที่นี่ดีจนอยากบอกต่อ'));
    await tester.pumpAndSettle();
    await tester.tap(_chip('ที่นี่ดีจนอยากบอกต่อ'));
    await tester.pump();
    await tester.tap(find.byKey(postTitleConfirmKey));
    await tester.pumpAndSettle();
    expect((await result())!.title, 'ที่นี่ดีจนอยากบอกต่อ');
    // Offline: nothing was asked of the API.
    expect(adapter.paths, isEmpty);
  });

  testWidgets('a cafe place switches the chips to Cafe', (tester) async {
    final adapter = FakeAdapter({});
    await _open(tester, adapter,
        place: const PostPlace(
            id: 'p1', name: 'Akha Ama', area: 'เชียงใหม่', category: 'cafe'));
    await tester.pumpAndSettle();
    expect(_chip('คาเฟ่ลับที่อยากบอกต่อ'), findsOneWidget);
    await tester.ensureVisible(_chip('แจกพิกัดคาเฟ่เชียงใหม่'));
    expect(_chip('แจกพิกัดคาเฟ่เชียงใหม่'), findsOneWidget);
  });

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

    await tester.ensureVisible(find.text('สนามหลวงสายชิล'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('สนามหลวงสายชิล'));
    await tester.pump();
    await tester.tap(find.byKey(postTitleConfirmKey));
    await tester.pumpAndSettle();
    expect((await result())!.title, 'สนามหลวงสายชิล');
  });

  testWidgets('without a place the button is off and calls nothing',
      (tester) async {
    final adapter = FakeAdapter({});
    await _open(tester, adapter);
    await tester.tap(find.text('แนะนำชื่อ'));
    await tester.pumpAndSettle();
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

    // The button is paused now: another tap sends nothing.
    await tester.tap(find.text('แนะนำชื่อ'));
    await tester.pumpAndSettle();
    expect(adapter.paths.where((p) => p == 'POST /ai/title-suggestions'),
        hasLength(1));
  });
}
