/// Global environment configuration loaded via `--dart-define-from-file`.
abstract final class Env {
  /// Base API URL for backend services.
  static const apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:3000',
  );

  /// CARTO Basemaps API key for authorized raster tile requests.
  static const cartoApiKey = String.fromEnvironment(
    'CARTO_API_KEY',
    defaultValue: 'cb1_4t7o_1_896d8ab340f6de06c15303b4',
  );

  /// URL template for CARTO Positron no-labels tiles with the API key.
  static String get cartoNoLabelsUrl {
    if (cartoApiKey.isEmpty) {
      return 'https://{s}.basemaps.cartocdn.com/light_nolabels/'
          '{z}/{x}/{y}.png';
    }
    return 'https://{s}.basemaps.cartocdn.com/rastertiles/light_nolabels/'
        '{z}/{x}/{y}.png?key=$cartoApiKey';
  }
}
