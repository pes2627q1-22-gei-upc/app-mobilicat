import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:flutter/foundation.dart';

/// Parades desades de l'usuari, compartides entre la fitxa de parada (el
/// botó d'estrella) i la pestanya Rutes.
class FavouriteStationsStore extends ChangeNotifier {
  FavouriteStationsStore({
    FavouriteStationsApiService? service,
    SessionService? session,
  }) : _service = service ?? FavouriteStationsApiService(),
       _session = session ?? SessionService.instance {
    _wasSignedIn = _session.isSignedIn;
    _session.addListener(_onSessionChanged);
  }

  static final FavouriteStationsStore instance = FavouriteStationsStore();

  final FavouriteStationsApiService _service;
  final SessionService _session;
  late bool _wasSignedIn;
  bool _loaded = false;

  List<FavouriteStation> _stations = [];
  List<FavouriteStation> get stations => List.unmodifiable(_stations);

  /// Parades que s'estan desant o traient (per desactivar el botó).
  final Set<String> _pending = {};

  bool isFavourite(String stationId) =>
      _stations.any((station) => station.stationId == stationId);

  bool isPending(String stationId) => _pending.contains(stationId);

  /// Carrega les parades desades una sola vegada (o de nou amb [force]).
  Future<void> load({bool force = false}) async {
    if (!_session.isSignedIn) {
      _stations = [];
      _loaded = false;
      notifyListeners();
      return;
    }
    if (_loaded && !force) return;

    try {
      _stations = await _service.fetchAll();
      _loaded = true;
      notifyListeners();
    } on FavouriteStationsException catch (error) {
      debugPrint('No s’han pogut carregar les parades desades: $error');
    }
  }

  /// Desa la parada si no ho està, o la treu si ja ho està. Retorna el
  /// missatge per a l'usuari.
  Future<String> toggle({
    required String stationId,
    required String name,
  }) async {
    if (!_session.isSignedIn) {
      return 'Inicia sessió per desar parades.';
    }
    if (_pending.contains(stationId)) return 'Un moment…';

    // Si encara no s'havien carregat, cal saber si ja estava desada.
    await load();

    _pending.add(stationId);
    notifyListeners();
    try {
      if (isFavourite(stationId)) {
        await _service.delete(stationId);
        _stations = [
          for (final station in _stations)
            if (station.stationId != stationId) station,
        ];
        return 'Parada treta de les desades.';
      }

      final saved = await _service.create(stationId: stationId, name: name);
      _stations = [saved, ..._stations];
      return 'Parada desada. La trobaràs a Rutes.';
    } on FavouriteStationsException catch (error) {
      return error.message;
    } finally {
      _pending.remove(stationId);
      notifyListeners();
    }
  }

  void _onSessionChanged() {
    final signedIn = _session.isSignedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    _loaded = false;
    unawaited(load());
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _service.dispose();
    super.dispose();
  }
}
