import 'package:flutter/services.dart' show rootBundle;

// Build-time environment. Override with --dart-define; defaults point at prod.
class Env {
  static const _apiBaseDefine = String.fromEnvironment('API_BASE');

  static const _apiRootDefine = String.fromEnvironment('API_ROOT');
  static const _viewerBaseDefine = String.fromEnvironment('VIEWER_BASE');
  static const _supabaseUrlDefine = String.fromEnvironment('SUPABASE_URL');
  static const _supabaseAnonKeyDefine = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const _spatialAiEnabledDefine = String.fromEnvironment(
    'SPATIAL_AI_ENABLED',
  );
  static const _captureLabDefine = String.fromEnvironment('CAPTURE_LAB');
  static const _guidedCaptureDefine = String.fromEnvironment('GUIDED_CAPTURE');

  static Map<String, String>? _fileValues;

  /// Read the optional bundled `.env` asset. Missing assets are valid in tests
  /// and old builds, so they leave the compile-time defaults in place.
  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('.env');
      final values = <String, String>{};
      for (final line in raw.split('\n')) {
        final value = line.trim();
        if (value.isEmpty || value.startsWith('#')) continue;
        final separator = value.indexOf('=');
        if (separator <= 0) continue;
        values[value.substring(0, separator).trim()] = value
            .substring(separator + 1)
            .trim();
      }
      _fileValues = values;
    } catch (_) {
      _fileValues = const {};
    }
  }

  static String _resolve(String define, String key, String fallback) =>
      define.isNotEmpty ? define : (_fileValues?[key] ?? fallback);

  static String get apiBase =>
      _resolve(_apiBaseDefine, 'API_BASE', 'https://api.360ghar.com/api/v1');

  /// Root of the API host (share links live at /v/{code}, not under /api/v1).
  /// `API_ROOT` when set, else [apiBase] without `/api/v1`, so a build that
  /// overrides only `API_BASE` (staging) never builds links to production. A
  /// release build must name the same host as the backend's `PUBLIC_BASE_URL`,
  /// because the backend renders the QR code with that host.
  static String get apiRoot => _apiRootDefine.isNotEmpty
      ? _apiRootDefine
      : _resolve(
          '',
          'API_ROOT',
          apiBase.replaceFirst(RegExp(r'/api/v1/?$'), ''),
        );

  static String get viewerBase =>
      _resolve(_viewerBaseDefine, 'VIEWER_BASE', 'https://tours.360ghar.com');

  static String get supabaseUrl =>
      _resolve(_supabaseUrlDefine, 'SUPABASE_URL', '');
  static String get supabaseAnonKey =>
      _resolve(_supabaseAnonKeyDefine, 'SUPABASE_ANON_KEY', '');

  static bool get spatialAiEnabled =>
      _resolve(_spatialAiEnabledDefine, 'SPATIAL_AI_ENABLED', 'false') ==
      'true';

  /// Shows the Capture lab (tours v2 WS1 M1.0 dev tool) in release builds.
  /// Debug builds always show it.
  static bool get captureLab =>
      _resolve(_captureLabDefine, 'CAPTURE_LAB', 'false') == 'true';

  /// Kill switch of the guided capture (tours v2 WS1 M1.1). `/capture`
  /// opens the legacy capture screen when this is false. Only the value
  /// `false` turns it off; the default is on. Read it only through
  /// `guidedCaptureEnabledProvider`, so tests can override it.
  static bool get guidedCapture =>
      _resolve(_guidedCaptureDefine, 'GUIDED_CAPTURE', 'true') != 'false';

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
