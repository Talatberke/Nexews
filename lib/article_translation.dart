import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';

Future<Map<String, dynamic>> translateArticle(
    Map<String, dynamic> article, String target) async {
  final identifier = LanguageIdentifier(confidenceThreshold: 0.4);
  try {
    final text = '${article['title'] ?? ''}. ${article['summary'] ?? ''}';
    final code = await identifier.identifyLanguage(text);
    final source = BCP47Code.fromRawValue(code);
    final destination = BCP47Code.fromRawValue(target);
    if (source == null || destination == null) {
      throw Exception('Kaynak dil belirlenemedi.');
    }
    if (source == destination) return article;
    final manager = OnDeviceTranslatorModelManager();
    for (final language in [source, destination]) {
      if (language == TranslateLanguage.english) continue;
      if (!await manager.isModelDownloaded(language.bcpCode)) {
        final downloaded = await manager.downloadModel(language.bcpCode);
        if (!downloaded) throw Exception('Dil modeli indirilemedi.');
      }
    }
    final translator =
        OnDeviceTranslator(sourceLanguage: source, targetLanguage: destination);
    try {
      final result = Map<String, dynamic>.from(article);
      for (final field in ['title', 'summary', 'why']) {
        final value = result[field];
        if (value is String && value.isNotEmpty) {
          result[field] = await translator.translateText(value);
        }
      }
      return result;
    } finally {
      await translator.close();
    }
  } finally {
    await identifier.close();
  }
}
