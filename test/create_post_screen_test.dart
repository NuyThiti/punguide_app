import 'dart:io';
import 'package:pluno/features/create_post/domain/services/title_suggestion_engine.dart';
import 'package:pluno/features/create_post/presentation/providers/title_suggestion_providers.dart';
import 'package:pluno/features/create_post/presentation/widgets/title_suggestion_chips.dart';
import 'package:pluno/core/api/models/trip_content.dart';
import 'package:pluno/core/api/models/trip.dart';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pluno/core/api/api_providers.dart';
import 'package:pluno/core/router/app_router.dart';
import 'package:pluno/features/create_post/domain/models/post_draft.dart';
import 'package:pluno/features/create_post/presentation/create_post_screen.dart';
import 'package:pluno/features/create_post/presentation/widgets/add_heading_sheet.dart';
import 'package:pluno/features/create_post/presentation/widgets/create_post_header.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_action_bar.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_block.dart';
import 'package:pluno/features/create_post/presentation/widgets/post_title_field.dart';
import 'package:pluno/features/create_post/presentation/widgets/trip_spot_pagination.dart';
import 'package:pluno/features/location_access/domain/location_service.dart';
import 'package:pluno/shared/formatting/spot_detail_text.dart';
import 'package:pluno/shared/widgets/cover_image.dart';
import 'package:pluno/features/remix_trip/presentation/post_done_screen.dart';
import 'package:pluno/features/trip_detail/presentation/post_share_settings_screen.dart';
import 'package:pluno/features/location_access/presentation/providers/location_providers.dart';
import 'package:pluno/features/auth/domain/auth_session.dart';
import 'package:pluno/features/auth/presentation/providers/auth_providers.dart';

import 'package:pluno/features/create_post/domain/services/photo_library_source.dart';
import 'package:pluno/features/create_post/presentation/providers/photo_library_providers.dart';
import 'package:pluno/features/create_post/presentation/start_punguide_post.dart';
import 'package:pluno/features/create_post/presentation/widgets/create_from_photos_sheet.dart'
    show PhotoImportSelection;
import 'package:pluno/features/create_post/presentation/widgets/post_photo_review_screen.dart'
    show PostReviewChoice;
import 'package:pluno/features/create_post/domain/services/trip_photo_grouper.dart';
import 'support/fake_api.dart';

class _CoverImagePicker extends ImagePickerPlatform {
  final paths = [
    'assets/images/puntok_osaka.jpg',
    'assets/images/puntok_london.jpg'
  ];
  @override
  Future<XFile?> getImageFromSource(
          {required ImageSource source,
          ImagePickerOptions options = const ImagePickerOptions()}) async =>
      _UnreadablePhoto(paths.removeAt(0));
}

class _UnreadablePhoto extends XFile {
  _UnreadablePhoto(super.path);
  @override
  Future<Uint8List> readAsBytes() async =>
      throw const FormatException('no metadata');
}

/// A photo whose bytes carry real EXIF GPS — the same hand-built TIFF layout
/// `trip_photo_grouper_test.dart` uses, reading back as (-13.5, 100.25).
class _LocatedPhoto extends XFile {
  _LocatedPhoto(super.path);

  @override
  Future<Uint8List> readAsBytes() async {
    final bytes = Uint8List(178);
    final data = ByteData.sublistView(bytes);
    void u16(int offset, int value) =>
        data.setUint16(offset, value, Endian.little);
    void u32(int offset, int value) =>
        data.setUint32(offset, value, Endian.little);
    void tag(int offset, int id, int type, int count, int value) {
      u16(offset, id);
      u16(offset + 2, type);
      u32(offset + 4, count);
      u32(offset + 8, value);
    }

    bytes[0] = bytes[1] = 73;
    u16(2, 42);
    u32(4, 8);
    u16(8, 2);
    tag(10, 0x8769, 4, 1, 38);
    tag(22, 0x8825, 4, 1, 56);
    u16(38, 1);
    tag(40, 0x9003, 2, 20, 110);
    u16(56, 4);
    tag(58, 1, 2, 2, 83); // South.
    tag(70, 2, 5, 3, 130);
    tag(82, 3, 2, 2, 69); // East.
    tag(94, 4, 5, 3, 154);
    bytes.setRange(110, 129, '2026:09:12 10:30:00'.codeUnits);
    for (final offset in [130, 138, 146, 154, 162, 170]) {
      u32(offset + 4, 1);
    }
    u32(130, 13);
    u32(138, 30);
    u32(154, 100);
    u32(162, 15);
    return bytes;
  }
}

class _SinglePhotoPicker extends ImagePickerPlatform {
  _SinglePhotoPicker(this.photo);
  final XFile photo;
  @override
  Future<XFile?> getImageFromSource(
          {required ImageSource source,
          ImagePickerOptions options = const ImagePickerOptions()}) async =>
      photo;
}

class _TripPicker extends ImagePickerPlatform {
  _TripPicker(this.result, {this.shot});
  final Future<List<XFile>> result;

  /// What the camera hands back, one frame at a time.
  final XFile? shot;
  ImageSource? lastSource;

  @override
  Future<List<XFile>> getMultiImageWithOptions(
      {MultiImagePickerOptions options = const MultiImagePickerOptions()}) {
    lastSource = ImageSource.gallery;
    return result;
  }

  @override
  Future<XFile?> getImageFromSource(
      {required ImageSource source,
      ImagePickerOptions options = const ImagePickerOptions()}) async {
    lastSource = source;
    return shot;
  }
}

/// The item's "รูปภาพ" opens our own library picker now. Its one photo is
/// whatever the test's own fake `ImagePickerPlatform` hands out, so the
/// existing per-test picker fixtures keep deciding which file arrives.
class _PlatformLibrary implements PhotoLibrarySource {
  const _PlatformLibrary();

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<GalleryAsset>> recentPhotos({int limit = 120}) async =>
      [_PlatformAsset()];
}

class _PlatformAsset implements GalleryAsset {
  @override
  String get id => 'library';

  @override
  Future<Uint8List?> thumbnail() async => null;

  @override
  Future<XFile?> toXFile() => ImagePickerPlatform.instance
      .getImageFromSource(source: ImageSource.gallery);
}

/// Picks the library's one photo in the item picker and confirms it.
Future<void> _pickFromLibrary(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('photo-picker-tile-library')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('ต่อไป'));
}

/// What the photo flow behind "เพิ่มจุดถัดไป" and "เพิ่มเนื้อหา" answers with. By default nothing picked
/// and no place — just a fresh, empty spot, the way the button used to work.
PostReviewChoice? _nextSpotChoice = _emptyNextSpot;
const _emptyNextSpot = PostReviewChoice(
  selection: PhotoImportSelection([], null, false),
  useAi: false,
);

Widget _harness(
    {FakeAdapter? adapter,
    ApiTrip? initialTrip,
    List<Override> extra = const []}) {
  // Always a fake client: importing photos now talks to the API before it
  // draws anything, and an unstubbed route answers 500 rather than reaching
  // for plugins the test environment does not have.
  final client = adapter ?? FakeAdapter(<String, List<FakeReply>>{});
  return ProviderScope(
    overrides: [
      plunoApiProvider.overrideWith((ref) async => fakeApi(client)),
      photoLibrarySourceProvider.overrideWithValue(const _PlatformLibrary()),
      // "เพิ่มจุดถัดไป" runs the picker-then-review flow; here it answers
      // straight away with whatever the test set in [_nextSpotChoice].
      punGuidePhotoFlowProvider
          .overrideWithValue((context, ref) async => _nextSpotChoice),
      // Title chips from the real templates; an asset read would never
      // settle under the fake clock.
      titleSuggestionEngineProvider.overrideWith((ref) async =>
          TitleSuggestionEngine(TitleSuggestionConfig.fromJsonString(
              File(titleSuggestionsAsset).readAsStringSync()))),
      ...extra,
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(
        initialLocation: '/posts/create',
        routes: [
          GoRoute(
            path: '/posts/create',
            name: AppRoute.createPost.name,
            builder: (_, __) => CreatePostScreen(initialTrip: initialTrip),
          ),
          GoRoute(
            path: '/',
            name: AppRoute.home.name,
            builder: (_, __) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/trips/:tripId/share',
            name: AppRoute.shareSettings.name,
            builder: (_, state) =>
                PostShareSettingsScreen(tripId: state.params['tripId']!),
          ),
          GoRoute(
            path: '/trips/:tripId/remix/done',
            name: AppRoute.postDone.name,
            builder: (_, state) =>
                PostDoneScreen(tripId: state.params['tripId']!),
          ),
        ],
      ),
    ),
  );
}

/// Grants location, which is what gives `placePinOriginProvider` a point to
/// measure from — the assistant's own currentLocation (see the camera tests)
/// still runs off this, not off the account.
final _located = [
  storedLocationPermissionProvider
      .overrideWithValue(LocationPermissionStatus.granted),
];

Future<void> _pumpComposer(WidgetTester tester,
    {FakeAdapter? adapter,
    ApiTrip? initialTrip,
    List<Override> extra = const []}) async {
  // Taller than a phone on purpose: a spot now carries a name, a location, the
  // story, the attachment row and three detail rows, so two of them do not fit
  // one screen — and a lazy list never builds what it cannot show, which would
  // hide the second spot from the finders rather than prove anything about it.
  tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  // The เชื่อมกับแผนของฉัน step reads the traveller's plans. Without an answer
  // its spinner never stops, and pumpAndSettle would time out on every publish.
  final client = adapter ?? FakeAdapter(<String, List<FakeReply>>{});
  client.replies
      .putIfAbsent('GET /trips/mine', () => [const FakeReply(200, [])]);

  if (client.replies.containsKey('POST /trips/posts') ||
      client.replies.containsKey('POST /trips')) {
    client.replies['GET /places/search'] = [
      const FakeReply(200, [
        {'id': 'place-1', 'mapId': 'map-1', 'name': 'เชียงใหม่'}
      ])
    ];
  }
  // "Next" now lands on the Post Share Settings screen, which reads the
  // draft straight back with a GET before it can show anything — default it
  // to the same shape `POST /trips` answers with (plus the composer's own
  // default audience, public, so a test that never touches visibility still
  // sees it publish public), unless a test wants something richer. Applies
  // whether the draft is freshly created here or reopening an existing one
  // (`initialTrip`), so it is unconditional.
  client.replies.putIfAbsent(
      'GET /trips/trip-new',
      () => [
            FakeReply(200, {...createdTripJson(), 'visibility': 'public'})
          ]);
  await tester.pumpWidget(
      _harness(adapter: client, initialTrip: initialTrip, extra: extra));
  await tester.pumpAndSettle();
}

/// The nearby lookup is a real request, so it leaves the framework and a plain
/// pump never sees its answer.
Future<void> _settleNearby(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  await tester.pumpAndSettle();
}

PostPlace? _cardPlace(WidgetTester tester) =>
    tester.widget<PostIdentityCard>(find.byType(PostIdentityCard)).place;

Future<void> _confirmPlace(WidgetTester tester) async {
  if (tester.widget<PostBlock>(find.byType(PostBlock).first).place != null)
    return;
  tester.widget<PostBlock>(find.byType(PostBlock).first).onPickPlace();
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, 'เชียงใหม่');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.tap(find.text('เชียงใหม่').last);
  await tester.pumpAndSettle();
}

/// A bare adapter with just enough stubbed to let [_confirmPlace] run on a
/// composer pumped with no custom adapter of its own.
FakeAdapter _placesAdapter() => FakeAdapter({
      'GET /places/search': [
        const FakeReply(200, [
          {'id': 'place-1', 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
    });

/// Create from Photos asks where the photos come from before it opens
/// anything. Which answer is given decides whether the assistant is told where
/// the traveller is, so every caller has to say.
///
/// Settling here waits only for the sheet to arrive; the picker has not been
/// asked for anything yet, so nothing is off in the background to hang on.
Future<void> _tapImport(WidgetTester tester, {bool camera = false}) async {
  await tester.tap(_aiButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text('เพิ่มรูป').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(camera ? 'ถ่ายรูป' : 'เลือกจากคลังภาพ'));
}

/// Turns the wheel for work that leaves the framework — uploads, the assistant
/// call, decoding a photo. Plain pumping never advances those, and the import
/// spinner keeps `pumpAndSettle` from ever settling on its own.
Future<void> _settleImport(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    // `hitTestable()` matters once the page has been popped: its content
    // keeps building while its exit transition plays, wrapped in an
    // IgnorePointer the Navigator adds for a route that is no longer
    // current — a plain `find.text` would still "find" it, and tapping that
    // offset would fall straight through to whatever the composer draws at
    // the same spot underneath.
    final create = find.text('สร้างโพสเลย').hitTestable();
    if (create.evaluate().isNotEmpty) {
      await tester.ensureVisible(create);
      await tester.tap(create, warnIfMissed: false);
    }
    // No place picked: the add-location alert asks first; go on without.
    if (find.text('ข้ามไปก่อน').hitTestable().evaluate().isNotEmpty) {
      await tester.tap(find.text('ข้ามไปก่อน').hitTestable());
    }
    if (find.text('ใช้รูปเขียนต่อเอง').hitTestable().evaluate().isNotEmpty) {
      await tester.tap(find.text('ใช้รูปเขียนต่อเอง').hitTestable());
    }
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  // A successful publish pops this page back to the composer — a real route
  // transition now that it is a full page, not a sheet — so settle that too
  // before a caller goes looking for anything on the screen underneath.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Scrolls the composer until [target] is built and on screen. The page is a
/// lazy list, so `ensureVisible` alone throws on anything past the fold.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 300,
      scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

/// Taps the composer's "+" button and picks one option from its menu —
/// 'เพิ่มเนื้อหา' (another item under the current spot) or 'เพิ่มจุดถัดไป'
/// (a whole new spot), replacing what used to be two separate buttons.
Future<void> _tapAddMenu(WidgetTester tester, String option) async {
  await _scrollTo(tester, find.byType(AddMenuButton));
  await tester.tap(find.byType(AddMenuButton));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option));
  await tester.pumpAndSettle();
}

/// "เพิ่มหัวข้อ" → names it in the heading sheet → เพิ่ม.
Future<void> _addHeading(WidgetTester tester, String name) async {
  await _tapAddMenu(tester, 'เพิ่มหัวข้อ');
  await tester.enterText(
      find.descendant(
          of: find.byType(BottomSheet), matching: find.byType(TextField)),
      name);
  await tester.pump();
  await tester.tap(find.byKey(addHeadingConfirmKey));
  await tester.pumpAndSettle();
}

/// Taps the [index]-th item's own ⋮ and picks one option from its sheet —
/// 'ย้ายรูป' or 'ลบชุดข้อมูลนี้', the two the menu ever offers.
Future<void> _tapItemMenu(WidgetTester tester, int index, String option) async {
  final button = find.byTooltip('ตัวเลือก');
  await _scrollTo(tester, button.at(index));
  await tester.tap(button.at(index));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option));
  await tester.pumpAndSettle();
}

/// The story field of a spot. The name field comes first in the tree now, so
/// "the first TextField in a PostBlock" is no longer the body.
Finder _bodyField() => find.byWidgetPredicate((widget) =>
    widget is TextField &&
    widget.decoration?.hintText == 'Tell us about your trip..');

const _a = 'aaaaaaaa-0000-4000-8000-000000000001';
const _b = 'bbbbbbbb-0000-4000-8000-000000000002';
Map<String, dynamic> _image(String id, String path) => {
      'mediaId': id,
      'urls': {'large': path, 'thumbnail': path}
    };

/// The bar's Next: syncs the draft's content to the server (a real request,
/// so it needs actual async turns, not just a settle) and lands on the Post
/// Share Settings screen — connecting a plan, visibility and remix all live
/// there now, not in a picker opened straight off this button.
Future<void> _tapNext(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  // Bounded, not `pumpAndSettle`: an uncertain upload surfaces its own
  // dialog here now (`_syncForShare` runs before any navigation), and that
  // dialog's own progress spinner would never let a plain settle return.
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
}

/// Taps "Share" on the Post Share Settings screen `_tapNext` lands on —
/// publishing starts there and paints its own progress bar, so settle alone
/// would never return.
Future<void> _tapShare(WidgetTester tester) async {
  await tester.tap(find.text('Share'));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  await tester.pumpAndSettle();
}

/// Writes About trip through the Title sheet and confirms it.
Future<void> _fillAboutTrip(
  WidgetTester tester, {
  String overview = '',
  String budget = '',
}) async {
  await tester.tap(find.text('Title..'));
  await tester.pumpAndSettle();
  if (overview.isNotEmpty) {
    await tester.enterText(
        find.widgetWithText(TextField, 'ภาพรวมของทริป'), overview);
  }
  if (budget.isNotEmpty) {
    await tester.enterText(find.widgetWithText(TextField, '0.00'), budget);
  }
  tester.widget<FilledButton>(find.byKey(postTitleConfirmKey)).onPressed!();
  await tester.pumpAndSettle();
}

/// Taps one of a spot's options. The row scrolls sideways now, so a chip past
/// the fold has to be brought on screen before it can be hit.
/// The heading chip, found by its tooltip. Its label was emptied to leave the
/// icon alone, so there is no text on it to look for any more.
final _headingChip = find.byTooltip('ตั้งชื่อหัวข้อ');

Future<void> _tapSpotOption(WidgetTester tester, Finder chip,
    {int item = 0}) async {
  // The "add something" rows live in the รายละเอียดสถานที่ sheet now.
  if (chip.evaluate().isEmpty) await _openDetails(tester, item: item);
  await tester.ensureVisible(chip.first);
  await tester.pumpAndSettle();
  await tester.tap(chip.first);
  await tester.pumpAndSettle();
}

/// The header's "AI สร้างโพสจากรูป".
final _aiButton = find.descendant(
    of: find.byType(CreatePostHeader),
    matching: find.text('AI สร้างโพสจากรูป'));

/// Opens the [item]-th content item's รายละเอียดสถานที่ sheet.
Future<void> _openDetails(WidgetTester tester, {int item = 0}) async {
  final card = find.text('รายละเอียด').at(item);
  await _scrollTo(tester, card);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

Future<void> _finishPublish(WidgetTester tester) async {
  // A new post lands on "PunGuide Done!" before the composer actually
  // closes — "ปิด" is what does the closing. An edit (`initialTrip`)
  // skips that screen and closes straight away.
  for (var i = 0;
      i < 100 &&
          find.text('PunGuide Done!').evaluate().isEmpty &&
          find.text('home').evaluate().isEmpty;
      i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  await tester.pumpAndSettle();
  if (find.text('PunGuide Done!').evaluate().isNotEmpty) {
    await tester.tap(find.widgetWithText(FilledButton, 'ปิด'));
  }
  for (var i = 0; i < 100 && find.text('home').evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  await tester.pumpAndSettle();
}

/// The way into the photo picker for the first item: the empty spot's dashed
/// "เพิ่มรูปภาพ" box, or — once it has a photo — จัดการรูป's add tile.
Future<void> _openPhotoAdder(WidgetTester tester) async {
  final empty = find.byTooltip('รูปภาพ');
  if (empty.evaluate().isNotEmpty) {
    await tester.ensureVisible(empty.first);
    await tester.pumpAndSettle();
    await tester.tap(empty.first);
  } else {
    await tester.ensureVisible(find.text('จัดการรูป').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('จัดการรูป').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เพิ่มรูป'));
  }
  await tester.pumpAndSettle();
}

/// Back out of the composer and answer บันทึกร่าง — Save Draft's only door
/// now that the bar no longer carries it.
Future<void> _saveDraft(WidgetTester tester) async {
  await tester.tap(find.byTooltip('ปิด'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('บันทึกร่าง'));
}

void main() {
  testWidgets(
      'an uncertain upload from import is retried plainly at Save/Share, '
      'not reconciled against a gallery', (tester) async {
    // Unattached media has no gallery to reconcile an ambiguous failure
    // against the way a trip's own did, so the only recovery left is a plain
    // retry — this is the behaviour change from the old gallery-picker flow.
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg')
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        const FakeReply(500, {'message': 'unknown upload result'})
      ],
      'POST /media': [FakeReply(201, _image(_b, 'https://example.com/b.jpg'))],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'วันหยุด';
    await _confirmPlace(tester);
    // The import uploaded both through the old assistant route, and the
    // second answered 500 — it is still visible locally either way.
    expect(adapter.paths.where((p) => p == 'POST /trips/trip-new/media'),
        hasLength(2));
    expect(adapter.paths, isNot(contains('PUT /trips/posts/trip-new')));
    await _tapNext(tester);
    // One more real round trip than most saves (the retry upload ahead of
    // the save itself), so `_tapNext`'s own bounded wait is not quite enough.
    for (var i = 0;
        i < 20 && !adapter.paths.contains('PUT /trips/posts/trip-new');
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(find.text('home'), findsOneWidget);
    // Save retried the one that never finished — through the bare endpoint,
    // since that is the only one `_uploadPhoto` ever uses now.
    expect(adapter.paths.where((p) => p == 'POST /media'), hasLength(1));
    final body = adapter.requests.firstWhere((r) => r.method == 'PUT').data;
    expect(body['contents'][0]['mediaIds'], [_a, _b]);
  });

  testWidgets('the assistant drafts the post out of the uploaded photos',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'สองวันช้า ๆ ในเชียงใหม่',
          'contents': [
            {
              'content': 'เช้าวันแรกเดินขึ้นไปดูเจดีย์เก่า',
              'opensAt': '09:00',
              'closesAt': '20:00',
              'tripHack': 'ไปช่วงเช้า',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'วัดเจดีย์หลวง',
                'placeId': 'ChIJ-wat',
                'latitude': 18.787,
                'longitude': 98.9867,
              },
            },
            {
              'content': 'ตอนเย็นแวะร้านเล็ก ๆ ริมทาง',
              'mediaIds': [_b],
              'location': {'status': 'none'},
            },
          ],
          'locationOptions': [
            {
              'sectionIndex': 0,
              'confidence': 'high',
              'options': [
                {
                  'name': 'วัดเจดีย์หลวง',
                  'placeId': 'ChIJ-wat',
                  'category': 'attraction',
                  'latitude': 18.787,
                  'longitude': 98.9867,
                  'rating': 4.6,
                }
              ],
            },
            {'sectionIndex': 1, 'confidence': 'low', 'options': []},
          ],
          'warnings': ['รูปที่สองมืดเกินกว่าจะอธิบายได้'],
        })
      ],
    });

    // Located on purpose: the point is that a library photo withholds the
    // position even when the app knows exactly where the traveller is.
    await _pumpComposer(tester, adapter: adapter, extra: _located);
    await _tapImport(tester);
    await _settleImport(tester);

    // A spot per section, each holding the photo it was written about. Only
    // the current one is mounted, so the pagination row's own callback moves
    // between them instead of a `widgetList` over everything at once.
    expect(find.byType(TripSpotPagination), findsOneWidget);
    final onSelectPage = tester
        .widget<TripSpotPagination>(find.byType(TripSpotPagination))
        .onSelect;

    final firstBlock = tester.widget<PostBlock>(find.byType(PostBlock));
    final firstItem = firstBlock.items!.first;
    expect(firstItem.details.opensAt, const TimeOfDay(hour: 9, minute: 0));
    expect(firstItem.details.closesAt, const TimeOfDay(hour: 20, minute: 0));
    expect(firstItem.details.tripHack, 'ไปช่วงเช้า');
    expect(firstItem.bodyController.text, 'เช้าวันแรกเดินขึ้นไปดูเจดีย์เก่า');
    expect(firstBlock.imagePaths, ['assets/images/puntok_osaka.jpg']);

    // Its warnings have to be on screen, and its place stays unconfirmed.
    expect(find.text('• รูปที่สองมืดเกินกว่าจะอธิบายได้'), findsOneWidget);
    expect(find.text('วัดเจดีย์หลวง'), findsOneWidget);
    expect(find.text('ผู้ช่วยแนะนำ ยังไม่ยืนยัน'), findsOneWidget);

    onSelectPage(1);
    await tester.pumpAndSettle();
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        ['assets/images/puntok_london.jpg']);

    // The photos went up in order, with the key that makes a replay free.
    final body = adapter.bodyOf('POST /trips/trip-new/contents/generate')!;
    expect(body['photos'], [
      {'mediaId': _a},
      {'mediaId': _b},
    ]);
    expect(body['language'], 'th');
    // Nothing was pinned by hand, so the assistant gets no name it may write.
    expect(body.containsKey('locationName'), isFalse);
    // These came out of the library. They could be last year's, from a city
    // the traveller is nowhere near, so where they are now says nothing about
    // them and must not steer the suggestions.
    expect(body.containsKey('currentLocation'), isFalse);
    final request = adapter.requests
        .lastWhere((r) => r.path == '/trips/trip-new/contents/generate');
    expect(request.headers['Idempotency-Key'], isNotEmpty);
  });

  testWidgets(
      'photos taken at the same time and place merge into one spot even '
      'though the assistant answered with a section each', (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _LocatedPhoto('assets/images/puntok_osaka.jpg'),
      _LocatedPhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'ตลาดน้ำ',
          // The model still answers one section per photo — the same shape
          // as any other call — but both carry the exact same moment and
          // coordinates, which is what should pull them back together.
          'contents': [
            {
              'content': 'ซุ้มผลไม้ตรงทางเข้า',
              'tripHack': 'ไปตอนเช้าคนน้อย',
              'mediaIds': [_a],
              'location': {'status': 'none'},
            },
            {
              'content': 'พายเรือขายก๋วยเตี๋ยวอยู่ริมคลอง',
              'mediaIds': [_b],
              'location': {'status': 'none'},
            },
          ],
          'locationOptions': [],
          'warnings': [],
        })
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // One spot, not two — no pagination row to switch between a second one.
    expect(find.byType(TripSpotPagination), findsNothing);
    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.imagePaths, [
      'assets/images/puntok_osaka.jpg',
      'assets/images/puntok_london.jpg',
    ]);
    // The earlier-sent photo's own section lends the spot its words.
    expect(block.items!.first.bodyController.text, 'ซุ้มผลไม้ตรงทางเข้า');
    expect(block.items!.first.details.tripHack, 'ไปตอนเช้าคนน้อย');
  });

  testWidgets(
      'photos with no EXIF at all still merge when the assistant names the '
      'same place for both', (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'มนต์นมสด',
          // Neither photo carries EXIF — nothing for the client's own time
          // and distance check to go on — but the model named the exact same
          // real place for both, which is its own kind of evidence.
          'contents': [
            {
              'content': 'เริ่มต้นที่ร้านขนมหวานเจ้าดังย่านเสาชิงช้า',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'มนต์นมสด สาขา หน้าศาลาว่าการ กทม.',
                'placeId': 'place-montnomsod',
              },
            },
            {
              'content': 'อีกจานเป็นขนมปังปิ้งหน้าเยิ้ม ๆ',
              'mediaIds': [_b],
              'location': {
                'status': 'suggested',
                'name': 'มนต์นมสด สาขา หน้าศาลาว่าการ กทม.',
                'placeId': 'place-montnomsod',
              },
            },
          ],
          'locationOptions': [],
          'warnings': [],
        })
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // One spot, not two — no pagination row to switch between a second one.
    expect(find.byType(TripSpotPagination), findsNothing);
    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.imagePaths, [
      'assets/images/puntok_osaka.jpg',
      'assets/images/puntok_london.jpg',
    ]);
    expect(block.items!.first.bodyController.text,
        'เริ่มต้นที่ร้านขนมหวานเจ้าดังย่านเสาชิงช้า');
  });

  testWidgets('library photos with no EXIF GPS fall back to the account fix',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {
          'location': {
            'id': 'place-1',
            'name': 'สนามหลวง',
            'address': 'สนามหลวง กรุงเทพมหานคร 10200',
            'lat': 13.7563,
            'lng': 100.493,
          },
        }),
      ],
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'เที่ยวไปเรื่อย',
          'contents': [
            {
              'content': 'สวยมาก',
              'mediaIds': [_a],
              'location': {'status': 'none'},
            },
          ],
        }),
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
    );
    // The account fix seeds the identity card too — irrelevant here, and left
    // unstubbed on purpose: a failed lookup must not stop the draft below.
    await _tapImport(tester);
    await _settleImport(tester);

    final body = adapter.bodyOf('POST /trips/trip-new/contents/generate')!;
    expect(body['currentLocation'], {'lat': 13.7563, 'lng': 100.493});
  });

  testWidgets(
      "the suggested place's contact info fills the spot's own chip and "
      'shows in its picker sheet', (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'ชามเดียวที่อยากซ้ำ',
          'contents': [
            {
              'content': 'ชามนี้สีจัดมาก',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'นายอ้วนเย็นตาโฟเสาชิงช้า',
                'placeId': 'ChIJ-yentafo',
              },
            },
          ],
          'locationOptions': [
            {
              'sectionIndex': 0,
              'confidence': 'high',
              'source': 'confirmedPlace',
              'options': [
                {
                  'name': 'นายอ้วนเย็นตาโฟเสาชิงช้า',
                  'placeId': 'ChIJ-yentafo',
                },
              ],
              'contactInfo': {
                'phoneNumber': '+66 94 691 4253',
                'website': 'http://www.naiuanyentafo.com/',
              },
            },
          ],
          'currentArea': null,
        }),
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // Pre-filled onto the spot itself, same as opensAt/closesAt already were —
    // visible without ever opening the location picker. Each half gets its
    // own line in the detail row now, not one joined string.
    expect(find.text('+66 94 691 4253'), findsOneWidget);
    expect(find.text('http://www.naiuanyentafo.com/'), findsOneWidget);

    tester.widget<PostBlock>(find.byType(PostBlock)).onPickPlace();
    await tester.pumpAndSettle();

    expect(find.text('ข้อมูลติดต่อที่แนบมากับคำแนะนำ'), findsOneWidget);
    expect(find.text('+66 94 691 4253\nhttp://www.naiuanyentafo.com/'),
        findsOneWidget);
  });

  testWidgets(
      'the draft\'s own area lands on the identity card, next to its place',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'เกาเหลาชามนี้ที่อยากถ่ายก่อนกิน',
          'area': 'ลาดพร้าว กรุงเทพ',
          'contents': [
            {
              'content': 'ชามนี้สีจัดมาก',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'นายอ้วนเย็นตาโฟเสาชิงช้า',
                'placeId': 'ChIJ-yentafo',
              },
            },
          ],
          'locationOptions': [
            {'sectionIndex': 0, 'confidence': 'high', 'options': []},
          ],
          'currentArea': null,
        }),
        const FakeReply(200, {
          'title': 'บ่ายนี้ไปทะเล',
          'area': 'หัวหิน ประจวบคีรีขันธ์',
          'contents': [
            {
              'content': 'ลมทะเลดีมาก',
              'mediaIds': [_b],
              'location': {
                'status': 'suggested',
                'name': 'หาดหัวหิน',
                'placeId': 'ChIJ-huahin',
              },
            },
          ],
          'locationOptions': [
            {'sectionIndex': 0, 'confidence': 'high', 'options': []},
          ],
          'currentArea': null,
        }),
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    // `_pumpComposer` stubs `GET /places/search` for the destination-picker
    // path it always needs; this replaces it with the draft's own `area`
    // label getting resolved through the same endpoint.
    adapter.replies['GET /places/search'] = [
      const FakeReply(200, [
        {
          'id': 'place-ladprao',
          'name': 'ลาดพร้าว',
          'address': 'ลาดพร้าว, กรุงเทพมหานคร 10230, ประเทศไทย',
        },
      ]),
      const FakeReply(200, [
        {
          'id': 'place-huahin',
          'name': 'หัวหิน',
          'address': 'หัวหิน, ประจวบคีรีขันธ์ 77110, ประเทศไทย',
        },
      ]),
    ];
    await _tapImport(tester);
    await _settleImport(tester);

    // The pin below the title reads the searched place — name and locality —
    // not the model's own bare `area` label, and not a guess at where the
    // traveller is standing.
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('ลาดพร้าว · กรุงเทพมหานคร')),
        findsOneWidget);
    expect(adapter.bodyOf('POST /trips/trip-new/contents/generate'), isNotNull);
    expect(
        adapter.requests
            .where((r) => r.path == '/places/search')
            .first
            .queryParameters['q'],
        'ลาดพร้าว กรุงเทพ');

    // Running it again — nothing has been confirmed yet, so the newer
    // suggestion replaces the old one instead of being silently dropped.
    await _tapImport(tester);
    await _settleImport(tester);

    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('ลาดพร้าว · กรุงเทพมหานคร')),
        findsNothing);
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('หัวหิน · ประจวบคีรีขันธ์')),
        findsOneWidget);
  });

  testWidgets(
      'a place picked as a hint before generating still yields to the '
      "draft's own area", (tester) async {
    const hintId = 'c541e08c-32c4-417d-bba8-a2373e48a696';
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({
      'GET /places/suggest': [
        const FakeReply(200, [
          {
            'id': hintId,
            'name': 'สนามหลวง',
            'latitude': 13.75,
            'longitude': 100.49,
          },
        ])
      ],
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'ชามเดียวที่อยากซ้ำ',
          'area': 'ลาดพร้าว กรุงเทพ',
          'contents': [
            {
              'content': 'ชามนี้สีจัดมาก',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'นายอ้วนเย็นตาโฟเสาชิงช้า',
                'placeId': 'ChIJ-yentafo',
              },
            },
          ],
          'locationOptions': [
            {'sectionIndex': 0, 'confidence': 'high', 'options': []},
          ],
          'currentArea': null,
        }),
      ],
    });
    await _pumpComposer(tester, adapter: adapter, extra: _located);
    // `GET /places/search` is stubbed after the pump, same as `_pumpComposer`
    // itself does for its own default — this is the draft's `area`, resolved.
    adapter.replies['GET /places/search'] = [
      const FakeReply(200, [
        {
          'id': 'place-ladprao',
          'name': 'ลาดพร้าว',
          'address': 'ลาดพร้าว กรุงเทพมหานคร 10230',
        },
      ]),
    ];
    await tester.tap(_aiButton);
    await tester.pumpAndSettle();
    // The location prompt only shows up once a photo exists — picking the
    // hint is done after, not before.
    await tester.tap(find.text('เพิ่มรูป').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Location'));
    await _settleNearby(tester);
    await tester.tap(find.text('สนามหลวง').last);
    await tester.pumpAndSettle();

    await _settleImport(tester);

    final request = adapter.requests
        .lastWhere((r) => r.path == '/trips/trip-new/contents/generate');
    expect(request.data['selectedPlaceId'], hintId);
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard), matching: find.text('สนามหลวง')),
        findsNothing);
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('ลาดพร้าว · กรุงเทพมหานคร')),
        findsOneWidget);
  });

  testWidgets('selected nearby UUID survives 409 retry without another lookup',
      (tester) async {
    const selectedId = 'c541e08c-32c4-417d-bba8-a2373e48a696';
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({
      'GET /places/suggest': [
        const FakeReply(200, [
          {
            'id': selectedId,
            'name': 'สนามหลวง',
            'latitude': 13.75,
            'longitude': 100.49
          },
        ])
      ],
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg'))
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(409, {'message': 'still running'}),
        const FakeReply(200, {
          'title': 'สนามหลวง',
          'contents': [
            {
              'content': 'เดินเล่น',
              'mediaIds': [_a],
              'location': {
                'status': 'suggested',
                'name': 'สนามหลวง',
                'placeId': 'ChIJ-selected'
              }
            }
          ],
          'locationOptions': [
            {
              'sectionIndex': 0,
              'source': 'confirmedPlace',
              'confidence': 'high',
              'options': [
                {'name': 'สนามหลวง', 'placeId': 'ChIJ-selected'}
              ]
            }
          ],
          'currentArea': null,
        }),
      ],
    });
    await _pumpComposer(tester, adapter: adapter, extra: _located);
    await tester.tap(_aiButton);
    await tester.pumpAndSettle();
    // The location prompt only shows up once a photo exists.
    await tester.tap(find.text('เพิ่มรูป').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Location'));
    await _settleNearby(tester);
    await tester.tap(find.text('สนามหลวง').last);
    await tester.pumpAndSettle();
    // Opening again uses the cached list, without selecting a different row.
    await tester.tap(find.text('สนามหลวง').last);
    await _settleNearby(tester);
    await tester.tap(find.text('สนามหลวง').last);
    await tester.pumpAndSettle();
    await _settleImport(tester);
    await _settleImport(tester);
    final requests = adapter.requests
        .where((r) => r.path.endsWith('/contents/generate'))
        .toList();
    expect(requests, hasLength(2));
    expect(requests[0].data['selectedPlaceId'], selectedId);
    expect(requests[1].data, requests[0].data);
    expect(requests[1].headers['Idempotency-Key'],
        requests[0].headers['Idempotency-Key']);
    expect(requests[0].data.containsKey('currentLocation'), isFalse);
    expect(requests[0].data.containsKey('locationName'), isFalse);
    expect(adapter.paths.where((p) => p.startsWith('GET /places/suggest')),
        hasLength(1));
    // The place picked before the assistant ran was the traveller's own
    // answer: the spot takes it as pinned, not as a suggestion to confirm
    // a second time.
    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.items!.first.place?.id, selectedId);
    expect(block.items!.first.location, isNull);
    expect(find.text('ยืนยันสถานที่'), findsNothing);
    expect(adapter.paths.where((p) => p.startsWith('GET /places/suggest')),
        hasLength(1));
    expect(adapter.paths.any((p) => p.contains('/details')), isFalse);
  });

  testWidgets('สร้างโพสเลย with no place asks to add a location first',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('สร้างโพสเลย'));
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มสถานที่ก่อนไหม?'), findsOneWidget);

    // Tapping outside stays on the page and sends nothing.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มสถานที่ก่อนไหม?'), findsNothing);
    expect(find.text('สร้างโพสเลย'), findsOneWidget);
    expect(adapter.paths.where((p) => p.contains('/contents/generate')),
        isEmpty);

    // เพิ่มสถานที่ opens the place picker.
    await tester.tap(find.text('สร้างโพสเลย'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เพิ่มสถานที่'));
    await tester.pumpAndSettle();
    expect(find.text('ค้นหาสถานที่'), findsOneWidget);
  });

  testWidgets('manual retry freezes the body and a new import gets a new key',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg'))
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(500, {'message': 'temporary failure'}),
        const FakeReply(200, {
          'contents': [
            {
              'content': 'ร่างสำเร็จ',
              'mediaIds': [_a]
            }
          ]
        }),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('สร้างโพสเลย'));
    await tester.pumpAndSettle();
    if (find.text('ข้ามไปก่อน').evaluate().isNotEmpty) {
      await tester.tap(find.text('ข้ามไปก่อน'));
    }
    for (var i = 0;
        i < 60 && find.text('ลองอีกครั้ง').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    expect(find.text('ลองอีกครั้ง'), findsOneWidget);
    expect(adapter.requests.where((r) => r.path.endsWith('/contents/generate')),
        hasLength(1));
    await tester.tap(find.text('ลองอีกครั้ง'));
    await _settleImport(tester);
    var requests = adapter.requests
        .where((r) => r.path.endsWith('/contents/generate'))
        .toList();
    expect(requests, hasLength(2));
    expect(requests[1].data, requests[0].data);
    expect(requests[1].headers['Idempotency-Key'],
        requests[0].headers['Idempotency-Key']);
    expect(adapter.paths.where((p) => p == 'POST /trips/trip-new/media'),
        hasLength(1));
    await _tapImport(tester);
    await _settleImport(tester);
    requests = adapter.requests
        .where((r) => r.path.endsWith('/contents/generate'))
        .toList();
    expect(requests, hasLength(3));
    expect(requests.last.headers['Idempotency-Key'],
        isNot(requests.first.headers['Idempotency-Key']));
    expect(requests.last.data.containsKey('selectedPlaceId'), isFalse);
  });

  testWidgets('a photo taken now sends where the traveller is standing',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    final picker = _TripPicker(Future.value([]),
        shot: _UnreadablePhoto('assets/images/puntok_osaka.jpg'));
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'ร่างจากรูป',
          'contents': [
            {
              'content': 'เดินเล่นตอนเย็น',
              'mediaIds': [_a]
            },
          ],
          'locationOptions': [],
          'warnings': [],
        })
      ],
    });

    await _pumpComposer(tester, adapter: adapter, extra: _located);
    await _tapImport(tester, camera: true);
    await _settleImport(tester);

    expect(picker.lastSource, ImageSource.camera);
    // Taken just now, so where the traveller is standing is also where the
    // photo is of — the one case worth telling the assistant about.
    final body = adapter.bodyOf('POST /trips/trip-new/contents/generate')!;
    expect(body['currentLocation'], isA<Map<String, dynamic>>());
    expect((body['currentLocation'] as Map)['lat'], isA<num>());
    expect((body['currentLocation'] as Map)['lng'], isA<num>());
  });

  testWidgets('a place the traveller pinned is the one name the assistant gets',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(
        Future.value([_UnreadablePhoto('assets/images/puntok_osaka.jpg')]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg'))
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'เชียงใหม่',
          'contents': [
            {
              'content': 'เดินเล่นในเมืองเก่า',
              'mediaIds': [_a],
              'location': {'status': 'none'},
            }
          ],
          'locationOptions': [],
          'warnings': [],
        })
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _confirmPlace(tester);
    await _tapImport(tester);
    await _settleImport(tester);

    expect(
        adapter
            .bodyOf('POST /trips/trip-new/contents/generate')!['locationName'],
        'เชียงใหม่');
  });

  testWidgets('a photo the assistant skipped still gets its own card',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'เชียงใหม่',
          'contents': [
            {
              'content': 'แดดเช้าตกลงมาบนอิฐเก่าพอดี',
              'mediaIds': [_a],
              'location': {'status': 'none'},
            },
            {
              'content': '',
              'mediaIds': [_b],
              'location': {'status': 'none'},
            },
          ],
          'locationOptions': [],
          'warnings': ['2 photos have no caption yet'],
        })
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // One card per photo, in the order they were sent, the wordless one kept
    // for the traveller to fill in rather than folded into its neighbour.
    // Only the current spot is mounted, so the pagination callback — not a
    // `widgetList` over everything — moves between them.
    final onSelectPage = tester
        .widget<TripSpotPagination>(find.byType(TripSpotPagination))
        .onSelect;
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        ['assets/images/puntok_osaka.jpg']);

    onSelectPage(1);
    await tester.pumpAndSettle();
    final secondBlock = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(secondBlock.imagePaths, ['assets/images/puntok_london.jpg']);
    expect(secondBlock.items!.first.bodyController.text, isEmpty);
    expect(find.text('• 2 photos have no caption yet'), findsOneWidget);
  });

  testWidgets('a draft the assistant cannot write falls back to grouping',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(503, {'message': 'assistant is off'})
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // No draft, but the photos are still laid out and the traveller is told.
    expect(find.byType(PostBlock), findsOneWidget);
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        hasLength(2));
    expect(find.textContaining('ผู้ช่วยเขียนโพสต์ยังไม่เปิดใช้งาน'),
        findsOneWidget);
  });

  testWidgets(
      'tapping a photo in a content item with more than one opens it '
      'full screen, not the pencil\'s manage sheet', (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(503, {'message': 'assistant is off'})
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // No evidence against being one spot, so both land in one item's photo
    // cluster — two tiles side by side, each its own tap target.
    final photos = find.descendant(
        of: find.byType(PostBlock), matching: find.byType(CoverImage));
    expect(photos, findsNWidgets(2));

    await tester.tap(photos.first);
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('tapping a content item\'s single photo opens it full screen too',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(
        Future.value([_UnreadablePhoto('assets/images/puntok_osaka.jpg')]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(503, {'message': 'assistant is off'})
      ],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    final photo = find.descendant(
        of: find.byType(PostBlock), matching: find.byType(CoverImage));
    expect(photo, findsOneWidget);

    await tester.tap(photo);
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    // A single photo carries no "1 / N" counter — nothing to page between.
    expect(find.textContaining(' / '), findsNothing);
  });

  testWidgets('only a tap turns the assistant\'s place into a confirmed one',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(
        Future.value([_UnreadablePhoto('assets/images/puntok_osaka.jpg')]));
    addTearDown(() => ImagePickerPlatform.instance = previous);

    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg'))
      ],
      'POST /trips/trip-new/contents/generate': [
        const FakeReply(200, {
          'title': 'เชียงใหม่',
          'contents': [
            {
              'content': 'เดินเล่นในเมืองเก่า',
              'mediaIds': [_a],
              'location': {'status': 'suggested', 'name': 'วัดเจดีย์หลวง'},
            }
          ],
          'locationOptions': [
            {
              'sectionIndex': 0,
              'confidence': 'high',
              'options': [
                {
                  'name': 'วัดเจดีย์หลวง',
                  'placeId': 'ChIJ-wat',
                  'latitude': 18.787,
                  'longitude': 98.9867,
                }
              ],
            }
          ],
          'warnings': [],
        })
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });

    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);

    // The sheet leads with what the assistant suggested.
    await tester.tap(find.text('วัดเจดีย์หลวง'));
    await tester.pumpAndSettle();
    expect(find.text('สถานที่ที่ผู้ช่วยแนะนำ'), findsOneWidget);
    await tester.tap(find.text('วัดเจดีย์หลวง').last);
    await tester.pumpAndSettle();

    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    // Confirmed only because a person tapped it, and it carries the id and
    // coordinates the suggestion came with.
    expect(
        adapter.bodyOf('PUT /trips/posts/trip-new')!['contents'][0]['location'],
        {
          'status': 'confirmed',
          'name': 'วัดเจดีย์หลวง',
          'placeId': 'ChIJ-wat',
          'latitude': 18.787,
          'longitude': 98.9867,
        });
  });

  testWidgets('save retry after a failed first attempt reuses the same key',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [
        const FakeReply(500, {'message': 'unknown create result'}),
        FakeReply(201, createdTripJson())
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())]
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    // The spot's own heading — not its story — is what the title falls back
    // to now; changing it is what should move the *second* publish's title.
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'แก้ข้อความ';
    await tester.pumpAndSettle();
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);
    final creates = adapter.requests
        .where((r) => r.method == 'POST' && r.path == '/trips/posts')
        .toList();
    expect(creates, hasLength(2));
    // Replaying the same key after a dropped request is what keeps a retry
    // from minting a second post — the data itself is free to differ, since
    // there is no separate provisional-create step anymore to hold it still:
    // whatever the traveller edited between attempts goes up on the retry.
    expect(creates[0].headers['Idempotency-Key'],
        creates[1].headers['Idempotency-Key']);
    expect(creates[1].data['title'], 'แก้ข้อความ');
  });

  testWidgets(
      'photo-only content publishes using its own location as title and destination',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(
        Future.value([_UnreadablePhoto('assets/images/puntok_osaka.jpg')]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({
      'POST /trips': [FakeReply(201, createdTripJson())],
      'POST /trips/trip-new/media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg'))
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await _settleImport(tester);
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(find.text('home'), findsOneWidget);
    // The import created the draft before there was anything to name it with,
    // so the trip carries provisional fields until publish sends the real ones.
    expect(adapter.bodyOf('POST /trips'), {
      'type': 'content',
      'title': 'ร่างจากรูป',
      'destination': 'ยังไม่ระบุ'
    });
    final patched = adapter.bodyOf('PUT /trips/posts/trip-new')!;
    // Post Title and Post Location were never typed — both are optional, and
    // publishing never stops to ask for them. Each resolves from the one
    // thing the photo-only post actually has: its confirmed location.
    expect(patched['title'], 'เชียงใหม่');
    expect(patched['destination'], 'เชียงใหม่');
    expect(
        adapter.requests
            .firstWhere((r) => r.method == 'POST' && r.path == '/trips')
            .headers['Idempotency-Key'],
        isNotEmpty);
    expect(patched['contents'], [
      {
        'content': '',
        'mediaIds': [_a],
        'location': {'status': 'confirmed', 'name': 'เชียงใหม่'}
      }
    ]);
    // No cover was chosen, so the post leads with the one picture it has
    // rather than going out with a blank where the image belongs.
    expect(patched['coverMediaId'], _a);
  });

  testWidgets('a post with no pictures publishes without a cover',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'ทริปของฉัน';
    tester
        .widget<PostBlock>(find.byType(PostBlock))
        .items!
        .first
        .bodyController
        .text = 'เล่าเฉย ๆ ไม่มีรูป';
    await tester.pumpAndSettle();
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    // There is nothing to lead with, and a cover is not worth inventing.
    expect(adapter.paths, isNot(contains('PUT /trips/trip-new/cover')));
    expect(adapter.paths, contains('PUT /trips/posts/trip-new'));
  });

  testWidgets(
      'owner edit preserves media order and only confirms suggestion on tap',
      (tester) async {
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())]
    });
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'contents': [
        {
          'content': '',
          'mediaIds': [_a, _b],
          'images': [
            _image(_a, 'assets/images/puntok_osaka.jpg'),
            _image(_b, 'assets/images/puntok_london.jpg')
          ],
          'location': {'status': 'suggested', 'name': 'ร้านที่แนะนำ'},
          'photoMetadata': [
            {'mediaId': _a, 'takenAt': '2026-09-01T10:00:00+07:00'}
          ]
        },
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    expect(find.text('ร้านที่แนะนำ'), findsOneWidget);
    expect(find.text('ผู้ช่วยแนะนำ ยังไม่ยืนยัน'), findsOneWidget);
    tester
        .widget<PostBlock>(find.byType(PostBlock))
        .onConfirmLocationInItem!(0);
    await tester.pumpAndSettle();
    tester.widget<PostBlock>(find.byType(PostBlock)).onDropBeforeImage!(
        (0, 1), 0);
    await tester.pumpAndSettle();
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);
    // Nothing is re-uploaded, and the trip had no cover of its own, so it is
    // led by the picture that now reads first — folded straight into the one
    // save, not a separate cover call. Two round trips: the content sync,
    // then the share screen's own read-back and its own save.
    expect(adapter.paths.where((p) => p != 'GET /trips/mine'), [
      'PUT /trips/posts/trip-new',
      'GET /trips/trip-new',
      'PUT /trips/posts/trip-new',
    ]);
    final firstSave = adapter.bodyOf('PUT /trips/posts/trip-new')!;
    expect(firstSave['coverMediaId'], _b);
    final section = (firstSave['contents'] as List).single;
    expect(section['mediaIds'], [_b, _a]);
    expect(
        section['location'], {'status': 'confirmed', 'name': 'ร้านที่แนะนำ'});
    expect(section['photoMetadata'], [
      {'mediaId': _a, 'takenAt': '2026-09-01T10:00:00+07:00'}
    ]);
    expect(section.containsKey('images'), isFalse);
  });

  testWidgets('a post held by the content check reopens on its real audience',
      (tester) async {
    // Refused, so the server forced it private — but Public is what was
    // picked, and it waits in moderation.requestedVisibility.
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())]
    });
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'visibility': 'private',
      'publishedAt': '2026-11-12T00:00:00.000Z',
      'moderation': {
        'status': 'REJECTED',
        'reasonCode': 'UNSAFE_CONTENT',
        'requestedVisibility': 'public',
        'canAppeal': true,
      },
      'contents': [
        {
          'content': '',
          'mediaIds': [_a],
          'images': [_image(_a, 'assets/images/puntok_osaka.jpg')],
          'location': {'status': 'confirmed', 'name': 'ร้านเดิม'},
        },
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);

    await _tapNext(tester);
    // The draft save at Next carries the pick, not the forced private — the
    // composer no longer shows the audience itself, so this is read back off
    // the request rather than off a "Public" chip.
    expect(
        adapter.bodyOf('PUT /trips/posts/trip-new')!['visibility'], 'public');
  });

  testWidgets('sharing an edited post closes the composer, no Done screen',
      (tester) async {
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())]
    });
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'contents': [
        {
          'content': '',
          'mediaIds': [_a],
          'images': [_image(_a, 'assets/images/puntok_osaka.jpg')],
          'location': {'status': 'confirmed', 'name': 'ร้านเดิม'},
        },
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    // The post's own content is already in the composer.
    expect(find.text('ร้านเดิม'), findsOneWidget);

    await _tapNext(tester);
    expect(find.byType(PostShareSettingsScreen), findsOneWidget);
    await _tapShare(tester);
    for (var i = 0; i < 100 && find.text('home').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();

    expect(find.byType(PostDoneScreen), findsNothing);
    expect(find.byType(CreatePostScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('removing the cover frees its media and drops it from contents',
      (tester) async {
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
      'DELETE /trips/trip-new/media/$_a': [const FakeReply(204, null)]
    });
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'coverImage': _image(_a, 'assets/images/puntok_osaka.jpg'),
      'contents': [
        {
          'content': '',
          'mediaIds': [_a, _b],
          'images': [
            _image(_a, 'assets/images/puntok_osaka.jpg'),
            _image(_b, 'assets/images/puntok_london.jpg')
          ],
          // A location is required before Next proceeds at all; set directly
          // on the fixture to keep this a test of cover/media dereferencing.
          'location': {'status': 'confirmed', 'name': 'เชียงใหม่'},
        },
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    tester.widget<PostBlock>(find.byType(PostBlock)).onRemoveImage!(0);
    // The cleanup delete is fire-and-forget off the removal itself, not
    // something Next/Share trigger — it has already gone out by here.
    await tester.pumpAndSettle();
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(adapter.paths.where((p) => p != 'GET /trips/mine'), [
      'DELETE /trips/trip-new/media/$_a',
      'PUT /trips/posts/trip-new',
      'GET /trips/trip-new',
      'PUT /trips/posts/trip-new',
    ]);
    final firstWrite = adapter.requests.firstWhere(
        (r) => r.path == '/trips/posts/trip-new' && r.method == 'PUT');
    expect(firstWrite.data['contents'][0]['mediaIds'], [_b]);
  });

  testWidgets('a header cover survives reopening and saving again',
      (tester) async {
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    // The cover was picked from the header, so it sits in no section.
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'coverImage': _image(_b, 'assets/images/puntok_london.jpg'),
      'contents': [
        {
          'content': 'วัดอรุณ',
          'mediaIds': [_a],
          'images': [_image(_a, 'assets/images/puntok_osaka.jpg')],
          'location': {'status': 'confirmed', 'name': 'เชียงใหม่'},
        },
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    await _saveDraft(tester);
    await tester.pumpAndSettle();

    final body = adapter.bodyOf('PUT /trips/posts/trip-new')!;
    expect(body['coverMediaId'], _b);
    // Already the post's own picture — nothing to upload again.
    expect(adapter.paths.where((p) => p == 'POST /media'), isEmpty);
  });

  testWidgets('unavailable reference blocks publish until explicitly removed',
      (tester) async {
    final adapter = FakeAdapter({});
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'contents': [
        {
          'content': '',
          'mediaIds': [_a],
          'images': [
            {'mediaId': _a, 'unavailable': true}
          ],
          // A location is required before Next proceeds at all; set directly
          // on the fixture so this stays a test of the unavailable-reference
          // guard, not an incidental one of the location requirement.
          'location': {'status': 'confirmed', 'name': 'เชียงใหม่'},
        }
      ]
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    await _tapNext(tester);
    expect(find.textContaining('มีรูปที่ไม่พร้อมใช้งาน'), findsOneWidget);
    // Nothing was written: the link step only reads the plan list.
    expect(adapter.paths.where((p) => p != 'GET /trips/mine'), isEmpty);
  });

  testWidgets(
      'trip photos append without overwriting text, move, and remain optional',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
      _UnreadablePhoto('assets/images/puntok_london.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    await _pumpComposer(tester);
    await tester.enterText(_bodyField().first, 'ข้อความเดิม');
    await _tapImport(tester);
    await _settleImport(tester);

    // Import appended a second spot for the photos without touching the
    // first spot's text, and the screen stayed on the first spot.
    final firstBlock = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(firstBlock.bodyController.text, 'ข้อความเดิม');
    expect(firstBlock.imagePaths, isEmpty);
    // Captured now, while this instance is the current spot (index 0) —
    // the closures stay bound to that index no matter which page is on
    // screen when they are actually called.
    final dropImage = firstBlock.onDropImage!;
    final dropBeforeImage = firstBlock.onDropBeforeImage!;
    // Driving the page switch straight through the pagination row's own
    // callback — the same thing a tap on a dot would do — sidesteps any
    // flakiness from hit-testing coordinates while a route transition's
    // IgnorePointer is still settling from `_settleImport`'s page pop.
    final onSelectPage = tester
        .widget<TripSpotPagination>(find.byType(TripSpotPagination))
        .onSelect;

    onSelectPage(1);
    await tester.pumpAndSettle();
    final secondBlock = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(secondBlock.imagePaths, hasLength(2));
    expect(secondBlock.bodyController.text, isEmpty);
    expect(secondBlock.place, isNull);

    onSelectPage(0);
    await tester.pumpAndSettle();

    dropImage((1, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        ['assets/images/puntok_osaka.jpg']);

    dropBeforeImage((1, 0), 0);
    await tester.pumpAndSettle();
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        ['assets/images/puntok_london.jpg', 'assets/images/puntok_osaka.jpg']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo setup previews images without changing the draft',
      (tester) async {
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _UnreadablePhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previous);
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);
    await _tapImport(tester);
    await tester.pumpAndSettle();
    expect(find.text('Add Location'), findsOneWidget);
    expect(adapter.paths, isNot(contains('POST /trips')));
    Opacity ctaOpacity() => tester.widget<Opacity>(find
        .ancestor(of: find.text('สร้างโพสเลย'), matching: find.byType(Opacity))
        .first);
    expect(ctaOpacity().opacity, 1);
    await tester.tap(find.byTooltip('ลบรูปที่ 1'));
    await tester.pumpAndSettle();
    // With the one photo gone, the bottom bar swaps the CTA out for the
    // "add a photo" action it would otherwise have had nothing to do.
    expect(find.text('สร้างโพสเลย'), findsNothing);
    expect(find.text('เพิ่มรูป').last, findsOneWidget);
    await tester.tap(find.byTooltip('ย้อนกลับ'));
    await tester.pumpAndSettle();
    expect(_aiButton, findsOneWidget);
    // The page is a full page now, not a sheet over the composer, so the
    // draft underneath was never reachable to assert on until it is the only
    // thing left on screen again — but that silence is exactly the point:
    // nothing about the picked-then-removed photo should have touched it.
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel ignores a late picker result and preserves writing',
      (tester) async {
    final pending = Completer<List<XFile>>();
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(pending.future);
    addTearDown(() => ImagePickerPlatform.instance = previous);
    await _pumpComposer(tester);
    await tester.enterText(find.byType(TextField).first, 'ยังอยู่');
    await _tapImport(tester);
    await tester.pump();
    expect(find.text('กำลังเลือกรูป…'), findsOneWidget);
    await tester.tap(find.byTooltip('ย้อนกลับ'));
    pending.complete([_UnreadablePhoto('late.jpg')]);
    await tester.pumpAndSettle();
    expect(find.text('ยังอยู่'), findsOneWidget);
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
  });

  testWidgets(
      'closing during import asks first, and a late pick changes nothing',
      (tester) async {
    final pending = Completer<List<XFile>>();
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(pending.future);
    addTearDown(() => ImagePickerPlatform.instance = previous);
    await _pumpComposer(tester);
    await tester.enterText(find.byType(TextField).first, 'ร่างที่ไม่ได้เก็บ');
    await _tapImport(tester);
    await tester.pump();
    await tester.tap(find.byTooltip('ย้อนกลับ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    // Something is written, so leaving asks first; tapping outside stays.
    expect(find.text('บันทึกฉบับร่าง?'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // The picker answers late; it must not land in the composer.
    pending.complete([_UnreadablePhoto('late.jpg')]);
    await tester.pumpAndSettle();

    expect(find.text('ร่างที่ไม่ได้เก็บ'), findsOneWidget);
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Save Draft is what keeps a draft for next time', (tester) async {
    await _pumpComposer(tester);
    await tester.enterText(find.byType(TextField).first, 'ร่างที่เก็บไว้');
    final router = GoRouter.of(tester.element(find.byType(CreatePostScreen)));

    await _saveDraft(tester);
    await tester.pumpAndSettle();

    router.go('/posts/create');
    await tester.pumpAndSettle();
    expect(find.text('ร่างที่เก็บไว้'), findsOneWidget);
  });

  testWidgets(
      'adding a photo to a spot touches no network until Share or Save Draft',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);

    await _tapSpotOption(tester, find.byTooltip('รูปภาพ'));
    await _pickFromLibrary(tester);
    await tester.pumpAndSettle();

    // The photo is on screen, but nothing has gone anywhere yet.
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths,
        isNotEmpty);
    expect(adapter.paths, isEmpty);
  });

  testWidgets(
      'backing out of an untouched composer asks nothing and sends nothing',
      (tester) async {
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);

    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();

    expect(find.text('บันทึกฉบับร่าง?'), findsNothing);
    expect(adapter.paths, isEmpty);
  });

  testWidgets('Save Draft syncs the draft to the server, the same as Share',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    tester
        .widget<PostBlock>(find.byType(PostBlock))
        .items!
        .first
        .bodyController
        .text = 'เล่าเฉย ๆ';
    await tester.pumpAndSettle();
    await _confirmPlace(tester);

    await _saveDraft(tester);
    // Bounded, not `pumpAndSettle`: syncing runs before the composer closes,
    // same as `_tapNext`.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();

    // One call does it all now — content, cover and identity together — so
    // the first-ever save is the create itself, not a create-then-patch pair.
    expect(adapter.paths.where((p) => p.contains('/trips')),
        ['POST /trips/posts']);
    // Synced and closed — landed back on the host app, not left open.
    expect(find.text('home'), findsOneWidget);
  });

  for (final denied in [false, true]) {
    testWidgets(
        denied
            ? 'picker permission failure retains draft'
            : 'empty selection retains draft', (tester) async {
      final pending = Completer<List<XFile>>();
      final previous = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _TripPicker(pending.future);
      addTearDown(() => ImagePickerPlatform.instance = previous);
      await _pumpComposer(tester);
      await tester.enterText(find.byType(TextField).first, 'ร่างเดิม');
      await _tapImport(tester);
      await tester.pump();
      if (denied) {
        pending.completeError(Exception('permission denied'));
      } else {
        pending.complete([]);
      }
      await tester.pumpAndSettle();
      // Nothing came back, so the page stays put rather than closing itself —
      // backing out by hand is what returns to the untouched draft.
      await tester.tap(find.byTooltip('ย้อนกลับ'));
      await tester.pumpAndSettle();
      expect(find.text('ร่างเดิม'), findsOneWidget);
      // Nothing is importing any more, so the toolbar's AI chip is back to
      // its own idle label rather than stuck showing a spinner.
      expect(_aiButton, findsOneWidget);
      expect(
          tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one cover is selected and uploaded media ID is saved',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'POST /media': [
        const FakeReply(201, {
          'mediaId': 'aaaaaaaa-0000-4000-8000-000000000001',
          'urls': {
            'large': 'https://example.com/one.jpg',
            'thumbnail': 'https://example.com/one.jpg'
          }
        }),
        const FakeReply(201, {
          'mediaId': 'bbbbbbbb-0000-4000-8000-000000000002',
          'urls': {
            'large': 'https://example.com/two.jpg',
            'thumbnail': 'https://example.com/two.jpg'
          }
        }),
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    for (var i = 0; i < 2; i++) {
      await _openPhotoAdder(tester);
      await _pickFromLibrary(tester);
      // Bounded, not `pumpAndSettle`: the eager upload behind the pick runs
      // through real async work (EXIF off an isolate, then the upload
      // itself), which needs `runAsync` to actually drain.
      for (var j = 0; j < 20; j++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
      }
      await tester.pumpAndSettle();
    }
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'ทริปของฉัน';
    expect(find.text('รูปหน้าปก'), findsNothing);
    // Two photos now render as a compact grid rather than full-width cards —
    // "จัดการรูป" opens the photo manager, where the second photo can be
    // previewed and made the cover.
    await tester.ensureVisible(find.text('จัดการรูป'));
    await tester.tap(find.text('จัดการรูป'));
    await tester.pumpAndSettle();
    expect(find.text('จัดการรูป (2)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('photo-manage-tile-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ตั้งเป็นรูปปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).coverPath,
        'assets/images/puntok_london.jpg');
    if (adapter.replies.containsKey('POST /trips/posts'))
      await _confirmPlace(tester);
    await _tapNext(tester);
    for (var i = 0;
        i < 100 && !adapter.paths.contains('POST /trips/posts');
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();
    // Folded straight into the one save now, not a separate cover call.
    expect(adapter.bodyOf('POST /trips/posts')!['coverMediaId'],
        'bbbbbbbb-0000-4000-8000-000000000002');
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the header cover joins no spot and still publishes',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'POST /media': [
        FakeReply(201, _image(_a, 'https://example.com/cover.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/story.jpg')),
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    // The header's round action, before anything has been chosen.
    await tester.tap(find.byTooltip('รูปหน้าปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();

    // The whole point: it is the cover, and it is in no spot. A picture the
    // traveller never put in the story must not appear in it.
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
    // Shown where it was chosen, with an explicit way to remove it now — the
    // round action opens a menu instead of relying on a long press.
    await tester.tap(find.byTooltip('รูปหน้าปก'));
    await tester.pumpAndSettle();
    expect(find.text('ลบรูปหน้าปก'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Give the post something to actually say, then publish.
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'ทริปของฉัน';
    tester
        .widget<PostBlock>(find.byType(PostBlock))
        .items!
        .first
        .bodyController
        .text = 'เดินเล่นตอนเย็น';
    await tester.pumpAndSettle();
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    // It reached the trip as its cover even though no section carried it, and
    // no section claims it as one of its pictures — folded into the one
    // create call, since this is the first-ever save.
    final body = adapter.bodyOf('POST /trips/posts')!;
    expect(body['coverMediaId'], _a);
    for (final section in body['contents'] as List) {
      expect((section as Map)['mediaIds'] ?? const [], isNot(contains(_a)));
    }
  });

  testWidgets('the header cover can be taken off again', (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    await _pumpComposer(tester);

    await tester.tap(find.byTooltip('รูปหน้าปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).coverPath, isNotNull);

    // The round action now opens a menu rather than acting on a long press —
    // "ลบรูปหน้าปก" is the explicit way off.
    await tester.tap(find.byTooltip('รูปหน้าปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ลบรูปหน้าปก'));
    await tester.pumpAndSettle();

    // Back to the offer, and nothing was left behind in a spot.
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).coverPath, isNull);
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).imagePaths, isEmpty);
  });

  testWidgets('tapping the header cover opens it full screen', (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    await _pumpComposer(tester);

    await tester.tap(find.byTooltip('รูปหน้าปก'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();

    // The photo itself, not the round action beside it — the header keeps
    // its original height either way, so without the title's own
    // `IgnorePointer` the tap would never reach the photo's handler
    // underneath it (`RenderParagraph` claims hit-testing across its own
    // painted line regardless of there being a recognizer on it). Its middle
    // is under the AI button now, so the tap lands in the gap just above it.
    final cover = tester.getRect(find.descendant(
        of: find.byType(CreatePostHeader), matching: find.byType(CoverImage)));
    final aiTop = tester
        .getRect(
            find.ancestor(of: _aiButton, matching: find.byType(InkWell)).first)
        .top;
    await tester.tapAt(Offset(cover.center.dx, aiTop - 8));
    await tester.pumpAndSettle();

    // Two now — the header's own back button alongside the viewer's own
    // close button, which happens to read the same way.
    expect(find.byTooltip('ปิด'), findsNWidgets(2));
    await tester.tap(find.byTooltip('ปิด').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('ปิด'), findsOneWidget);
  });

  testWidgets('removing the selected cover never chooses another automatically',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    await _pumpComposer(tester);
    for (var i = 0; i < 2; i++) {
      await _openPhotoAdder(tester);
      await _pickFromLibrary(tester);
      await tester.pumpAndSettle();
    }
    var block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.coverPath, isNull);
    block.onSelectCover!('assets/images/puntok_osaka.jpg');
    block.onRemoveImage!(0);
    await tester.pumpAndSettle();
    block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.coverPath, isNull);
    block.onRemoveImage!(0);
    await tester.pumpAndSettle();
    expect(tester.widget<PostBlock>(find.byType(PostBlock)).coverPath, isNull);
    expect(find.text('รูปหน้าปก'), findsNothing);
  });

  testWidgets('publishing generates trip info without a popup', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    // The spot's own heading, not its story — the post's title falls back to
    // a content's heading now, never its body text.
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'เรื่องราว';
    await tester.pumpAndSettle();
    if (adapter.replies.containsKey('POST /trips/posts'))
      await _confirmPlace(tester);
    await _tapNext(tester);
    expect(find.byType(AlertDialog), findsNothing);
    final body = adapter.bodyOf('POST /trips/posts')!;
    expect(body['title'], 'เรื่องราว');
    expect(body['destination'], 'เชียงใหม่');
    // No `type`/`status` here — the server infers both now.
    expect(body.containsKey('type'), isFalse);
    expect(body.containsKey('status'), isFalse);
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('publish retries on the same draft after a failed update',
      (tester) async {
    // One combined call now does what used to be create-then-patch, so
    // there is no longer a create-succeeded-but-content-failed state to
    // retry into — the retry case worth its own test is a reopened draft's
    // own update failing and being retried without creating a second post.
    final adapter = FakeAdapter({
      'GET /places/search': [
        const FakeReply(200, [
          {'id': 'place-1', 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
      'GET /trips/trip-new': [FakeReply(200, createdTripJson())],
      'PUT /trips/posts/trip-new': [
        const FakeReply(500, {'message': 'ลองอีกครั้ง'}),
        FakeReply(200, createdTripJson()),
      ],
    });
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'type': 'content',
      'contents': const <Map<String, dynamic>>[],
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await tester.pumpAndSettle();
    await _confirmPlace(tester);
    await _tapNext(tester);
    // Failed — stayed on the composer rather than going on to share settings.
    expect(find.text('เชื่อมแพลนของฉัน'), findsNothing);
    expect(adapter.paths.where((path) => path == 'PUT /trips/posts/trip-new'),
        hasLength(1));
    await _tapNext(tester);
    expect(adapter.bodyOf('PUT /trips/posts/trip-new')!['contents'], [
      {
        'content': 'เดินเล่น',
        'mediaIds': <String>[],
        'location': {'status': 'confirmed', 'name': 'เชียงใหม่'}
      },
    ]);
    await _tapShare(tester);
    await _finishPublish(tester);
    expect(adapter.paths.where((path) => path == 'PUT /trips/posts/trip-new'),
        hasLength(3));
    expect(adapter.requests.last.data['visibility'], 'public');
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the composer lays out every part of the design', (tester) async {
    await _pumpComposer(tester);

    // The dark cap: back, title, the cover action opposite it, and the
    // gradient "AI สร้างโพสจากรูป" under them.
    expect(find.text('PunGuide'), findsOneWidget);
    expect(_aiButton, findsOneWidget);
    expect(find.byTooltip('รูปหน้าปก'), findsOneWidget);

    // One card says what the post is called. Who is posting and the
    // audience pill are not on this page any more — the author is always
    // the signed-in traveller, and the Next step's own screen sets the
    // audience. The plan link is not on the page either — same Next step.
    expect(find.text('Title..'), findsOneWidget);
    expect(find.text('Public'), findsNothing);
    expect(find.text('เชื่อมแผนของฉัน'), findsNothing);
    expect(find.byType(PostIdentityCard), findsOneWidget);
    // The title row is the only way into the Title sheet; an add chip beside
    // it would be a second door onto the same thing.
    expect(find.text('Trip activity'), findsNothing);
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard), matching: find.text('Title..')),
        findsOneWidget);

    // The spot: where it is, then the story. The heading row itself is
    // hidden until "เพิ่มหัวข้อ" asks for it — a title is ไม่บังคับ, not
    // something every spot starts with.
    expect(_headingChip, findsNothing);
    expect(find.text('ชื่อหัวข้อ  (เช่น รวมร้านอาหาร, จุดห้ามพลาด)'),
        findsNothing);
    // About trip is written in the Title sheet, so it is not on the page.
    expect(find.text('About trip'), findsNothing);
    // "Add Location" is always its own row now — the shortcut beside the
    // details card is gone.
    expect(find.text('Add Location'), findsOneWidget);
    expect(find.text('Location'), findsNothing);
    expect(find.text('Tell us about your trip..'), findsOneWidget);

    // No photo yet: one dashed "เพิ่มรูปภาพ" box. Under the story there are
    // no shortcuts any more — just the details card, whose sheet holds the
    // four detail rows.
    expect(find.text('เพิ่มรูปภาพ'), findsOneWidget);
    List<String> chipLabels() => tester
        .widgetList<PostAddChip>(find.byType(PostAddChip))
        .map((w) => w.label)
        .whereType<String>()
        .toList();
    expect(chipLabels(), isEmpty);
    expect(find.text('รายละเอียด'), findsOneWidget);
    await _openDetails(tester);
    expect(chipLabels(), [
      PostSpotExtra.recommendTime.label,
      PostSpotExtra.howToGetHere.label,
      PostSpotExtra.contact.label,
      PostSpotExtra.tripHack.label,
    ]);
    await tester.tapAt(const Offset(10, 10)); // dismiss the sheet
    await tester.pumpAndSettle();

    // The rows that used to sit under the chips are gone with this pass.
    expect(find.text('Recommend Time'), findsNothing);
    expect(find.text('Activity And Style'), findsNothing);
    expect(find.text('Every one can remix your trip'), findsNothing);

    // The bar is pinned, so it is there before any scrolling.
    // Save Draft left the bar — leaving asks "บันทึกฉบับร่าง?" instead.
    expect(find.text('Save Draft'), findsNothing);
    expect(find.text('Next'), findsOneWidget);

    // The "+" is there even on a blank composer now — "เพิ่มหัวข้อ" is a
    // reason to show it the spot did not have before.
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byType(AddMenuButton), findsOneWidget);
  });

  testWidgets('the Title sheet names the post and picks its activities',
      (tester) async {
    await _pumpComposer(tester);

    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();

    // The sheet offers the same activities the plan wizard does.
    expect(find.text('Trip Activity'), findsOneWidget);
    for (final label in const ['ทะเล', 'วัฒนธรรม', 'อาหาร', 'ผจญภัย']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await tester.enterText(
        find.byType(TextField).first, 'เที่ยวย่านพระนคร 1 day trip');
    await tester.tap(find.text('วัฒนธรรม'));
    await tester.tap(find.text('อาหาร'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();

    // The name comes back to the field it was opened from.
    expect(find.text('เที่ยวย่านพระนคร 1 day trip'), findsOneWidget);
  });

  testWidgets(
      'a manual Post Title outranks a content heading, which stays its own',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    // Content #1 writes its own heading and gets a confirmed place — both of
    // which would otherwise answer for the post.
    tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text =
        'Hotel Zelos';
    await tester.pumpAndSettle();
    await _confirmPlace(tester);

    // The manual Post Title/Location, set through the Title sheet, must not
    // be overwritten by either. The content's own heading is visible now
    // too (a non-empty heading shows itself), so the sheet's own field has
    // to be scoped explicitly rather than just "the first TextField".
    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(TextField))
            .first,
        'San Francisco Trip');
    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();

    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final body = adapter.bodyOf('POST /trips/posts')!;
    expect(body['title'], 'San Francisco Trip');
    // Picked through `_confirmPlace`, which is the only place stubbed.
    expect(body['destination'], 'เชียงใหม่');
    // The content's own heading is untouched — a manual Post Title answers
    // for the post without ever reaching into content-level state.
    expect(body['contents'][0]['title'], 'Hotel Zelos');
  });

  testWidgets('Post Location fallback follows content #1 after a reorder',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    // A spot with only a place and no text/photo never makes the post
    // publishable on its own — give it a story so Next is actually live.
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    // Content #1: เชียงใหม่ — `_pumpComposer` stubs `/places/search` to that
    // name itself whenever `POST /trips` is declared, same as `_confirmPlace`
    // always finds.
    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    // Content #2: Chiang Mai.
    adapter.replies['GET /places/search'] = [
      const FakeReply(200, [
        {'id': 'place-2', 'mapId': 'map-2', 'name': 'Chiang Mai'}
      ])
    ];
    tester.widget<PostBlock>(find.byType(PostBlock)).onPickPlace();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Chiang Mai');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chiang Mai').last);
    await tester.pumpAndSettle();

    // Swap the two in the reorder sheet — Chiang Mai becomes content #1.
    await tester.tap(find.byTooltip('จัดเรียงลำดับหัวข้อ'));
    await tester.pumpAndSettle();
    await tester.drag(
        find.byIcon(Icons.drag_indicator).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();

    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    // The post never had a manual location of its own, so it follows
    // whichever content is first on screen now — Chiang Mai, not เชียงใหม่.
    expect(adapter.bodyOf('POST /trips/posts')!['destination'], 'Chiang Mai');
  });

  testWidgets('back asks บันทึกฉบับร่าง? once there is something to keep',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    tester
        .widget<PostBlock>(find.byType(PostBlock))
        .items!
        .first
        .bodyController
        .text = 'เดินเล่น';
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกฉบับร่าง?'), findsOneWidget);
    expect(
        find.text('เก็บทริปนี้ไว้ แล้วกลับมาแก้ไขต่อภายหลัง'), findsOneWidget);

    // Tapping outside stays, with nothing sent.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกฉบับร่าง?'), findsNothing);
    expect(find.byType(CreatePostScreen), findsOneWidget);
    expect(adapter.paths, isEmpty);

    // บันทึกร่าง saves and leaves.
    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('บันทึกร่าง'));
    await tester.pumpAndSettle();
    expect(adapter.paths, contains('POST /trips/posts'));
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('ยกเลิก leaves without saving anything', (tester) async {
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'ไม่เก็บ');
    final router = GoRouter.of(tester.element(find.byType(CreatePostScreen)));

    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(adapter.paths, isEmpty);
    router.go('/posts/create');
    await tester.pumpAndSettle();
    expect(find.text('ไม่เก็บ'), findsNothing);
  });

  testWidgets('เพิ่มจุดต่อไป appends a spot and lands on it', (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());

    expect(find.byType(PostBlock), findsOneWidget);
    // The first section keeps no remove, so a post always has one.
    expect(find.text('ลบจุดนี้'), findsNothing);

    // A location is required before the next spot can be added.
    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');

    // One spot on screen at a time now — the new one, since adding a spot
    // lands on it — with the pagination row showing both exist.
    expect(find.byType(PostBlock), findsOneWidget);
    // "ลบจุดนี้" lives in the item's own ⋮ sheet now, not on the page.
    expect(find.text('ลบจุดนี้'), findsNothing);
    expect(find.byTooltip('ตัวเลือก'), findsOneWidget);
    expect(find.byType(TripSpotPagination), findsOneWidget);

    await _tapItemMenu(tester, 0, 'ลบจุดนี้');

    expect(find.byType(PostBlock), findsOneWidget);
    expect(find.byTooltip('ตัวเลือก'), findsNothing);
  });

  testWidgets(
      'เพิ่มจุดต่อไป refuses an empty spot and clears once a location lands',
      (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());

    // The "+" only shows once this spot has something in it — a story with
    // no location yet is enough to reveal it, and enough to be refused.
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await tester.pumpAndSettle();
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');

    // No spot was added — still the one, now flagged inline.
    expect(find.text('ลบจุดนี้'), findsNothing);
    expect(find.text('กรุณาเพิ่ม Location'), findsOneWidget);

    // Picking a location clears the error this instant, no second tap needed.
    await _confirmPlace(tester);
    expect(find.text('กรุณาเพิ่ม Location'), findsNothing);

    // "เพิ่มจุดต่อไป" now goes through.
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    expect(find.byType(TripSpotPagination), findsOneWidget);
  });

  testWidgets('Next jumps back to an earlier invalid spot and flags it',
      (tester) async {
    final adapter = _placesAdapter();
    adapter.replies['POST /trips/posts'] = [FakeReply(201, createdTripJson())];
    adapter.replies['PUT /trips/posts/trip-new'] = [
      FakeReply(200, createdTripJson())
    ];
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    // Landed on the new, still-empty second spot.
    expect(find.text('กรุณาเพิ่ม Location'), findsNothing);

    // Switch back to the first (valid) spot before asking for Next.
    final pagination =
        tester.widget<TripSpotPagination>(find.byType(TripSpotPagination));
    pagination.onSelect(0);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Blocked — never reached the publish sheet — and switched to the spot
    // that actually needs attention rather than leaving the traveller on the
    // one they were looking at.
    expect(find.text('เชื่อมกับแผนของฉัน'), findsNothing);
    expect(find.text('กรุณาเพิ่ม Location'), findsOneWidget);
    expect(
        tester
            .widget<TripSpotPagination>(find.byType(TripSpotPagination))
            .currentIndex,
        1);

    // Fixing it lets Next through — on to the Post Share Settings screen now,
    // not the old picker.
    await _confirmPlace(tester);
    await _tapNext(tester);
    expect(find.text('เชื่อมแพลนของฉัน'), findsOneWidget);
  });

  testWidgets('deleting the flagged spot clears its error state',
      (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('กรุณาเพิ่ม Location'), findsOneWidget);

    await _tapItemMenu(tester, 0, 'ลบจุดนี้');

    // Back to the one remaining, valid spot — no stale error left behind.
    expect(find.byType(PostBlock), findsOneWidget);
    expect(find.text('กรุณาเพิ่ม Location'), findsNothing);
  });

  testWidgets(
      'moving a section keeps its text and deleting removes only that section',
      (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());
    await tester.enterText(_bodyField().first, 'ส่วนแรก');
    // A location is required before the next spot can be added.
    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    // Landed on the new, second spot.
    await tester.enterText(_bodyField().first, 'ส่วนที่สอง');
    await tester.pumpAndSettle();

    // Drag the second row above the first one in the reorder sheet.
    await tester.tap(find.byTooltip('จัดเรียงลำดับหัวข้อ'));
    await tester.pumpAndSettle();
    expect(find.text('หัวข้อ: (ยังไม่ตั้งชื่อ)'), findsNWidgets(2));
    await tester.drag(
        find.byIcon(Icons.drag_indicator).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(1, 1)); // dismiss the sheet
    await tester.pumpAndSettle();

    // The reordered spot 1 is now "ส่วนที่สอง"; spot 2 is "ส่วนแรก".
    expect(find.text('ส่วนที่สอง'), findsOneWidget);
    expect(find.text('ส่วนแรก'), findsNothing);
    await tester.tap(find.descendant(
        of: find.byType(TripSpotPagination), matching: find.text('2')));
    await tester.pumpAndSettle();
    expect(find.text('ส่วนแรก'), findsOneWidget);

    // Deleting the spot on screen (now "ส่วนแรก") leaves only "ส่วนที่สอง".
    await _tapItemMenu(tester, 0, 'ลบจุดนี้');
    expect(find.text('ส่วนแรก'), findsNothing);
    expect(find.text('ส่วนที่สอง'), findsOneWidget);
  });

  testWidgets('"เพิ่มหัวข้อ" names the heading in its own sheet first',
      (tester) async {
    await _pumpComposer(tester);

    // Hidden until asked for — a title is ไม่บังคับ, not something every
    // spot starts with.
    expect(find.text('ชื่อหัวข้อ  (เช่น รวมร้านอาหาร, จุดห้ามพลาด)'),
        findsNothing);
    expect(_headingChip, findsNothing);

    await _tapAddMenu(tester, 'เพิ่มหัวข้อ');
    expect(find.text('หมวดหมู่ (ไม่บังคับ)'), findsOneWidget);
    // Nothing named yet, so nothing to add.
    expect(
        tester
            .widget<FilledButton>(find.byKey(addHeadingConfirmKey))
            .onPressed,
        isNull);

    // A category pill fills the name, and tapping it again takes it off.
    await tester.tap(find.widgetWithText(InkWell, 'คาเฟ่'));
    await tester.pump();
    await tester.tap(find.widgetWithText(InkWell, 'คาเฟ่'));
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(InkWell, 'ที่พัก'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(InkWell, 'ที่พัก'));
    await tester.pump();
    await tester.tap(find.byKey(addHeadingConfirmKey));
    await tester.pumpAndSettle();

    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text,
        'ที่พัก');
    expect(find.text('หมวดหมู่ (ไม่บังคับ)'), findsNothing);
  });

  testWidgets('the heading sheet offers title chips for the picked category',
      (tester) async {
    await _pumpComposer(tester);
    await _tapAddMenu(tester, 'เพิ่มหัวข้อ');
    Finder chip(String t) => find.widgetWithText(TitleSuggestionChip, t);

    // No place and no pill yet: General titles.
    expect(chip('แจกพิกัดที่เที่ยว'), findsOneWidget);

    await tester.tap(find.widgetWithText(InkWell, 'คาเฟ่'));
    await tester.pump();
    expect(chip('คาเฟ่ลับที่อยากบอกต่อ'), findsOneWidget);

    // A title chip replaces the name but keeps the pill picked.
    await tester.tap(chip('คาเฟ่ลับที่อยากบอกต่อ'));
    await tester.pump();
    expect(chip('คาเฟ่ถ่ายรูปสวย'), findsOneWidget);
    await tester.tap(find.byKey(addHeadingConfirmKey));
    await tester.pumpAndSettle();
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text,
        'คาเฟ่ลับที่อยากบอกต่อ');
  });

  testWidgets('closing the heading sheet adds no heading', (tester) async {
    await _pumpComposer(tester);
    await _tapAddMenu(tester, 'เพิ่มหัวข้อ');
    await tester.tap(find.text('ร้านห้ามพลาด'));
    await tester.pump();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.text('ชื่อหัวข้อ  (เช่น รวมร้านอาหาร, จุดห้ามพลาด)'),
        findsNothing);
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text,
        isEmpty);
  });

  testWidgets('the heading row\'s × hides it again and drops its name',
      (tester) async {
    await _pumpComposer(tester);
    await _addHeading(tester, 'ร้านอาหารที่ต้องแวะ');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('ซ่อนหัวข้อ'));
    await tester.pumpAndSettle();

    expect(find.text('ชื่อหัวข้อ  (เช่น รวมร้านอาหาร, จุดห้ามพลาด)'),
        findsNothing);
    expect(find.byTooltip('ซ่อนหัวข้อ'), findsNothing);
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text,
        isEmpty);

    // And it can come back from the same menu.
    await _addHeading(tester, 'ที่เที่ยว');
    expect(
        tester.widget<PostBlock>(find.byType(PostBlock)).titleController.text,
        'ที่เที่ยว');
  });

  testWidgets('a heading that has text stays put when focus moves on',
      (tester) async {
    await _pumpComposer(tester);
    await _addHeading(tester, 'ร้านอาหารที่ต้องแวะ');
    await tester.pumpAndSettle();

    // Tapping the story takes focus away; the heading must not vanish under
    // the writer's hands.
    await tester.tap(find.text('Tell us about your trip..'));
    await tester.pumpAndSettle();
    expect(find.text('ร้านอาหารที่ต้องแวะ'), findsOneWidget);
  });

  testWidgets(
      'เพิ่มเนื้อหา adds another item under the same heading, not a new spot',
      (tester) async {
    await _pumpComposer(tester);
    await _addHeading(tester, 'ที่พัก');
    await tester.pumpAndSettle();
    await tester.enterText(_bodyField().first, 'โรงแรมรัตนโกสินทร์');
    await tester.pumpAndSettle();

    expect(find.byType(PostBlock), findsOneWidget);
    expect(find.text('ลบชุดข้อมูลนี้'), findsNothing);

    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');

    // A second item under the same spot — still one page, still one heading,
    // the first item's story untouched.
    expect(find.byType(TripSpotPagination), findsNothing);
    expect(find.byType(PostBlock), findsOneWidget);
    expect(find.text('ที่พัก'), findsOneWidget);
    expect(find.text('โรงแรมรัตนโกสินทร์'), findsOneWidget);
    // Both items now offer their own ⋮ — there are two to choose from.
    expect(find.byTooltip('ตัวเลือก'), findsNWidgets(2));

    await tester.enterText(_bodyField().last, 'โรงแรมศาลารัตนโกสินทร์');
    await tester.pumpAndSettle();
    expect(find.text('โรงแรมรัตนโกสินทร์'), findsOneWidget);
    expect(find.text('โรงแรมศาลารัตนโกสินทร์'), findsOneWidget);
  });

  testWidgets('deleting a content item keeps the heading and the other items',
      (tester) async {
    await _pumpComposer(tester);
    await _addHeading(tester, 'ที่พัก');
    await tester.pumpAndSettle();
    await tester.enterText(_bodyField().first, 'โรงแรมรัตนโกสินทร์');
    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');
    await tester.enterText(_bodyField().last, 'โรงแรมศาลารัตนโกสินทร์');
    await tester.pumpAndSettle();

    await _tapItemMenu(tester, 0, 'ลบชุดข้อมูลนี้');

    // The heading and the remaining item survive; only the deleted one goes.
    expect(find.text('ที่พัก'), findsOneWidget);
    expect(find.text('โรงแรมรัตนโกสินทร์'), findsNothing);
    expect(find.text('โรงแรมศาลารัตนโกสินทร์'), findsOneWidget);
    expect(find.byTooltip('ตัวเลือก'), findsNothing);
  });

  testWidgets(
      'a photo added by hand offers a nearby place when its GPS says where',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance =
        _SinglePhotoPicker(_LocatedPhoto('assets/images/puntok_osaka.jpg'));
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({
      'GET /places/suggest': [
        const FakeReply(200, [
          {
            'id': 'place-1',
            'name': 'ร้านกาแฟริมนา',
            'latitude': -13.5,
            'longitude': 100.25,
          },
        ]),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);

    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    block.onPickImageInItem!(0);
    await tester.pumpAndSettle();
    await _pickFromLibrary(tester);
    await tester.pumpAndSettle();
    await _settleNearby(tester);

    final request =
        adapter.requests.lastWhere((r) => r.path == '/places/suggest');
    expect(request.queryParameters['lat'], -13.5);
    expect(request.queryParameters['lng'], 100.25);
    expect(request.queryParameters['radius'], 150);
    expect(request.queryParameters['limit'], 1);
    final updated = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(
        updated.items!.first.location?.status, ContentLocationStatus.suggested);
    expect(updated.items!.first.location?.name, 'ร้านกาแฟริมนา');
    expect(find.text('ร้านกาแฟริมนา'), findsOneWidget);
    expect(find.text('ผู้ช่วยแนะนำ ยังไม่ยืนยัน'), findsOneWidget);
  });

  testWidgets(
      "the Create from Photos sheet resolves a picked photo's own GPS into a place row",
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TripPicker(Future.value([
      _LocatedPhoto('assets/images/puntok_osaka.jpg'),
    ]));
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({
      'GET /places/suggest': [
        const FakeReply(200, [
          {
            'id': 'place-1',
            'name': 'ตลาดน้อย',
            'latitude': -13.5,
            'longitude': 100.25,
          },
        ]),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.tap(_aiButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เพิ่มรูป').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เลือกจากคลังภาพ'));
    await tester.pumpAndSettle();
    await _settleNearby(tester);

    final request =
        adapter.requests.lastWhere((r) => r.path == '/places/suggest');
    expect(request.queryParameters['lat'], -13.5);
    expect(request.queryParameters['lng'], 100.25);
    expect(request.queryParameters['radius'], 150);
    expect(find.text('ตลาดน้อย'), findsOneWidget);
  });

  testWidgets('a titled section can publish multiple photo description sets',
      (tester) async {
    final previousPicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _CoverImagePicker();
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'POST /media': [
        FakeReply(201, _image(_a, 'https://example.com/a.jpg')),
        FakeReply(201, _image(_b, 'https://example.com/b.jpg')),
      ],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    var block = tester.widget<PostBlock>(find.byType(PostBlock));
    block.titleController.text = '1st Nagisa Park';
    block.bodyController.text = 'ทุ่งดอกไม้ริมทะเลสาบ';
    block.onPickImageInItem!(0);
    await tester.pumpAndSettle();
    await _pickFromLibrary(tester);
    await tester.pumpAndSettle();

    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');
    block = tester.widget<PostBlock>(find.byType(PostBlock));
    block.items![1].bodyController.text = 'มุมภูเขาและดอกทานตะวัน';
    block.onPickImageInItem!(1);
    await tester.pumpAndSettle();
    await _pickFromLibrary(tester);
    await tester.pumpAndSettle();
    await _confirmPlace(tester);
    block = tester.widget<PostBlock>(find.byType(PostBlock));
    block.onPickPlaceInItem!(1);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'เชียงใหม่');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เชียงใหม่').last);
    await tester.pumpAndSettle();

    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    expect(find.text('home'), findsOneWidget);
    expect(adapter.bodyOf('POST /trips/posts')!['contents'], [
      {
        'title': '1st Nagisa Park',
        'content': 'ทุ่งดอกไม้ริมทะเลสาบ',
        'mediaIds': [_a],
        'location': {'status': 'confirmed', 'name': 'เชียงใหม่'}
      },
      {
        'title': '1st Nagisa Park',
        'content': 'มุมภูเขาและดอกทานตะวัน',
        'mediaIds': [_b],
        'location': {'status': 'confirmed', 'name': 'เชียงใหม่'}
      },
    ]);
  });

  testWidgets('เผยแพร่ waits for something to post', (tester) async {
    await _pumpComposer(tester);

    final publish = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Next'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(publish.onPressed, isNull);

    await tester.enterText(
      find
          .descendant(
              of: find.byType(PostBlock), matching: find.byType(TextField))
          .first,
      'บรรยากาศดีมาก นั่งจิบกาแฟชมวิวภูเขา',
    );
    await tester.pumpAndSettle();

    final enabled = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Next'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(enabled.onPressed, isNotNull);
  });

  testWidgets('the place pin searches /places/search and fills the row',
      (tester) async {
    final adapter = FakeAdapter(<String, List<FakeReply>>{
      'GET /places/search': [
        const FakeReply(200, [
          {
            'id': 'place-1',
            'name': 'Akha Ama Coffee',
            'address': '9/1 Mata Apartment, Chiang Mai 50200, Thailand',
          },
        ]),
      ],
    });

    await _pumpComposer(tester, adapter: adapter);

    // Nothing is pinned yet, so the row reads "Add Location".
    await _tapSpotOption(tester, find.text('Add Location'));

    // The sheet opens on its own header, and with no location answered yet it
    // offers to turn location services on instead of guessing a point.
    expect(find.text('Add Location'), findsWidgets);
    expect(find.text('Find places nearby'), findsOneWidget);
    expect(find.text('Turn on Location Services'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'akha');
    // Past the 350ms the picker collapses keystrokes over.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // A result row is the name over its address; with no origin there is no
    // distance in front of it.
    expect(find.text('Akha Ama Coffee'), findsOneWidget);
    expect(find.text('9/1 Mata Apartment, Chiang Mai 50200, Thailand'),
        findsOneWidget);

    await tester.tap(find.text('Akha Ama Coffee'));
    await tester.pumpAndSettle();

    // The spot's row now carries the same two lines.
    expect(find.text('Akha Ama Coffee'), findsOneWidget);
    expect(find.text('9/1 Mata Apartment, Chiang Mai 50200, Thailand'),
        findsOneWidget);
    // The row's own pin; the สถานที่ shortcut draws an SVG, not this icon.
    expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
    expect(adapter.paths, contains('GET /places/search'));

    // Taking the pin off happens back in the sheet, since the row itself
    // carries only a chevron now.
    await tester.tap(find.text('Akha Ama Coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ลบสถานที่ออกจากจุดนี้'));
    await tester.pumpAndSettle();

    expect(find.text('Akha Ama Coffee'), findsNothing);
    // With the pin gone the row goes back to its "Add Location" prompt.
    expect(find.text('Add Location'), findsOneWidget);
  });

  testWidgets('a chosen photo fills the width above its place row',
      (tester) async {
    // The picker is a platform channel, so the block is driven directly with
    // a bundled asset — what matters here is the layout it produces. A whole
    // spot is taller than a phone, and this one is not in a scroll view.
    tester.view.physicalSize = const Size(393 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final title = TextEditingController();
    final body = TextEditingController();
    final focus = FocusNode();
    addTearDown(() {
      title.dispose();
      body.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: PostBlock(
            titleController: title,
            titleFocus: focus,
            bodyController: body,
            imagePath: 'assets/images/puntok_osaka.jpg',
            imagePaths: const [],
            place: const PostPlace(
              id: 'p1',
              name: 'Akha Ama Coffee',
              area: 'เชียงใหม่',
            ),
            onPickImage: () {},
            onClearImage: () {},
            onPickPlace: () {},
            onClearPlace: () {},
            onExtra: (_, __) {},
          ),
        ),
      ),
    ));
    await tester.pump();

    final photo = tester.getRect(find.byType(AspectRatio));
    expect(photo.width, 393 - 36);
    expect(photo.height, closeTo((393 - 36) / 1.6, 0.5));

    // The place now leads the spot: it sits above the story and the photo,
    // not beside or under them.
    final row = tester.getRect(find.text('Akha Ama Coffee'));
    expect(row.bottom, lessThan(photo.top));
  });

  testWidgets(
      'เพิ่มจุดถัดไป runs the photo flow and fills the new spot by hand',
      (tester) async {
    _nextSpotChoice = PostReviewChoice(
      selection: PhotoImportSelection(
        [XFile('assets/images/puntok_osaka.jpg')],
        const PostPlace(id: 'place-9', name: 'สนามหลวง'),
        false,
        metadata: const {
          'assets/images/puntok_osaka.jpg':
              TripPhoto('assets/images/puntok_osaka.jpg'),
        },
      ),
      useAi: false,
    );
    addTearDown(() => _nextSpotChoice = _emptyNextSpot);
    await _pumpComposer(tester, adapter: _placesAdapter());
    await tester.enterText(_bodyField().first, 'ส่วนแรก');
    await _confirmPlace(tester);

    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    await tester.pumpAndSettle();

    // A second spot, landed on, already holding the reviewed photo and place.
    expect(find.byType(TripSpotPagination), findsOneWidget);
    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.items!.first.imagePaths, ['assets/images/puntok_osaka.jpg']);
    expect(block.items!.first.place?.name, 'สนามหลวง');
  });

  testWidgets('backing out of เพิ่มจุดถัดไป\'s photo flow adds no spot',
      (tester) async {
    _nextSpotChoice = null;
    addTearDown(() => _nextSpotChoice = _emptyNextSpot);
    await _pumpComposer(tester, adapter: _placesAdapter());
    await tester.enterText(_bodyField().first, 'ส่วนแรก');
    await _confirmPlace(tester);

    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');

    expect(find.byType(TripSpotPagination), findsNothing);
  });

  testWidgets(
      'เพิ่มเนื้อหา runs the photo flow and adds the content below, same section',
      (tester) async {
    _nextSpotChoice = PostReviewChoice(
      selection: PhotoImportSelection(
        [XFile('assets/images/puntok_osaka.jpg')],
        const PostPlace(id: 'place-9', name: 'สนามหลวง'),
        false,
        metadata: const {
          'assets/images/puntok_osaka.jpg':
              TripPhoto('assets/images/puntok_osaka.jpg'),
        },
      ),
      useAi: false,
    );
    addTearDown(() => _nextSpotChoice = _emptyNextSpot);
    await _pumpComposer(tester, adapter: _placesAdapter());
    await _addHeading(tester, 'ที่พัก');
    await tester.enterText(_bodyField().first, 'ส่วนแรก');
    await tester.pumpAndSettle();
    await _confirmPlace(tester);

    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');
    await tester.pumpAndSettle();

    // Still one section — no pagination — now with two items, the reviewed
    // photo and place in the new one underneath.
    expect(find.byType(TripSpotPagination), findsNothing);
    expect(find.byType(PostBlock), findsOneWidget);
    final items = tester.widget<PostBlock>(find.byType(PostBlock)).items!;
    expect(items, hasLength(2));
    expect(items.first.bodyController.text, 'ส่วนแรก');
    expect(items.last.imagePaths, ['assets/images/puntok_osaka.jpg']);
    expect(items.last.place?.name, 'สนามหลวง');
  });

  testWidgets('backing out of เพิ่มเนื้อหา\'s photo flow adds nothing',
      (tester) async {
    _nextSpotChoice = null;
    addTearDown(() => _nextSpotChoice = _emptyNextSpot);
    await _pumpComposer(tester, adapter: _placesAdapter());
    await _addHeading(tester, 'ที่พัก');
    await tester.enterText(_bodyField().first, 'ส่วนแรก');
    await tester.pumpAndSettle();

    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');
    await tester.pumpAndSettle();

    expect(tester.widget<PostBlock>(find.byType(PostBlock)).items,
        hasLength(1));
  });

  testWidgets('the page lays out on a phone without overflow', (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());

    await _confirmPlace(tester);
    await _tapAddMenu(tester, 'เพิ่มจุดถัดไป');
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the identity card offers the near-me place and sets it only on ยืนยัน',
      (tester) async {
    // Signed in, and the account has a real fix — the strongest case for
    // autofilling.
    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {
          'location': {
            'id': 'place-1',
            'name': 'สนามหลวง',
            'address': 'สนามหลวง กรุงเทพมหานคร 10200',
            'lat': 13.7563,
            'lng': 100.493,
          },
        }),
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
    );
    await _settleNearby(tester);

    // Offered, not set: the card shows it with ยืนยัน, but the post has no
    // place until the traveller confirms it.
    expect(_cardPlace(tester), isNull);
    expect(find.text('สถานที่ใกล้คุณ'), findsOneWidget);
    expect(find.text('สนามหลวง · กรุงเทพมหานคร'), findsOneWidget);
    expect(adapter.paths, contains('GET /users/me/location'));
    expect(adapter.paths, isNot(contains('GET /places/suggest')));

    await tester.tap(find.text('ยืนยัน'));
    await tester.pumpAndSettle();

    // Now it is the post's place — a name and a locality, no lookup.
    expect(_cardPlace(tester)?.name, 'สนามหลวง');
    expect(_cardPlace(tester)?.area, 'กรุงเทพมหานคร');
    expect(find.text('สถานที่ใกล้คุณ'), findsNothing);
  });

  testWidgets('× turns the near-me offer down and leaves the card empty',
      (tester) async {
    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {
          'location': {
            'id': 'place-1',
            'name': 'สนามหลวง',
            'address': 'สนามหลวง กรุงเทพมหานคร 10200',
            'lat': 13.7563,
            'lng': 100.493,
          },
        }),
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
    );
    await _settleNearby(tester);

    await tester.tap(find.byTooltip('ไม่ใช่ที่นี่'));
    await tester.pumpAndSettle();

    expect(find.text('สถานที่ใกล้คุณ'), findsNothing);
    expect(_cardPlace(tester), isNull);
  });

  testWidgets('a trip reopened for editing never adopts the account place',
      (tester) async {
    // Already has a destination, so nothing about "where is this post about"
    // is left to guess — the fix is still read (every open reads it), but
    // seeding the pin from it would only replace a real answer with a guess.
    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {
          'location': {
            'id': 'place-1',
            'name': 'สนามหลวง',
            'address': 'สนามหลวง กรุงเทพมหานคร 10200',
            'lat': 13.7563,
            'lng': 100.493,
          },
        }),
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
      initialTrip: ApiTrip.fromJson(
          {...createdTripJson(), 'destination': 'ดานัง, เวียดนาม'}),
    );
    await _settleNearby(tester);

    expect(_cardPlace(tester), isNull);
    expect(adapter.paths, ['GET /users/me/location']);
  });

  testWidgets('signed out, the account fix is never fetched', (tester) async {
    // No auth override: LocationSync.pull() checks isSignedInProvider before
    // it ever reaches the network, same as every other route through it.
    final adapter = FakeAdapter({});
    await _pumpComposer(tester, adapter: adapter);
    await _settleNearby(tester);

    expect(adapter.paths, isEmpty);
  });

  testWidgets('a post opened for editing keeps its own place', (tester) async {
    // Written up at home a week later: the destination it already carries is
    // the answer, and nothing should be reaching for another one — the
    // account fix is still read (every open reads it), just never applied.
    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {'location': null}),
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
      initialTrip: ApiTrip.fromJson(
          {...createdTripJson(), 'destination': 'ดานัง, เวียดนาม'}),
    );
    await _settleNearby(tester);

    expect(_cardPlace(tester), isNull);
    expect(adapter.paths, ['GET /users/me/location']);
  });

  testWidgets('the Title sheet sets where the post is about', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    // The spot pins เชียงใหม่ from the harness's own stub …
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);

    // … and the post's own place is somewhere else, so the assertion below
    // shows which of the two the destination comes from.
    // The locality is read off the address, not sent as its own field.
    adapter.replies['GET /places/search'] = [
      const FakeReply(200, [
        {
          'id': 'place-2',
          'name': 'พระนคร',
          // The locality is the segment before the country, postcode-free.
          'address': '161 ถ. ข้าวสาร, เขตพระนคร, '
              'กรุงเทพมหานคร 10200, ประเทศไทย',
        },
      ]),
    ];

    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();
    // The composer's own spot now always shows its required "Add Location"
    // row too, so the Title sheet's own place prompt is scoped to the sheet.
    final sheetAddLocation = find.descendant(
        of: find.byType(BottomSheet), matching: find.text('Add Location'));
    expect(sheetAddLocation, findsOneWidget);

    await tester.ensureVisible(sheetAddLocation);
    await tester.pumpAndSettle();
    await tester.tap(sheetAddLocation);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'พระนคร');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('พระนคร').last);
    await tester.pumpAndSettle();

    // The picker is gone and the Title sheet's row reads the chosen place.
    expect(find.text('Find places nearby'), findsNothing);
    expect(find.text('พระนคร'), findsOneWidget);

    // Pressed through its callback: the sheet's pinned footer is laid out on
    // screen but does not take a tap on this tall test viewport.
    tester.widget<FilledButton>(find.byKey(postTitleConfirmKey)).onPressed!();
    await tester.pumpAndSettle();

    // Back on the page, the card shows where the post is about.
    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('พระนคร · กรุงเทพมหานคร')),
        findsOneWidget);

    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    // The locality of the post's own place, not the spot's pin.
    expect(
        adapter.bodyOf('POST /trips/posts')!['destination'], 'กรุงเทพมหานคร');
  });

  testWidgets(
      'the Title sheet hints at the account fix until a place is picked',
      (tester) async {
    final adapter = FakeAdapter({
      'GET /users/me/location': [
        const FakeReply(200, {
          'location': {
            'id': 'place-1',
            'name': 'สนามหลวง',
            'address': 'สนามหลวง กรุงเทพมหานคร 10200',
            'lat': 13.7563,
            'lng': 100.493,
          },
        }),
      ],
      'GET /places/search': [
        const FakeReply(200, [
          {'id': 'place-1', 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
    });
    await _pumpComposer(
      tester,
      adapter: adapter,
      extra: [
        authSessionProvider
            .overrideWith((ref) => AuthController(AuthSession.demo))
      ],
      // Reopened with its own destination, so the stored place is not
      // adopted as the pin — this is where the hint is left to say it.
      initialTrip: ApiTrip.fromJson({
        ...createdTripJson(),
        'title': '',
        'destination': 'ดานัง, เวียดนาม',
      }),
    );
    await _settleNearby(tester);

    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();

    // A hint, never a value: it says "your position now" rather than
    // claiming to be the post's place.
    expect(
        find.textContaining('ตำแหน่งของคุณตอนนี้: สนามหลวง'), findsOneWidget);

    final sheetAddLocation = find.descendant(
        of: find.byType(BottomSheet), matching: find.text('Add Location'));
    await tester.ensureVisible(sheetAddLocation);
    await tester.pumpAndSettle();
    await tester.tap(sheetAddLocation);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'เชียงใหม่');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เชียงใหม่').last);
    await tester.pumpAndSettle();

    // A real, named place always outranks the raw fix — the hint is gone
    // once there is an actual answer to show instead.
    expect(find.textContaining('ตำแหน่งของคุณตอนนี้'), findsNothing);
  });

  testWidgets('About trip is written in the Title sheet', (tester) async {
    await _pumpComposer(tester);

    // Nothing of its own on the page — it rides along with the title and the
    // activities, which describe the post just as it does.
    expect(find.widgetWithText(PostAddOption, 'About trip'), findsNothing);

    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();
    expect(find.text('About trip'), findsOneWidget);
    expect(find.text('ภาพรวมของทริป'), findsOneWidget);
    expect(find.text('ต่อคน'), findsOneWidget);
    expect(find.text('THB'), findsOneWidget);
  });
  testWidgets('a filled About trip reads back inside the card', (tester) async {
    await _pumpComposer(tester);
    await _fillAboutTrip(tester, overview: 'เดินเที่ยวย่านพระนคร');

    expect(
        find.descendant(
            of: find.byType(PostIdentityCard),
            matching: find.text('เดินเที่ยวย่านพระนคร')),
        findsOneWidget);
  });
  testWidgets('About trip reads back the overview and the budget',
      (tester) async {
    await _pumpComposer(tester);
    await _fillAboutTrip(tester,
        overview: 'เดินเที่ยวย่านพระนคร', budget: '2000');

    expect(find.text('เดินเที่ยวย่านพระนคร'), findsOneWidget);
    expect(find.text('฿2,000'), findsOneWidget);
  });
  testWidgets('dismissing the Title sheet keeps About trip as it was',
      (tester) async {
    await _pumpComposer(tester);
    await _fillAboutTrip(tester, overview: 'ที่เขียนไว้ก่อน');

    await tester.tap(find.text('ที่เขียนไว้ก่อน'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'ภาพรวมของทริป'),
        'พิมพ์ไปแล้วเปลี่ยนใจ');
    // Out through the scrim rather than ตกลง.
    await tester.tapAt(const Offset(200, 30));
    await tester.pumpAndSettle();

    expect(find.text('พิมพ์ไปแล้วเปลี่ยนใจ'), findsNothing);
    expect(find.text('ที่เขียนไว้ก่อน'), findsOneWidget);
  });
  testWidgets('About trip goes up as description and budgetLimit',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await _fillAboutTrip(tester,
        overview: 'ทริปเดินกินย่านเมืองเก่า', budget: '2000');

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final patched = adapter.bodyOf('POST /trips/posts')!;
    // The blurb is public, so it is `description` — never `specialNotes`,
    // which only the owner can read back.
    expect(patched['description'], 'ทริปเดินกินย่านเมืองเก่า');
    expect(patched.containsKey('specialNotes'), isFalse);
    expect(patched['budgetLimit'], 2000);
  });

  testWidgets('an empty About trip sends neither field', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final patched = adapter.bodyOf('POST /trips/posts')!;
    expect(patched.containsKey('specialNotes'), isFalse);
    expect(patched.containsKey('budgetLimit'), isFalse);
  });

  testWidgets('Next syncs content and lands on the Post Share Settings screen',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);

    // The content is already written by the time the share screen shows —
    // "Share" there only needs to answer for title/visibility/plan/remix,
    // never the spots themselves again.
    expect(find.text('เชื่อมแพลนของฉัน'), findsOneWidget);
    expect(adapter.paths, contains('POST /trips/posts'));
  });

  testWidgets(
      'backing out of the Post Share Settings screen leaves it unpublished',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // Back on the composer — the content sync already happened (same as any
    // other draft autosave), but nothing was shared.
    expect(find.text('Next'), findsOneWidget);
    expect(adapter.paths.where((p) => p == 'POST /trips/posts'), hasLength(1));
  });

  testWidgets('each content item keeps its own Trip Hack independently',
      (tester) async {
    await _pumpComposer(tester);
    await _addHeading(tester, 'ที่พัก');
    await tester.pumpAndSettle();
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await tester.pumpAndSettle();
    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');

    await _tapSpotOption(tester, find.text('Trip Hack'), item: 0);
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ไปเช้าคนน้อย ไม่ต้องรอคิว'),
        'ของจุดที่ 1');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await _tapSpotOption(tester, find.text('Trip Hack'), item: 1);
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ไปเช้าคนน้อย ไม่ต้องรอคิว'),
        'ของจุดที่ 2');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    expect(find.text('ของจุดที่ 1'), findsOneWidget);
    expect(find.text('ของจุดที่ 2'), findsOneWidget);

    final block = tester.widget<PostBlock>(find.byType(PostBlock));
    expect(block.items![0].details.tripHack, 'ของจุดที่ 1');
    expect(block.items![1].details.tripHack, 'ของจุดที่ 2');
  });

  testWidgets('Next blocks on a second item missing its own location',
      (tester) async {
    await _pumpComposer(tester, adapter: _placesAdapter());
    await _addHeading(tester, 'ที่พัก');
    await tester.pumpAndSettle();
    await tester.enterText(_bodyField().first, 'เดินเล่น');
    await _confirmPlace(tester);

    await _tapAddMenu(tester, 'เพิ่มเนื้อหา');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Blocked on the second item specifically — the first's own location
    // stays valid and shows no error of its own.
    expect(find.text('กรุณาเพิ่ม Location'), findsOneWidget);
  });

  testWidgets('Trip Hack fills a row under the story', (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.text('Trip Hack'));

    expect(find.text('ทริคในการเที่ยวที่อยากแบ่งปันให้นักเดินทางคนอื่น'),
        findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ไปเช้าคนน้อย ไม่ต้องรอคิว'),
        'ไปเช้าคนน้อยกว่า');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    expect(find.text('ไปเช้าคนน้อยกว่า'), findsOneWidget);
  });

  testWidgets('การเดินทาง keeps the chosen modes and the fare', (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.byTooltip('การเดินทาง'));

    expect(find.text('รูปแบบการเดินทาง'), findsOneWidget);
    await tester.tap(find.text('MRT'));
    await tester.tap(find.text('เดิน'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '0'), '100');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // One row carries both, modes in the order they were picked, the fare on
    // its own line underneath.
    expect(find.text('MRT · เดิน'), findsOneWidget);
    expect(find.text('ค่ารถ · ฿100'), findsOneWidget);
  });

  testWidgets('Recommend Time writes the visit hour, then the opening hours',
      (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.byTooltip('เวลาที่แนะนำ'));

    expect(find.text('Recommend Time'), findsOneWidget);
    expect(find.text('เวลาที่ฉันไป'), findsOneWidget);
    // The wheel starts on 06:00, which is what the design shows.
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();
    expect(find.text('เวลาที่ไป 6:00 AM'), findsOneWidget);

    // Opening hours get their own row once they are set — a separate line
    // from the visit hour, not merged into it.
    await tester.tap(find.text('เวลาที่ไป 6:00 AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เวลาเปิด - ปิด'));
    await tester.pumpAndSettle();
    expect(find.text('เปิด'), findsOneWidget);
    expect(find.text('ปิด'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // Both rows show at once now — the visit hour and the hours underneath.
    expect(find.text('เวลาที่ไป 6:00 AM'), findsOneWidget);
    expect(find.text('เวลาเปิด / ปิด · 06.00 - 14.30 น.'), findsOneWidget);
  });

  testWidgets('opening hours alone do not repeat their own label',
      (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.byTooltip('เวลาที่แนะนำ'));
    await tester.tap(find.text('เวลาเปิด - ปิด'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // With no visit time there is only the one row, its own label in front.
    expect(find.text('เวลาเปิด / ปิด · 06.00 - 14.30 น.'), findsOneWidget);
  });

  testWidgets(
      'Recommend Time offers the pinned place’s own Google hours as a third way in',
      (tester) async {
    const placeUuid = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
    final adapter = FakeAdapter({
      'GET /places/search': [
        const FakeReply(200, [
          {'id': placeUuid, 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
      'GET /places/$placeUuid': [
        FakeReply(200, {
          'externalRef': 'ext-1',
          'name': 'เชียงใหม่',
          'currentOpeningHours': {
            'openNow': true,
            'weekdayDescriptions': List.filled(7, 'วันจันทร์: 09:00–18:00'),
          },
        }),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);

    // A visit hour first, so picking the place next has nothing of its own
    // to auto-fill — keeping the sheet's own google tab the only source of
    // whatever the opening-hours fields end up holding.
    await _tapSpotOption(tester, find.byTooltip('เวลาที่แนะนำ'));
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await _confirmPlace(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('เวลาที่ไป 6:00 AM'));
    await tester.pumpAndSettle();
    expect(find.text('ตามเวลาเปิดจริง'), findsOneWidget);

    await tester.tap(find.text('ตามเวลาเปิดจริง'));
    await tester.pumpAndSettle();
    expect(find.text('วันจันทร์: 09:00–18:00'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // The visit hour still owns its own row — the manual way in is untouched...
    expect(find.text('เวลาที่ไป 6:00 AM'), findsOneWidget);

    // ...but the google hours landed in their own fields underneath it.
    await tester.tap(find.text('เวลาที่ไป 6:00 AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เวลาเปิด - ปิด'));
    await tester.pumpAndSettle();
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
  });

  testWidgets('the google tab can pick a day other than today', (tester) async {
    const placeUuid = 'bbbbbbbb-cccc-4ddd-8eee-ffffffffffff';
    const weekdayNames = [
      'วันจันทร์',
      'วันอังคาร',
      'วันพุธ',
      'วันพฤหัสบดี',
      'วันศุกร์',
      'วันเสาร์',
      'วันอาทิตย์',
    ];
    String pad(int n) => n.toString().padLeft(2, '0');
    String line(int i) =>
        '${weekdayNames[i]}: ${pad(6 + i)}:00–${pad(10 + i)}:00';
    final labels = [for (var i = 0; i < 7; i++) line(i)];
    final adapter = FakeAdapter({
      'GET /places/search': [
        const FakeReply(200, [
          {'id': placeUuid, 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
      'GET /places/$placeUuid': [
        FakeReply(200, {
          'externalRef': 'ext-2',
          'name': 'เชียงใหม่',
          'currentOpeningHours': {
            'openNow': true,
            'weekdayDescriptions': labels
          },
        }),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);
    await _confirmPlace(tester);
    await tester.pumpAndSettle();

    // A day other than whatever today happens to be in this run.
    final altIndex = (DateTime.now().weekday - 1 + 1) % 7;

    // Picking the place already auto-filled today's hours, so the add-chip
    // for Recommend Time is gone — only the filled chip (same glyph) reopens
    // the sheet now.
    await _tapSpotOption(tester, find.byIcon(Icons.schedule));
    await tester.tap(find.text('ตามเวลาเปิดจริง'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(labels[altIndex]));
    await tester.pumpAndSettle();
    await tester.tap(find.text(labels[altIndex]));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(
        'เวลาเปิด / ปิด · ${hoursRangeText('${pad(6 + altIndex)}:00', '${pad(10 + altIndex)}:00')!}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เวลาเปิด - ปิด'));
    await tester.pumpAndSettle();
    expect(find.text('${pad(6 + altIndex)}:00'), findsOneWidget);
    expect(find.text('${pad(10 + altIndex)}:00'), findsOneWidget);
  });

  testWidgets('the google tab stays off a place with no hours of its own',
      (tester) async {
    const placeUuid = 'cccccccc-dddd-4eee-8fff-000000000000';
    final adapter = FakeAdapter({
      'GET /places/search': [
        const FakeReply(200, [
          {'id': placeUuid, 'mapId': 'map-1', 'name': 'เชียงใหม่'}
        ])
      ],
      'GET /places/$placeUuid': [
        const FakeReply(200, {'externalRef': 'ext-3', 'name': 'เชียงใหม่'}),
      ],
    });
    await _pumpComposer(tester, adapter: adapter);
    await _confirmPlace(tester);
    await tester.pumpAndSettle();

    await _tapSpotOption(tester, find.byTooltip('เวลาที่แนะนำ'));
    expect(find.text('ตามเวลาเปิดจริง'), findsNothing);
  });

  testWidgets('ยกเลิก on an extra leaves the spot as it was', (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.text('Trip Hack'));
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ไปเช้าคนน้อย ไม่ต้องรอคิว'),
        'เปลี่ยนใจ');
    await tester.tap(find.widgetWithText(OutlinedButton, 'ยกเลิก'));
    await tester.pumpAndSettle();

    expect(find.text('เปลี่ยนใจ'), findsNothing);
  });

  testWidgets('the spot extras go up with their section', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await _tapSpotOption(tester, find.text('Trip Hack'));
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ไปเช้าคนน้อย ไม่ต้องรอคิว'),
        'ไปเช้าคนน้อยกว่า');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final section = (adapter.bodyOf('POST /trips/posts')!['contents'] as List)
        .single as Map;
    expect(section['tripHack'], 'ไปเช้าคนน้อยกว่า');
  });

  testWidgets('time and transport ride along on the same section',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await _tapSpotOption(tester, find.byTooltip('เวลาที่แนะนำ'));
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await _tapSpotOption(tester, find.byTooltip('การเดินทาง'));
    await tester.tap(find.text('MRT'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '0'), '100');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final section = (adapter.bodyOf('POST /trips/posts')!['contents'] as List)
        .single as Map;
    // Wall clock, not a timestamp — the post says "we went at six".
    expect(section['visitedAt'], '06:00');
    expect(section['transportModes'], ['MRT']);
    expect(section['transportCost'], 100);
    // A currency only travels with an amount.
    expect(section['transportCurrency'], 'THB');
  });

  testWidgets('Contact sheet joins the phone and website fields into one line',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await _tapSpotOption(tester, find.text('ติดต่อ'));
    expect(find.text('Contact'), findsOneWidget);
    expect(find.text('เบอร์ติดต่อ'), findsOneWidget);
    expect(find.text('เว็บไซต์'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, '085 809 0835'), '081-234-5678');
    await tester.enterText(find.widgetWithText(TextField, 'https://...'),
        'https://facebook.com/onlokyun');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // The stored value stays one joined string; the row just splits it back
    // onto two lines to display.
    expect(find.text('081-234-5678'), findsOneWidget);
    expect(find.text('https://facebook.com/onlokyun'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final section = (adapter.bodyOf('POST /trips/posts')!['contents'] as List)
        .single as Map;
    expect(
        section['contactInfo'], '081-234-5678 · https://facebook.com/onlokyun');
  });

  testWidgets(
      'Contact sheet splits a single existing line back into its own field',
      (tester) async {
    await _pumpComposer(tester);

    await _tapSpotOption(tester, find.text('ติดต่อ'));
    await tester.enterText(
        find.widgetWithText(TextField, '085 809 0835'), '081-234-5678');
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    // Reopening reads the plain phone number back into the phone field, not
    // the website one — it doesn't look like a link, so the website field's
    // hint is still showing rather than the number landing there instead.
    await _tapSpotOption(tester, find.text('081-234-5678'));
    expect(find.widgetWithText(TextField, '081-234-5678'), findsOneWidget);
    expect(find.text('https://...'), findsOneWidget);
  });

  testWidgets('a spot with no extras sends none of their keys', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final section = (adapter.bodyOf('POST /trips/posts')!['contents'] as List)
        .single as Map;
    for (final key in [
      'visitedAt',
      'opensAt',
      'closesAt',
      'transportModes',
      'transportCost',
      'transportCurrency',
      'tripHack',
      'contactInfo'
    ]) {
      expect(section.containsKey(key), isFalse, reason: key);
    }
  });

  testWidgets('a trip reopened from the server restores About trip and extras',
      (tester) async {
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'description': 'ทริปเดินกินย่านเมืองเก่า',
      'budgetLimit': 2000,
      'budgetCurrency': 'THB',
      'contents': [
        {
          'content': 'ตลาดเช้า',
          'visitedAt': '06:00',
          'opensAt': '06:00',
          'closesAt': '14:30',
          'transportModes': ['MRT', 'เดิน'],
          'transportCost': 100,
          'transportCurrency': 'THB',
          'tripHack': 'ไปเช้าคนน้อยกว่า',
        }
      ],
    });
    await _pumpComposer(tester, initialTrip: trip);

    expect(find.text('ทริปเดินกินย่านเมืองเก่า'), findsOneWidget);
    expect(find.text('฿2,000'), findsOneWidget);
    expect(find.text('เวลาที่ไป 6:00 AM'), findsOneWidget);
    expect(find.text('เวลาเปิด / ปิด · 06.00 - 14.30 น.'), findsOneWidget);
    expect(find.text('MRT · เดิน'), findsOneWidget);
    expect(find.text('ค่ารถ · ฿100'), findsOneWidget);
    expect(find.text('ไปเช้าคนน้อยกว่า'), findsOneWidget);
  });

  testWidgets('a custom Trip Activity goes up as customStyles', (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);

    await tester.tap(find.text('Title..'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เพิ่ม'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'เช่น ดำน้ำ'), 'ดำน้ำ');
    await tester.tap(find.widgetWithText(TextButton, 'เพิ่ม'));
    await tester.pumpAndSettle();

    // The new activity joins the built-in ten as a removable chip.
    expect(find.text('ดำน้ำ'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    expect(adapter.bodyOf('POST /trips/posts')!['customStyles'], ['ดำน้ำ']);
  });

  testWidgets('the chosen plan is what goes up as linkedTripId',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
      'GET /trips/mine': [
        FakeReply(200, [
          {
            'id': 'plan-1',
            'title': 'เดินเล่นพระนคร',
            'destination': 'กรุงเทพมหานคร',
            'status': 'draft',
            'schedule': {'durationDays': 1},
            'totalBudget': 0,
            'placeCount': 11,
            'tags': <String>[],
            'isSaved': false,
            'isLiked': false,
            'likeCount': 0,
            'remixCount': 0,
            'createdAt': '2026-09-09T00:00:00.000Z',
            'updatedAt': '2026-09-09T00:00:00.000Z',
          }
        ])
      ],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);

    // "เชื่อมแพลนของฉัน" on the share screen opens the same picker the
    // composer used to open straight off "Next".
    await tester.tap(find.text('เชื่อมแพลนของฉัน'));
    await tester.pumpAndSettle();
    expect(find.text('1 วัน • 11 สถานที่'), findsOneWidget);
    await tester.tap(find.text('เดินเล่นพระนคร'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ตกลง'));
    await tester.pumpAndSettle();

    await _tapShare(tester);
    await _finishPublish(tester);

    expect(adapter.requests.last.data['linkedTripId'], 'plan-1');
  });

  testWidgets('confirming with no plan chosen unlinks rather than staying put',
      (tester) async {
    final adapter = FakeAdapter({
      'POST /trips/posts': [FakeReply(201, createdTripJson())],
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
    });
    await _pumpComposer(tester, adapter: adapter);
    await tester.enterText(find.byType(TextField).first, 'เรื่องแรก');
    await _confirmPlace(tester);
    await _tapNext(tester);
    await _tapShare(tester);
    await _finishPublish(tester);

    final body = adapter.requests.last.data;
    // Explicitly null, not absent: the traveller answered "no plan".
    expect(body.containsKey('linkedTripId'), isTrue);
    expect(body['linkedTripId'], isNull);
  });

  testWidgets('a post reopened with a linked plan remembers it',
      (tester) async {
    final trip = ApiTrip.fromJson({
      ...createdTripJson(),
      'contents': [
        {
          'content': 'เรื่องแรก',
          'location': {'status': 'confirmed', 'name': 'เชียงใหม่'}
        }
      ],
      'linkedTrip': {
        'id': 'plan-1',
        'title': 'เดินเล่นพระนคร',
        'schedule': {'durationDays': 1},
        'placeCount': 11,
      },
    });
    final adapter = FakeAdapter({
      'PUT /trips/posts/trip-new': [FakeReply(200, createdTripJson())],
      // The share screen reads the trip straight back and seeds its own
      // connect-plan state off whatever `linkedTrip` that answers with.
      'GET /trips/trip-new': [
        FakeReply(200, {
          ...createdTripJson(),
          'visibility': 'public',
          'linkedTrip': {
            'id': 'plan-1',
            'title': 'เดินเล่นพระนคร',
            'schedule': {'durationDays': 1},
            'placeCount': 11,
          },
        })
      ],
      // The plan is not in this page of the list, and confirming must still
      // keep it rather than quietly unlinking.
      'GET /trips/mine': [const FakeReply(200, [])],
    });
    await _pumpComposer(tester, adapter: adapter, initialTrip: trip);

    // The share screen opens on the plan already chosen, so sharing without
    // touching "เชื่อมแพลนของฉัน" keeps it.
    await _tapNext(tester);
    expect(find.text('เชื่อมแพลนเดินเล่นพระนคร'), findsOneWidget);
    await _tapShare(tester);
    await _finishPublish(tester);

    expect(adapter.requests.last.data['linkedTripId'], 'plan-1');
  });
}
