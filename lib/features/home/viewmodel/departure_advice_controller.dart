import 'dart:async';

import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Calcula "a quina hora he de sortir" de l'ubicació actual a un destí
/// (Taiga #28 / #141), a partir dels itineraris de `GET /routes`.
///
/// Guarda les sortides ordenades per hora; la vigent és la primera que encara
/// no s'ha perdut, de manera que en passar l'hora s'hi canvia sola. Cal
/// cridar [tick] de tant en tant (el fa la targeta) per refrescar i tornar a
/// demanar els itineraris, ja que els temps són en temps real.
class DepartureAdviceController extends ChangeNotifier {
  DepartureAdviceController({
    ItinerariesApiService? api,
    DateTime Function()? now,
    this.refreshInterval = const Duration(minutes: 5),
  }) : _api = api ?? ItinerariesApiService(),
       _now = now ?? DateTime.now;

  final ItinerariesApiService _api;
  final DateTime Function() _now;

  /// Cada quant es tornen a demanar els itineraris.
  final Duration refreshInterval;

  /// Si l'origen es mou més que això, es torna a calcular.
  static const double originToleranceMeters = 150;

  LatLng? _origin;
  LatLng? _destination;
  List<DepartureAdvice> _advices = const [];
  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _error;
  DateTime? _lastFetch;
  int _generation = 0;
  bool _disposed = false;

  DateTime now() => _now();

  bool get isLoading => _isLoading;

  /// S'han carregat els itineraris almenys un cop.
  bool get hasLoaded => _hasLoaded;

  /// Missatge d'error per a l'usuari, si l'última petició ha fallat.
  String? get error => _error;

  /// Sortides ordenades per hora de sortida, amb les ja perdudes.
  List<DepartureAdvice> get advices => _advices;

  /// La sortida vigent: la primera que no s'ha perdut. Null si no n'hi ha.
  DepartureAdvice? get current {
    final now = _now();
    for (final advice in _advices) {
      if (advice.statusAt(now) != DepartureStatus.missed) return advice;
    }
    return null;
  }

  /// S'ha deixat enrere alguna sortida perduda abans de la vigent.
  bool get skippedPrevious {
    final advice = current;
    return advice != null && _advices.indexOf(advice) > 0;
  }

  /// Ja no queda cap sortida a què s'arribi (cal recalcular).
  bool get isExhausted => _hasLoaded && _error == null && current == null;

  /// Fixa l'origen i el destí. Només torna a demanar els itineraris si el
  /// destí ha canviat o l'origen s'ha mogut de manera apreciable.
  void setRoute({required LatLng origin, required LatLng destination}) {
    final sameDestination = _destination == destination;
    final previous = _origin;
    final moved =
        previous == null ||
        const Distance().as(LengthUnit.Meter, previous, origin) >
            originToleranceMeters;
    if (sameDestination && !moved) return;

    if (!sameDestination) {
      _advices = const [];
      _hasLoaded = false;
      _error = null;
    }
    _origin = origin;
    _destination = destination;
    // Es pot cridar mentre es construeix un widget: notifiquem després.
    unawaited(Future<void>.microtask(refresh));
  }

  /// Torna a demanar els itineraris. Amb [silent], un error no esborra el
  /// que ja es mostra (és el cas de l'actualització periòdica).
  Future<void> refresh({bool silent = false}) async {
    final origin = _origin;
    final destination = _destination;
    if (origin == null || destination == null) return;

    final generation = ++_generation;
    final requestedAt = _now();
    _lastFetch = requestedAt;
    _isLoading = true;
    if (!silent) _error = null;
    _notify();

    try {
      final itineraries = await _api.fetchItineraries(
        origin: origin,
        destination: destination,
        at: requestedAt,
      );
      if (_disposed || generation != _generation) return;

      _advices = [
        for (final itinerary in itineraries)
          ?DepartureAdvice.fromItinerary(itinerary),
      ]..sort((a, b) => a.leaveAt.compareTo(b.leaveAt));
      _error = null;
      _hasLoaded = true;
    } on Object catch (error) {
      // També errors de tipus en llegir una resposta mal formada: si no, la
      // targeta es quedaria per sempre "Calculant…".
      if (_disposed || generation != _generation) return;
      if (!silent || _advices.isEmpty) {
        // Una resposta il·legible compta com un error de connexió.
        _error = error is ItinerariesException
            ? error.message
            : const ItinerariesException(ItinerariesErrorKind.connection)
                  .message;
        _advices = const [];
      }
    }
    _isLoading = false;
    _notify();
  }

  /// El rellotge ha avançat: refresca la vista i, si fa temps que no es
  /// demanen, torna a calcular.
  void tick() {
    if (_disposed) return;
    final last = _lastFetch;
    if (!_isLoading &&
        _origin != null &&
        last != null &&
        _now().difference(last) >= refreshInterval) {
      unawaited(refresh(silent: true));
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.dispose();
    super.dispose();
  }
}
