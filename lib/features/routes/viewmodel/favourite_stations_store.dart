import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';
import 'package:flutter/foundation.dart';

/// Parades desades de l'usuari, compartides entre la fitxa de parada (el
/// botó del punt de llibre) i la pestanya Rutes.
class FavouriteStationsStore extends ChangeNotifier {
  FavouriteStationsStore({
    FavouriteStationsApiService? service,
    SessionService? session,
  }) : _service = service ?? FavouriteStationsApiService(),
       _session = session ?? SessionService.instance {
    _wasSignedIn = _session.isSignedIn;
    _session.addListener(_onSessionChanged);
  }

  /// Instància de l'app. Es pot substituir als tests.
  static FavouriteStationsStore instance = FavouriteStationsStore();

  final FavouriteStationsApiService _service;
  final SessionService _session;
  late bool _wasSignedIn;
  bool _loaded = false;
  bool _loadFailed = false;

  /// L'última càrrega ha fallat (no és el mateix que no tenir parades). Es
  /// posa a fals quan una càrrega té èxit o es canvia de sessió.
  bool get loadFailed => _loadFailed;

  /// Canvia amb cada inici o tancament de sessió: el que acaba després d'un
  /// canvi de compte ja no és d'aquest usuari i es descarta.
  int _epoch = 0;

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
      // Només s'avisa si hi havia alguna cosa: una fitxa que es munta sense
      // sessió no ha de notificar enmig de la construcció.
      final changed = _stations.isNotEmpty || _loaded || _loadFailed;
      _stations = [];
      _loaded = false;
      _loadFailed = false;
      if (changed) notifyListeners();
      return;
    }
    if (_loaded && !force) return;

    final epoch = _epoch;
    try {
      final fetched = await _service.fetchAll();
      if (epoch != _epoch) return;
      _stations = fetched;
      _loaded = true;
      _loadFailed = false;
      notifyListeners();
    } on FavouriteStationsException catch (error) {
      debugPrint('No s’han pogut carregar les parades desades: $error');
      if (epoch == _epoch) {
        _loadFailed = true;
        notifyListeners();
      }
    }
  }

  /// Desa la parada si no ho està, o la treu si ja ho està. El canvi es veu
  /// d'immediat i es desfà si la petició falla. Retorna el missatge per a
  /// l'usuari.
  Future<String> toggle({
    required String stationId,
    required String name,
  }) async {
    final failure = tr('No s’ha pogut desar el canvi. Torna-ho a provar.');
    if (!_session.isSignedIn) {
      return tr('Inicia sessió per desar parades.');
    }
    if (_pending.contains(stationId)) return tr('Un moment…');

    _pending.add(stationId);
    notifyListeners();
    try {
      // Si encara no s'havien carregat, cal saber si ja estava desada.
      final epoch = _epoch;
      await load();
      if (epoch != _epoch) {
        return tr('Has canviat de compte. Torna-ho a provar.');
      }
      if (!_session.isSignedIn) return tr('Inicia sessió per desar parades.');

      final index = _stations.indexWhere(
        (station) => station.stationId == stationId,
      );
      final removed = index == -1 ? null : _stations[index];

      if (removed != null) {
        _stations = [
          for (final station in _stations)
            if (station.stationId != stationId) station,
        ];
        notifyListeners();
        try {
          await _service.delete(stationId);
          return tr('Parada treta de les desades.');
        } on Object catch (error) {
          if (epoch == _epoch) {
            final others = [..._stations];
            _stations = others..insert(index.clamp(0, others.length), removed);
          }
          return _messageOf(error, failure);
        }
      }

      // Marcador provisional fins que arribi la parada del servidor.
      _stations = [
        FavouriteStation(stationId: stationId, name: name),
        ..._stations,
      ];
      notifyListeners();
      try {
        final saved = await _service.create(stationId: stationId, name: name);
        if (epoch == _epoch) _stations = _withStation(saved);
        return tr('Parada desada. La trobaràs a Rutes.');
      } on Object catch (error) {
        if (epoch == _epoch) {
          _stations = [
            for (final station in _stations)
              if (station.stationId != stationId) station,
          ];
        }
        return _messageOf(error, failure);
      }
    } finally {
      _pending.remove(stationId);
      notifyListeners();
    }
  }

  String _messageOf(Object error, String fallback) {
    if (error is FavouriteStationsException) return error.message;
    debugPrint('No s’ha pogut canviar la parada desada: $error');
    return fallback;
  }

  /// La llista amb [saved] al lloc del marcador provisional (o al principi,
  /// si una recàrrega l'ha fet desaparèixer).
  List<FavouriteStation> _withStation(FavouriteStation saved) {
    final index = _stations.indexWhere(
      (station) => station.stationId == saved.stationId,
    );
    if (index == -1) return [saved, ..._stations];
    return [..._stations]..[index] = saved;
  }

  void _onSessionChanged() {
    final signedIn = _session.isSignedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    _epoch++;
    _loaded = false;
    _loadFailed = false;
    unawaited(load());
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _service.dispose();
    super.dispose();
  }
}
