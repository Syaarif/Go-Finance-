/// Konfigurasi internal API Key untuk Gemini Vision (scan struk).
/// Tidak disimpan di kode sumber; dibaca saat build/run via `--dart-define=GEMINI_API_KEY=...`.
class GeminiConfig {
  static const String _apiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  static String get apiKey => _apiKey;
}
