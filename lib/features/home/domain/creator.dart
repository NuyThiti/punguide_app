import 'package:flutter/foundation.dart';

import '../../../core/api/pluno_api.dart';

/// Someone whose trips are on the wall, as the "Ai ครีเอเตอร์" rail prints
/// them.
///
/// Derived rather than fetched: the API has no creators endpoint, and
/// `GET /trips` already carries a `creator` on every row. The rail is
/// therefore the people the feed is actually made of, busiest first — the
/// same way [Destination] is the places it is actually about.
@immutable
class Creator {
  const Creator({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.coverImage,
    this.style,
  });

  final String id;
  final String name;

  /// Null while the account has no photo.
  final String? avatarUrl;

  /// A cover from one of their trips, which the card uses as its backdrop.
  final String? coverImage;

  /// What they mostly post about, read off their trips' tags. Null when none
  /// of their tags is a travel style the app knows — the card then leaves the
  /// pill off rather than inventing a label.
  final TravelStyle? style;
}
