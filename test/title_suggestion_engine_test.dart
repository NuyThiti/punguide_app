import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pluno/features/create_post/domain/models/post_draft.dart';
import 'package:pluno/features/create_post/domain/services/title_category_resolver.dart';
import 'package:pluno/features/create_post/domain/services/title_suggestion_engine.dart';

PostPlace _place(String name, {String? category, String? area, String? address}) =>
    PostPlace(
        id: name, name: name, category: category, area: area, address: address);

typedef C = TitleSuggestionCategory;

void main() {
  final engine = TitleSuggestionEngine(TitleSuggestionConfig.fromJsonString(
      File('assets/config/title_suggestions_th.json').readAsStringSync()));
  const resolver = TitleCategoryResolver();

  group('resolver', () {
    test('no places, or places of unknown kind, are General', () {
      expect(resolver.ofPost(const []), C.general);
      expect(resolver.ofPost([_place('บ้านเพื่อน', category: 'xyz')]),
          C.general);
    });

    test('one place uses its own kind', () {
      expect(resolver.ofPost([_place('A', category: 'cafe')]), C.cafe);
      expect(resolver.ofPost([_place('B', category: 'restaurant')]),
          C.restaurant);
      expect(resolver.ofPost([_place('C', category: 'lodging')]), C.hotel);
    });

    test('a loose category is sharpened by the name', () {
      expect(resolver.ofPlace(_place('วัดพระแก้ว', category: 'attraction')),
          C.temple);
      expect(resolver.ofPlace(_place('หาดป่าตอง')), C.beach);
      expect(resolver.ofPlace(_place('ดอยอินทนนท์')), C.mountain);
      expect(resolver.ofPlace(_place('Grand Palace', category: 'attraction')),
          C.attraction);
    });

    test('agreeing places keep the kind; disagreeing ones are a Trip', () {
      expect(
          resolver.ofPost([
            _place('A', category: 'cafe'),
            _place('B', category: 'cafe'),
          ]),
          C.cafe);
      expect(
          resolver.ofPost([
            _place('A', category: 'cafe'),
            _place('B', category: 'hotel'),
          ]),
          C.trip);
    });
  });

  group('engine', () {
    test('every category gives 3–5 distinct, complete titles', () {
      for (final category in C.values) {
        final titles = engine.suggest(category);
        expect(titles.length, inInclusiveRange(3, 5), reason: category.name);
        expect(titles.toSet(), hasLength(titles.length));
        expect(titles.any((t) => t.contains('{') || t.contains('}')),
            isFalse);
      }
    });

    test('category titles come before General ones', () {
      final titles = engine.suggest(C.cafe);
      expect(titles.first, 'คาเฟ่ลับที่อยากบอกต่อ');
    });

    test('placeholders fill from the places, or the template is skipped', () {
      final one = TitleSuggestionContext.fromPlaces([
        _place('Akha Ama',
            area: 'เชียงใหม่', address: 'ถ. ราชดำเนิน อำเภอเมืองเชียงใหม่'),
      ]);
      expect(one.district, 'เมืองเชียงใหม่');
      final titles = engine.suggest(C.cafe, context: one);
      expect(titles, contains('แจกพิกัดคาเฟ่เชียงใหม่'));
      expect(titles, contains('รีวิวAkha Ama'));

      // Two places: no single {placeName}, and differing provinces.
      final two = TitleSuggestionContext.fromPlaces(
          [_place('A', area: 'เชียงใหม่'), _place('B', area: 'ลำปาง')]);
      expect(two.placeName, isNull);
      expect(two.province, isNull);
      expect(engine.suggest(C.trip, context: two),
          everyElement(isNot(contains('เชียงใหม่'))));
    });
  });
}
