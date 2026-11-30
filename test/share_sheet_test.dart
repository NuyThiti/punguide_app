import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/trip_detail/presentation/share_trip.dart';
import 'package:pluno/features/trip_detail/presentation/widgets/share_sheet.dart';
import 'package:share_plus/share_plus.dart';

const _url = 'https://paigun-punguide.vercel.app/shared-trips/tok';

void main() {
  late List<Uri> launched;
  late List<ShareParams> shared;
  late String? clipboard;
  var launchResult = true;

  setUp(() {
    launched = [];
    shared = [];
    clipboard = null;
    launchResult = true;
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        externalUrlLauncherProvider.overrideWithValue((uri) async {
          launched.add(uri);
          return launchResult;
        }),
        shareSheetProvider.overrideWithValue((p) async => shared.add(p)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () =>
                  showShareSheet(context, ref, url: _url, title: 'ทริปน่าน'),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the five targets under แชร์ไปแอปอื่น', (tester) async {
    await open(tester);
    expect(find.text('แชร์ไปแอปอื่น'), findsOneWidget);
    for (final label in ['คัดลอกลิงก์', 'LINE', 'Instagram', 'X', 'อื่น ๆ']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('คัดลอกลิงก์ copies the link and closes', (tester) async {
    await open(tester);
    await tester.tap(find.text('คัดลอกลิงก์'));
    await tester.pumpAndSettle();
    expect(clipboard, _url);
    expect(find.text('แชร์ไปแอปอื่น'), findsNothing);
    expect(find.text('คัดลอกลิงก์แล้ว'), findsOneWidget);
  });

  testWidgets('LINE opens line.me share with the title and link',
      (tester) async {
    await open(tester);
    await tester.tap(find.text('LINE'));
    await tester.pumpAndSettle();
    expect(launched.single.host, 'line.me');
    expect(launched.single.queryParameters['text'], 'ทริปน่าน\n$_url');
  });

  testWidgets('X opens the post intent', (tester) async {
    await open(tester);
    await tester.tap(find.text('X'));
    await tester.pumpAndSettle();
    expect(launched.single.host, 'x.com');
    expect(launched.single.queryParameters, {'text': 'ทริปน่าน', 'url': _url});
  });

  testWidgets('Instagram copies the link and opens the app', (tester) async {
    await open(tester);
    await tester.tap(find.text('Instagram'));
    await tester.pumpAndSettle();
    expect(clipboard, _url);
    expect(launched.first.scheme, 'instagram');
    expect(find.text('คัดลอกลิงก์แล้ว วางใน Instagram ได้เลย'), findsOneWidget);
  });

  testWidgets('a target that will not open says so', (tester) async {
    launchResult = false;
    await open(tester);
    await tester.tap(find.text('LINE'));
    await tester.pumpAndSettle();
    expect(find.text('เปิด LINE ไม่สำเร็จ'), findsOneWidget);
  });

  testWidgets('อื่น ๆ hands the message to the platform sheet',
      (tester) async {
    await open(tester);
    await tester.tap(find.text('อื่น ๆ'));
    await tester.pumpAndSettle();
    expect(shared.single.text, 'ทริปน่าน\n$_url');
    expect(shared.single.subject, 'ทริปน่าน');
  });
}
