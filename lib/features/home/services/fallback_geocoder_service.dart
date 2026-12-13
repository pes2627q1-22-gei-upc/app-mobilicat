import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/services/api_geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Cerca de llocs de l'app: el nostre backend amb la sessió iniciada, i
/// l'ICGC per als convidats o quan el backend falla (TG-344).
///
/// Després d'un error, el backend es deixa descansar [apiRetryDelay]: així
/// l'usuari no espera el temps màxim a cada text que escriu.
class FallbackGeocoderService implements GeocoderService {
  FallbackGeocoderService({
    GeocoderService? api,
    GeocoderService? icgc,
    SessionService? session,
    DateTime Function()? now,
  }) : _session = session ?? SessionService.instance,
       _api = api ?? ApiGeocoderService(session: session),
       _icgc = icgc ?? IcgcGeocoderService(),
       _now = now ?? DateTime.now;

  final SessionService _session;
  final GeocoderService _api;
  final GeocoderService _icgc;
  final DateTime Function() _now;

  /// El límit de peticions més llarg del backend és per minut.
  static const Duration apiRetryDelay = Duration(minutes: 1);

  DateTime? _apiPausedUntil;

  Future<bool> _canUseApi(String text) async {
    final pausedUntil = _apiPausedUntil;
    if (pausedUntil != null && _now().isBefore(pausedUntil)) return false;
    if (!ApiGeocoderService.acceptsText(text)) return false;
    return await _session.accessToken != null;
  }

  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) async {
    if (await _canUseApi(text)) {
      try {
        return await _api.autocomplete(text, near: near);
      } on Object catch (error) {
        debugPrint('Cerca de llocs amb l’ICGC, l’API ha fallat: $error');
        // Un 400 és d'aquest text: el següent pot anar bé.
        if (error is! ApiGeocoderException || error.statusCode != 400) {
          _apiPausedUntil = _now().add(apiRetryDelay);
        }
      }
    }
    return await _icgc.autocomplete(text, near: near);
  }

  @override
  void dispose() {
    _api.dispose();
    _icgc.dispose();
  }
}
