import '../models/post_draft.dart';

/// The kinds of post the title chips know how to name.
enum TitleSuggestionCategory {
  general,
  cafe,
  restaurant,
  hotel,
  beach,
  mountain,
  temple,
  nature,
  shopping,
  camping,
  attraction,
  trip;

  /// The key under `categories` in `title_suggestions_th.json`.
  String get key => name;
}

/// Maps the place data the post already has to a [TitleSuggestionCategory].
///
/// Reuses what search and the assistant already return — our own
/// `PlaceCategory` wire value, or a Google type string — and only then the
/// place's name, for kinds the API has no category for (วัด, หาด, ดอย …).
/// Nothing here asks the traveller to pick a category.
class TitleCategoryResolver {
  const TitleCategoryResolver();

  static const _byType = <String, TitleSuggestionCategory>{
    'cafe': TitleSuggestionCategory.cafe,
    'coffee_shop': TitleSuggestionCategory.cafe,
    'bakery': TitleSuggestionCategory.cafe,
    'restaurant': TitleSuggestionCategory.restaurant,
    'food': TitleSuggestionCategory.restaurant,
    'meal_takeaway': TitleSuggestionCategory.restaurant,
    'meal_delivery': TitleSuggestionCategory.restaurant,
    'bar': TitleSuggestionCategory.restaurant,
    'hotel': TitleSuggestionCategory.hotel,
    'lodging': TitleSuggestionCategory.hotel,
    'resort': TitleSuggestionCategory.hotel,
    'hostel': TitleSuggestionCategory.hotel,
    'beach': TitleSuggestionCategory.beach,
    'mountain': TitleSuggestionCategory.mountain,
    'hiking_area': TitleSuggestionCategory.mountain,
    'viewpoint': TitleSuggestionCategory.mountain,
    'temple': TitleSuggestionCategory.temple,
    'place_of_worship': TitleSuggestionCategory.temple,
    'buddhist_temple': TitleSuggestionCategory.temple,
    'hindu_temple': TitleSuggestionCategory.temple,
    'church': TitleSuggestionCategory.temple,
    'mosque': TitleSuggestionCategory.temple,
    'shrine': TitleSuggestionCategory.temple,
    'park': TitleSuggestionCategory.nature,
    'national_park': TitleSuggestionCategory.nature,
    'natural_feature': TitleSuggestionCategory.nature,
    'garden': TitleSuggestionCategory.nature,
    'nature': TitleSuggestionCategory.nature,
    'shopping': TitleSuggestionCategory.shopping,
    'shopping_mall': TitleSuggestionCategory.shopping,
    'store': TitleSuggestionCategory.shopping,
    'market': TitleSuggestionCategory.shopping,
    'campground': TitleSuggestionCategory.camping,
    'camping': TitleSuggestionCategory.camping,
    'rv_park': TitleSuggestionCategory.camping,
    'attraction': TitleSuggestionCategory.attraction,
    'tourist_attraction': TitleSuggestionCategory.attraction,
    'museum': TitleSuggestionCategory.attraction,
    'amusement_park': TitleSuggestionCategory.attraction,
    'zoo': TitleSuggestionCategory.attraction,
    'aquarium': TitleSuggestionCategory.attraction,
    'activity': TitleSuggestionCategory.attraction,
  };

  /// Name keywords, checked in order; the first hit wins.
  static final _byName = <(RegExp, TitleSuggestionCategory)>[
    (
      RegExp(r'คาเฟ่|cafe|café|coffee', caseSensitive: false),
      TitleSuggestionCategory.cafe
    ),
    (
      RegExp(r'แคมป์|กางเต็นท์|camp', caseSensitive: false),
      TitleSuggestionCategory.camping
    ),
    (
      RegExp(r'^วัด|วัด|ศาลเจ้า|temple|shrine', caseSensitive: false),
      TitleSuggestionCategory.temple
    ),
    (
      RegExp(r'ทะเล|หาด|เกาะ|beach|island', caseSensitive: false),
      TitleSuggestionCategory.beach
    ),
    (
      RegExp(r'ดอย|ภูเขา|^ภู|จุดชมวิว|mountain|viewpoint',
          caseSensitive: false),
      TitleSuggestionCategory.mountain
    ),
    (
      RegExp(r'น้ำตก|อุทยาน|ป่า|waterfall|national park', caseSensitive: false),
      TitleSuggestionCategory.nature
    ),
    (
      RegExp(r'ร้านอาหาร|restaurant', caseSensitive: false),
      TitleSuggestionCategory.restaurant
    ),
    (
      RegExp(r'โรงแรม|รีสอร์ท|hotel|resort|hostel', caseSensitive: false),
      TitleSuggestionCategory.hotel
    ),
    (
      RegExp(r'ตลาด|ห้าง|market|mall', caseSensitive: false),
      TitleSuggestionCategory.shopping
    ),
  ];

  /// One place. A loose category (attraction, or none) is sharpened by the
  /// name; an unknown one falls back to general.
  TitleSuggestionCategory ofPlace(PostPlace place) {
    final raw = place.category?.trim().toLowerCase() ?? '';
    final typed = _byType[raw];
    if (typed != null && typed != TitleSuggestionCategory.attraction) {
      return typed;
    }
    for (final (pattern, category) in _byName) {
      if (pattern.hasMatch(place.name)) return category;
    }
    return typed ?? TitleSuggestionCategory.general;
  }

  /// The post as a whole:
  /// no places → general; places whose kinds agree → that kind;
  /// places that disagree → trip. Places of unknown kind don't vote.
  TitleSuggestionCategory ofPost(Iterable<PostPlace> places) {
    final kinds = places
        .map(ofPlace)
        .where((kind) => kind != TitleSuggestionCategory.general)
        .toSet();
    if (kinds.isEmpty) return TitleSuggestionCategory.general;
    if (kinds.length == 1) return kinds.single;
    return TitleSuggestionCategory.trip;
  }
}
