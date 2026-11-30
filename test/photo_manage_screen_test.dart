import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/create_post/presentation/widgets/photo_manage_screen.dart';

const _photos = [
  'assets/images/puntok_london.jpg',
  'assets/images/puntok_osaka.jpg',
  'assets/images/puntok_seoul.jpg',
];

Future<Future<PhotoManageResult?> Function()> _open(WidgetTester tester,
    {String? cover}) async {
  PhotoManageResult? result;
  var done = false;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await showPhotoManageScreen(context,
                paths: _photos, coverPath: cover);
            done = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
  ));
  return () async {
    expect(done, isTrue);
    return result;
  };
}

void main() {
  testWidgets('ticking photos swaps the bar to delete / move',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final result = await _open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('จัดการรูป (3)'), findsOneWidget);
    expect(find.text('ยกเลิก'), findsOneWidget);
    expect(find.text('บันทึก'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('เลือกรูปที่ 2'));
    await tester.pumpAndSettle();
    expect(find.text('ลบรูป (1)'), findsOneWidget);
    expect(find.text('ย้ายรูป'), findsOneWidget);
    expect(find.text('บันทึก'), findsNothing);

    await tester.tap(find.text('ลบรูป (1)'));
    await tester.pumpAndSettle();
    expect(find.text('จัดการรูป (2)'), findsOneWidget);
    expect(find.text('บันทึก'), findsOneWidget);

    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();
    final saved = await result();
    expect(saved!.paths, [_photos[0], _photos[2]]);
    expect(saved.cover, isNull);
    expect(saved.addMore, isFalse);
  });

  testWidgets('the previewed photo can become the cover', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final result = await _open(tester, cover: _photos[0]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('รูปปก'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('photo-manage-tile-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ตั้งเป็นรูปปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();
    expect((await result())!.cover, _photos[2]);
  });

  testWidgets('backing out applies nothing', (tester) async {
    final result = await _open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(await result(), isNull);
  });
}
