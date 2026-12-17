import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/core/api/pluno_api.dart';
import 'package:pluno/core/theme/app_colors.dart';
import 'package:pluno/features/home/presentation/widgets/pun_guide_card.dart';

import 'support/home_feed_fixtures.dart';

/// The colour of the pill wrapped round [label].
/// The fill of the type disc in the cover's top-left corner.
Color typeBadgeColour(WidgetTester tester) {
  final box = tester.widget<Container>(find.byKey(PunGuideCard.typeBadgeKey));
  return (box.decoration! as BoxDecoration).color!;
}

/// The colour filter the disc's glyph is drawn through. `ColorFilter.mode`
/// compares by value, so a test asserts the whole filter rather than trying
/// to read a colour back out of it.
ColorFilter? typeGlyphFilter(WidgetTester tester) {
  return tester
      .widget<SvgPicture>(
        find.descendant(
          of: find.byKey(PunGuideCard.typeBadgeKey),
          matching: find.byType(SvgPicture),
        ),
      )
      .colorFilter;
}

/// Where the disc sits, for the tests that care about the corner it took.
Rect typeBadgeRect(WidgetTester tester) =>
    tester.getRect(find.byKey(PunGuideCard.typeBadgeKey));

Color chipColourOf(WidgetTester tester, String label) {
  final box = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  return (box.decoration! as BoxDecoration).color!;
}

Widget _card(
  TripListItem trip, {
  String? distanceLabel,
  bool featured = false,
  VoidCallback? onSave = _noop,
  VoidCallback? onLike = _noop,
  VoidCallback? onTap = _noop,
  bool? liked,
  bool isMine = false,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 180,
          child: PunGuideCard(
            trip: trip,
            distanceLabel: distanceLabel,
            featured: featured,
            onTap: onTap ?? () {},
            onSave: onSave,
            onLike: onLike,
            liked: liked,
            isMine: isMine,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('the card prints the trip, its creator and its counts',
      (tester) async {
    await tester.pumpWidget(
      _card(
        feedTrip(
          title: 'เที่ยวย่านพระนคร เก็บไฮไลต์ครบ',
          destination: 'Phra Nakhon, Thai',
          durationDays: 1,
          totalBudget: 200,
          creatorName: 'BKKwalker',
          remixCount: 3500,
          likeCount: 2000,
        ),
        distanceLabel: '2.3 Km',
        featured: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('เที่ยวย่านพระนคร เก็บไฮไลต์ครบ'), findsOneWidget);
    expect(find.text('BKKwalker'), findsOneWidget);
    expect(find.text('2.3 Km'), findsOneWidget);
    expect(find.text('Top PunGuide'), findsOneWidget);
    expect(find.text('Phra Nakhon, Thai'), findsOneWidget);
    // The facts line is rich text so its separator can be violet.
    expect(find.textContaining('1 วัน', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('฿200 /คน', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('3.5K'), findsOneWidget);
    expect(find.text('2K'), findsOneWidget);
  });

  testWidgets('no distance means no violet chip, not a guessed one',
      (tester) async {
    await tester.pumpWidget(_card(feedTrip()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Km'), findsNothing);
    // Not featured either, so the badge stays off.
    expect(find.text('Top PunGuide'), findsNothing);
  });

  testWidgets('a far-away distance is never the thing that gets clipped',
      (tester) async {
    // Paris from Bangkok, on the narrowest card the grid ever draws.
    await tester.pumpWidget(
      _card(
        feedTrip(title: 'แผนเที่ยวสายกิน 1 วันในปารีส', destination: 'Paris'),
        distanceLabel: '9,443 Km',
      ),
    );
    await tester.pumpAndSettle();

    final chip = tester.renderObject<RenderParagraph>(
      find.text('9,443 Km'),
    );
    // "9,4…" says less than nothing; the place name beside it gives way
    // instead, and still reads when it does.
    expect(chip.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a row with no cover, schedule, budget or creator still renders',
      (tester) async {
    await tester.pumpWidget(
      _card(
        feedTrip(
          title: 'ทริปที่ยังไม่มีข้อมูลครบ',
          durationDays: null,
          totalBudget: 0,
          coverUrl: null,
          creatorName: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ทริปที่ยังไม่มีข้อมูลครบ'), findsOneWidget);
    expect(find.text('ผู้ใช้ที่ถูกลบ'), findsOneWidget);
    // Neither fact is known, so the line is empty rather than showing zeroes.
    expect(find.textContaining('วัน', findRichText: true), findsNothing);
    expect(find.textContaining('฿', findRichText: true), findsNothing);
  });

  testWidgets('a plan wears the violet accent on its type disc',
      (tester) async {
    await tester.pumpWidget(
      _card(feedTrip(durationDays: 2, totalBudget: 2000),
          distanceLabel: '1 Km'),
    );
    await tester.pumpAndSettle();

    // The disc says it with colour alone now — no word rides beside the
    // glyph, so neither label is anywhere on the card.
    expect(typeBadgeColour(tester), AppColors.cardPlanDisc);
    expect(find.text('แผนทริป'), findsNothing);
    expect(find.text('คู่มือ'), findsNothing);
    // The disc is the last solid violet on a plan; the pill under the photo
    // is the pale blue the rest of the card moved to.
    expect(chipColourOf(tester, '1 Km'), AppColors.cardPlanPill);
    expect(
      tester.widget<Text>(find.text('1 Km')).style!.color,
      AppColors.cardPlanInk,
    );
    // Rendered as rich text so the band can space its own bullet.
    expect(
      find.textContaining('2 วัน', findRichText: true),
      findsOneWidget,
    );
    // The sign sits against the figure: "฿2,000", not "฿ 2,000".
    expect(
      find.textContaining('฿2,000 /คน', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('฿ 2,000', findRichText: true),
      findsNothing,
    );
  });

  testWidgets('a guide wears the lime accent on its type disc', (tester) async {
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(
          feedTripJson(type: 'content', placeCount: 7),
        ),
        distanceLabel: '8.5 Km',
      ),
    );
    await tester.pumpAndSettle();

    expect(typeBadgeColour(tester), AppColors.cardGuideDisc);
    expect(find.text('คู่มือ'), findsNothing);
    expect(find.text('แผนทริป'), findsNothing);
    // The pill is a paler lime than the disc — four surfaces, one family.
    expect(chipColourOf(tester, '8.5 Km'), AppColors.cardGuidePill);
    // Violet on the lime, the same pairing every other lime surface uses.
    expect(
      tester.widget<Text>(find.text('8.5 Km')).style!.color,
      AppColors.cardGuideInk,
    );
    // A guide is measured in places, not days and money.
    expect(
        find.textContaining('7 สถานที่', findRichText: true), findsOneWidget);
  });

  testWidgets('a plan that costs nothing reads ฟรี, not a blank',
      (tester) async {
    await tester.pumpWidget(_card(feedTrip(durationDays: 0, totalBudget: 0)));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('ครึ่งวัน', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('ฟรี / คน', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('the cover carries no bookmark; the tally is the save action',
      (tester) async {
    var saves = 0;
    var opens = 0;
    await tester.pumpWidget(
      _card(
        feedTrip(likeCount: 12),
        onSave: () => saves++,
        onTap: () => opens++,
      ),
    );
    await tester.pumpAndSettle();

    // One bookmark on the card, and it is the one in the counts row.
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bookmark_border));
    await tester.pumpAndSettle();

    expect(saves, 1);
    // The tap stopped at the tally rather than opening the trip behind it.
    expect(opens, 0);
  });

  testWidgets('the counts row is remix, heart then bookmark', (tester) async {
    await tester.pumpWidget(
      _card(feedTrip(likeCount: 12, remixCount: 4)),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.shuffle), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);

    final order = tester
        .widgetList<Icon>(find.byType(Icon))
        .map((icon) => icon.icon)
        .where((icon) => icon != Icons.photo_outlined)
        .toList();
    expect(
      order,
      containsAllInOrder(
        <IconData>[Icons.shuffle, Icons.favorite_border, Icons.bookmark_border],
      ),
    );
  });

  testWidgets('each tally carries its own count', (tester) async {
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(<String, dynamic>{
          ...feedTripJson(likeCount: 12, remixCount: 4),
          'saveCount': 7,
        }),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4'), findsOneWidget);
    // Once: the bookmark used to reprint the likes.
    expect(find.text('12'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('a saved row counts the unsent save, and back down',
      (tester) async {
    TripListItem row({required bool saved}) =>
        TripListItem.fromJson(<String, dynamic>{
          ...feedTripJson(likeCount: 0),
          'saveCount': 7,
          'isSaved': saved,
        });

    // Fetched unsaved, saved since: the ledger's tap moves the number.
    await tester.pumpWidget(_card(row(saved: false).withSaved(true)));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);
    expect(find.byIcon(Icons.bookmark), findsOneWidget);

    await tester.pumpWidget(_card(row(saved: true).withSaved(false)));
    await tester.pumpAndSettle();
    expect(find.text('6'), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
  });

  testWidgets('tapping the heart likes without opening the trip',
      (tester) async {
    var likes = 0;
    var opens = 0;
    await tester.pumpWidget(
      _card(
        feedTrip(likeCount: 12),
        onLike: () => likes++,
        onTap: () => opens++,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.favorite_border));
    await tester.pumpAndSettle();

    expect(likes, 1);
    expect(opens, 0);
  });

  testWidgets('a hearted row fills red and counts the unsent tap',
      (tester) async {
    await tester.pumpWidget(
      _card(feedTrip(likeCount: 12), liked: true),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.favorite_border), findsNothing);
    final heart = tester.widget<Icon>(find.byIcon(Icons.favorite));
    expect(heart.color, AppColors.cardLiked);
    // The row was fetched unliked, so the ledger's tap has to move the number
    // as well as the glyph.
    expect(find.text('13'), findsOneWidget);
  });

  testWidgets('an un-hearted row counts its tap back down', (tester) async {
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(
          <String, dynamic>{...feedTripJson(likeCount: 12), 'isLiked': true},
        ),
        liked: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('11'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
  });

  testWidgets('a saved row shows the filled bookmark', (tester) async {
    await tester.pumpWidget(_card(feedTrip(isSaved: true, likeCount: 3)));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border), findsNothing);
  });

  testWidgets('a zero tally keeps its icon on someone else\'s card',
      (tester) async {
    await tester.pumpWidget(
      _card(feedTrip(likeCount: 0, remixCount: 0)),
    );
    await tester.pumpAndSettle();

    // The icons are the affordance, so they stay; the 0s do not.
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(find.byIcon(Icons.shuffle), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('on my own card a zero tally disappears entirely',
      (tester) async {
    await tester.pumpWidget(
      _card(
        feedTrip(likeCount: 0, remixCount: 0),
        isMine: true,
        onSave: null,
        onLike: null,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.favorite_border), findsNothing);
    expect(find.byIcon(Icons.shuffle), findsNothing);
    expect(find.byIcon(Icons.bookmark_border), findsNothing);
  });

  testWidgets('on my own card a saved count shows as a readout',
      (tester) async {
    var opens = 0;
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(<String, dynamic>{
          ...feedTripJson(likeCount: 0, remixCount: 0),
          'saveCount': 5,
        }),
        isMine: true,
        onSave: null,
        onLike: null,
        onTap: () => opens++,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.bookmark_border));
    await tester.pumpAndSettle();
    expect(opens, 1);
  });

  testWidgets('on my own card a heart that has a number still shows, inert',
      (tester) async {
    var opens = 0;
    await tester.pumpWidget(
      _card(
        feedTrip(likeCount: 9, remixCount: 0),
        isMine: true,
        onSave: null,
        onLike: null,
        onTap: () => opens++,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('9'), findsOneWidget);
    expect(find.byIcon(Icons.shuffle), findsNothing);
    expect(find.byIcon(Icons.bookmark_border), findsNothing);

    // A readout, not a button: the tap falls through to the card itself.
    await tester.tap(find.byIcon(Icons.favorite_border));
    await tester.pumpAndSettle();
    expect(opens, 1);
  });

  testWidgets('my own wall drops the creator row', (tester) async {
    await tester.pumpWidget(
      _card(feedTrip(creatorName: 'makitravels'), isMine: true, onSave: null),
    );
    await tester.pumpAndSettle();

    // They know whose these are; the cover has better uses for the width.
    expect(find.text('makitravels'), findsNothing);
    // The type is still worth saying — it tells their own rows apart.
    expect(typeBadgeColour(tester), AppColors.cardPlanDisc);
  });

  testWidgets('the type disc wears the accent solid, in the top-left corner',
      (tester) async {
    await tester.pumpWidget(_card(feedTrip()));
    await tester.pumpAndSettle();

    // Filled with the accent, and the glyph takes the colour that reads on
    // it. A circle, not the labelled pill it used to be.
    expect(typeBadgeColour(tester), AppColors.cardPlanDisc);
    expect(
      typeGlyphFilter(tester),
      const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    );
    expect(
      (tester
              .widget<Container>(find.byKey(PunGuideCard.typeBadgeKey))
              .decoration! as BoxDecoration)
          .shape,
      BoxShape.circle,
    );

    // Above the creator, and in the left half of the card.
    final card = tester.getRect(find.byType(PunGuideCard));
    final type = typeBadgeRect(tester);
    final creator = tester.getTopLeft(find.text('makitravels'));
    expect(type.top, lessThan(creator.dy));
    expect(type.left - card.left, lessThan(card.width / 2));
  });

  testWidgets('a guide disc is lime with the violet glyph on top',
      (tester) async {
    await tester.pumpWidget(
      _card(TripListItem.fromJson(feedTripJson(type: 'content'))),
    );
    await tester.pumpAndSettle();

    expect(typeBadgeColour(tester), AppColors.cardGuideDisc);
    expect(
      typeGlyphFilter(tester),
      const ColorFilter.mode(AppColors.cardGuideInk, BlendMode.srcIn),
    );
  });

  testWidgets('the Top PunGuide badge takes the corner opposite the type',
      (tester) async {
    await tester.pumpWidget(_card(feedTrip(), featured: true));
    await tester.pumpAndSettle();

    // It rode the cover's bottom line until the facts band took that strip;
    // now it shares the top with the type disc, at the far end.
    final badge = tester.getRect(find.text('Top PunGuide'));
    final type = typeBadgeRect(tester);
    final band = tester.getRect(find.byKey(PunGuideCard.factsBandKey));
    expect((badge.center.dy - type.center.dy).abs(), lessThan(6));
    expect(badge.left, greaterThan(type.right));
    expect(badge.bottom, lessThan(band.top));
  });

  testWidgets('the style chips read the feed\'s Thai tags, not wire values',
      (tester) async {
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(<String, dynamic>{
          ...feedTripJson(),
          // What `GET /trips` actually sends: the labels the chips were
          // picked by, plus whatever was typed into "+ เพิ่ม".
          'tags': <String>['วัฒนธรรม', 'ไนท์ไลฟ์', 'สายมู', 'ช้อปปิ้ง'],
        }),
      ),
    );
    await tester.pumpAndSettle();

    final glyphs = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .map((svg) => (svg.bytesLoader as SvgAssetLoader).assetName)
        .where((name) => name.contains('/styles/'))
        .toList();

    // The first two the app knows a glyph for, in the order they arrived —
    // "สายมู" is free text and has none, and the line has room for two.
    expect(glyphs, <String>[
      'assets/icons/styles/culture.svg',
      'assets/icons/styles/nightlife.svg',
    ]);
  });

  testWidgets('a trip whose tags are all free text wears no chips',
      (tester) async {
    await tester.pumpWidget(
      _card(
        TripListItem.fromJson(<String, dynamic>{
          ...feedTripJson(),
          'tags': <String>['สายมู', 'ถ่ายรูปสวย'],
        }),
      ),
    );
    await tester.pumpAndSettle();

    final glyphs = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .map((svg) => (svg.bytesLoader as SvgAssetLoader).assetName)
        .where((name) => name.contains('/styles/'));

    expect(glyphs, isEmpty);
  });

  testWidgets("someone else's wall keeps the creator row", (tester) async {
    await tester.pumpWidget(_card(feedTrip(creatorName: 'makitravels')));
    await tester.pumpAndSettle();

    expect(find.text('makitravels'), findsOneWidget);
  });
}

void _noop() {}
