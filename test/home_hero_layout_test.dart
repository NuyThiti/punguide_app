import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/home/presentation/widgets/home_hero.dart';
import 'package:pluno/features/paigun/domain/nearby_trip.dart';
import 'package:pluno/features/paigun/presentation/widgets/paigun_header.dart';

/// The hero on a phone, with the status-bar inset the mock was measured on.
Widget _hero({double topInset = 59}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(padding: EdgeInsets.only(top: topInset)),
      child: Scaffold(
        body: Column(
          children: [
            HomeHero(
              address: 'เขตพระนคร กรุงเทพ 10200',
              onLocation: () {},
              onSearch: () {},
              onNotifications: () {},
            ),
          ],
        ),
      ),
    ),
  );
}

void _phone(WidgetTester tester, {double width = 402}) {
  tester.view.physicalSize = Size(width * 3, 874 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the header keeps the mock\'s share of the screen',
      (tester) async {
    _phone(tester);

    await tester.pumpWidget(_hero());
    await tester.pumpAndSettle();

    final hero = tester.getSize(find.byType(HomeHero));
    // Within a point: the mock is a 924px-wide board, so a point here is a
    // little over two pixels there, and its edges are no sharper than that.
    expect(
      hero.height,
      closeTo(homeHeaderRatio * hero.width, 1),
      reason: 'header ${hero.height} of ${hero.width}',
    );
  });

  testWidgets('a taller status bar makes a taller header, not a tighter one',
      (tester) async {
    _phone(tester);

    await tester.pumpWidget(_hero(topInset: 59));
    await tester.pumpAndSettle();
    final short = tester.getSize(find.byType(HomeHero)).height;

    await tester.pumpWidget(_hero(topInset: 71));
    await tester.pumpAndSettle();
    final tall = tester.getSize(find.byType(HomeHero)).height;

    // The inset belongs to the device and cannot be given back, so the
    // header's own run stays put and the whole grows by exactly that much.
    expect(tall - short, 12);
  });

  testWidgets('the ไปกัน header keeps the same share as Home\'s',
      (tester) async {
    _phone(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 59)),
          child: Scaffold(
            body: Column(
              children: [
                PaigunHeader(
                  origin: const PaigunOrigin(
                    label: 'ตำแหน่งของฉัน',
                    address: 'เขตพระนคร กรุงเทพ 10200',
                    latitude: 13.7563,
                    longitude: 100.4930,
                  ),
                  onBack: () {},
                  onEditLocation: () {},
                  query: '',
                  onSearch: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The board carries a back disc where Home carries a bell and a search
    // box that submits rather than opens — but the two are one header, so
    // they come to the same share of the screen.
    final header = tester.getSize(find.byType(PaigunHeader));
    expect(
      header.height,
      closeTo(homeHeaderRatio * header.width, 1),
      reason: 'header ${header.height} of ${header.width}',
    );
    expect(tester.takeException(), isNull);
  });
}
