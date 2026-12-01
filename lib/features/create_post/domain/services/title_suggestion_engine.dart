import 'dart:convert';

import '../models/post_draft.dart';
import 'title_category_resolver.dart';

/// The parsed `assets/config/title_suggestions_th.json`.
class TitleSuggestionConfig {
  const TitleSuggestionConfig({
    required this.templates,
    this.maxSuggestions = 5,
  });

  factory TitleSuggestionConfig.fromJsonString(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final categories = (json['categories'] as Map?) ?? const {};
    return TitleSuggestionConfig(
      maxSuggestions: (json['maxSuggestions'] as num?)?.toInt() ?? 5,
      templates: {
        for (final entry in categories.entries)
          entry.key as String: [
            for (final template in (entry.value as List? ?? const []))
              if (template is String && template.trim().isNotEmpty)
                template.trim(),
          ],
      },
    );
  }

  /// Category key → templates, best first.
  final Map<String, List<String>> templates;
  final int maxSuggestions;

  List<String> of(TitleSuggestionCategory category) =>
      templates[category.key] ?? const [];
}

/// What the placeholders can be filled with. Null means unknown, and any
/// template that needs it is skipped rather than printed half-filled.
class TitleSuggestionContext {
  const TitleSuggestionContext({this.placeName, this.province, this.district});

  /// Built from the post's places: [placeName] only when there is exactly
  /// one place; [province] / [district] only when every place agrees.
  factory TitleSuggestionContext.fromPlaces(List<PostPlace> places) {
    String? shared(String? Function(PostPlace) read) {
      final values = places
          .map(read)
          .map((v) => v?.trim() ?? '')
          .where((v) => v.isNotEmpty)
          .toSet();
      return values.length == 1 ? values.single : null;
    }

    final name = places.length == 1 ? places.single.name.trim() : '';
    return TitleSuggestionContext(
      placeName: name.isEmpty ? null : name,
      province: shared((p) => p.area),
      district: shared((p) => districtOf(p.address)),
    );
  }

  final String? placeName, province, district;

  String? valueOf(String key) => switch (key) {
        'placeName' => placeName,
        'province' => province,
        'district' => district,
        _ => null,
      };
}

final _district = RegExp(r'(?:เขต|อำเภอ|อ\.)\s*([^\s,]+)');

/// "เขตพระนคร" → "พระนคร", "อำเภอเมืองเชียงใหม่" → "เมืองเชียงใหม่".
String? districtOf(String? address) =>
    address == null ? null : _district.firstMatch(address)?.group(1);

/// Turns a category and what is known about the places into title chips.
///
/// Pure and synchronous — no AI, no network. Category templates come first,
/// then general ones fill the rest; duplicates and templates missing a
/// placeholder value are dropped.
class TitleSuggestionEngine {
  const TitleSuggestionEngine(this.config);

  final TitleSuggestionConfig config;

  static final _placeholder = RegExp(r'\{(\w+)\}');

  List<String> suggest(
    TitleSuggestionCategory category, {
    TitleSuggestionContext context = const TitleSuggestionContext(),
  }) {
    final out = <String>[];
    void addAll(List<String> templates) {
      for (final template in templates) {
        if (out.length >= config.maxSuggestions) return;
        final title = _render(template, context);
        if (title != null && !out.contains(title)) out.add(title);
      }
    }

    addAll(config.of(category));
    if (category != TitleSuggestionCategory.general) {
      addAll(config.of(TitleSuggestionCategory.general));
    }
    return List.unmodifiable(out);
  }

  String? _render(String template, TitleSuggestionContext context) {
    var missing = false;
    final rendered = template.replaceAllMapped(_placeholder, (match) {
      final value = context.valueOf(match.group(1)!)?.trim() ?? '';
      if (value.isEmpty) missing = true;
      return value;
    });
    final title = rendered.replaceAll(RegExp(r'\s+'), ' ').trim();
    return missing || title.isEmpty ? null : title;
  }
}
