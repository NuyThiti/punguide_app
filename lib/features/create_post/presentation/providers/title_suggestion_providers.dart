import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/services/title_suggestion_engine.dart';

const titleSuggestionsAsset = 'assets/config/title_suggestions_th.json';

/// The title templates, read from the bundle once per app run and kept —
/// a plain (non-autoDispose) provider is the cache.
final titleSuggestionEngineProvider =
    FutureProvider<TitleSuggestionEngine>((ref) async {
  final source = await rootBundle.loadString(titleSuggestionsAsset);
  return TitleSuggestionEngine(TitleSuggestionConfig.fromJsonString(source));
});
