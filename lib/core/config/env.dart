/// Global environment configuration loaded via `--dart-define-from-file`.
abstract final class Env {
  /// Base API URL for backend services.
  ///
  /// Defaults to the deployed API, so the app works with real data without
  /// running the backend locally. Set `API_URL` to use another backend.
  static const apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://api.mobili.cat',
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
