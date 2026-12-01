import '../../network/api_client.dart';
import '../models/json.dart';

/// What `POST /ai/title-suggestions` answered.
class TitleSuggestions {
  const TitleSuggestions({required this.suggestions, this.source});

  factory TitleSuggestions.fromJson(Map<String, dynamic> json) =>
      TitleSuggestions(
        suggestions: [
          for (final item in (json['suggestions'] as List?) ?? const [])
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ],
        source: json['source'] as String?,
      );

  /// 1–5 distinct names, each at most 80 characters.
  final List<String> suggestions;

  /// `ai`, `mixed` or `rule` — analytics only, never shown.
  final String? source;
}

/// Small AI helpers that write nothing to the database.
class AiApi {
  const AiApi(this._client);

  final PlunoApiClient _client;

  /// Post names for [location], 1–5 of them.
  ///
  /// The server falls back to rule-based names when the model is down, so a
  /// 200 always carries usable names; only 400 / 401 / 429 can fail. 429 is
  /// 60 calls an hour per account, so never call this while typing.
  /// The body is `forbidNonWhitelisted`: unset fields are left out, not null.
  Future<TitleSuggestions> titleSuggestions({
    required String location,
    String postType = 'travel',
    String? category,
    String? description,
    int maxSuggestions = 3,
  }) async {
    final place = location.trim();
    if (place.isEmpty) {
      throw const FormatException('ต้องมีสถานที่ก่อนขอชื่อโพสต์');
    }
    String clip(String value, int max) =>
        value.length > max ? value.substring(0, max) : value;
    final about = description?.trim() ?? '';
    final kind = category?.trim() ?? '';
    final body = await _client.post<Map<String, dynamic>>(
      '/ai/title-suggestions',
      body: {
        'location': clip(place, 100),
        'postType': clip(postType, 50),
        if (kind.isNotEmpty) 'category': clip(kind, 50),
        if (about.isNotEmpty) 'description': clip(about, 500),
        'maxSuggestions': maxSuggestions.clamp(1, 5),
      },
    );
    return TitleSuggestions.fromJson(Json.asMap(body));
  }
}
