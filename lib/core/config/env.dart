import 'package:flutter/foundation.dart';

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

  static const _webUrlDefine = String.fromEnvironment(
    'WEB_URL',
    defaultValue: 'https://mobili.cat',
  );

  /// Adreça de la versió web, per als enllaços compartits (US #290). A la
  /// mateixa web és la que té oberta el navegador.
  static String get webUrl => kIsWeb ? Uri.base.origin : _webUrlDefine;

  /// Base URL of the ICGC geocoder (public Catalan address/place search).
  ///
  /// See <http://www.icgc.cat/ca/Eines-i-visors/Eines/Geocodificador-ICGC>.
  static const icgcGeocoderUrl = String.fromEnvironment(
    'ICGC_GEOCODER_URL',
    defaultValue: 'https://eines.icgc.cat/geocodificador',
  );

  static const _defaultCartoApiKey = 'cb1_4t7o_1_896d8ab340f6de06c15303b4';

  static const _cartoApiKeyDefine = String.fromEnvironment('CARTO_API_KEY');

  /// CARTO Basemaps API key for authorized raster tile requests.
  ///
  /// CARTO ja no serveix teselles sense clau (retorna una imatge amb el text
  /// "API KEY REQUIRED"). Un `CARTO_API_KEY` buit al fitxer de configuració
  /// no ha de desactivar la clau: en aquest cas es fa servir la per defecte.
  static const String cartoApiKey = _cartoApiKeyDefine == ''
      ? _defaultCartoApiKey
      : _cartoApiKeyDefine;

  /// URL template for CARTO Positron no-labels tiles with the API key.
  static String get cartoNoLabelsUrl =>
      'https://{s}.basemaps.cartocdn.com/rastertiles/light_nolabels/'
      '{z}/{x}/{y}.png?key=$cartoApiKey';

  /// El mateix mapa en mode fosc (CARTO Dark Matter sense etiquetes). També
  /// necessita la clau: sense, CARTO retorna "API KEY REQUIRED".
  static String get cartoDarkNoLabelsUrl =>
      'https://{s}.basemaps.cartocdn.com/rastertiles/dark_nolabels/'
      '{z}/{x}/{y}.png?key=$cartoApiKey';

  /// Mapa base segons si l'app és en mode fosc.
  static String cartoTilesUrl({required bool dark}) =>
      dark ? cartoDarkNoLabelsUrl : cartoNoLabelsUrl;
}
