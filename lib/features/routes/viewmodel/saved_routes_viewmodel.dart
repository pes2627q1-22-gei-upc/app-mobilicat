import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';
import 'package:flutter/foundation.dart';

enum SavedRoutesStatus { loading, loaded, empty, signedOut, error }

/// Estat de la pantalla de rutes desades (#186).
///
/// Escolta la sessió: en iniciar-la carrega les rutes i en tancar-la les
/// esborra de la memòria. També es refresca quan es desa una ruta nova.
class SavedRoutesViewModel extends ChangeNotifier {
  SavedRoutesViewModel({
    FavouriteRoutesApiService? service,
    SessionService? session,
  }) : _service = service ?? FavouriteRoutesApiService(),
       _ownsService = service == null,
       _session = session ?? SessionService.instance {
    _wasSignedIn = _session.isSignedIn;
    _session.addListener(_onSessionChanged);
    FavouriteRoutesApiService.createdCount.addListener(_onRouteCreated);
  }

  final FavouriteRoutesApiService _service;
  final bool _ownsService;
  final SessionService _session;

  late bool _wasSignedIn;
  bool _disposed = false;

  // Cada càrrega té una versió: les respostes antigues s'ignoren.
  int _loadVersion = 0;

  SavedRoutesStatus _status = SavedRoutesStatus.loading;
  List<FavouriteRoute> _routes = [];
  String? _errorMessage;

  SavedRoutesStatus get status => _status;
  List<FavouriteRoute> get routes => List.unmodifiable(_routes);

  /// Missatge del servei quan [status] és `error`.
  String? get errorMessage => _errorMessage;

  /// Carrega les rutes mostrant l'indicador de càrrega.
  Future<void> load() async {
    await _fetch(showLoading: true);
  }

  /// Torna a carregar les rutes sense amagar la llista. Retorna el missatge
  /// d'error si falla i ja hi havia rutes a la pantalla (si no, l'error es
  /// mostra a pantalla completa).
  Future<String?> refresh() => _fetch(showLoading: false);

  Future<String?> _fetch({required bool showLoading}) async {
    final version = ++_loadVersion;

    if (!_session.isSignedIn) {
      _routes = [];
      _errorMessage = null;
      _setStatus(SavedRoutesStatus.signedOut);
      return null;
    }

    if (showLoading || _routes.isEmpty) {
      _setStatus(SavedRoutesStatus.loading);
    }

    try {
      final routes = await _service.fetchAll();
      if (_disposed || version != _loadVersion) return null;
      _routes = routes;
      _errorMessage = null;
      _setStatus(
        routes.isEmpty ? SavedRoutesStatus.empty : SavedRoutesStatus.loaded,
      );
      return null;
    } on FavouriteRoutesException catch (error) {
      if (_disposed || version != _loadVersion) return null;
      if (_routes.isNotEmpty && !showLoading) {
        _setStatus(SavedRoutesStatus.loaded);
        return error.message;
      }
      _routes = [];
      _errorMessage = error.message;
      _setStatus(SavedRoutesStatus.error);
      return null;
    }
  }

  /// Canvia el nom d'una ruta (PATCH només amb `name`). Retorna el missatge
  /// d'error, o null si ha anat bé.
  Future<String?> rename(String favouriteRouteId, String name) async {
    try {
      final updated = await _service.update(favouriteRouteId, name: name);
      if (_disposed) return null;
      _routes = [
        for (final route in _routes)
          if (route.favouriteRouteId == favouriteRouteId) updated else route,
      ];
      notifyListeners();
      return null;
    } on FavouriteRoutesException catch (error) {
      return error.message;
    }
  }

  /// Esborra una ruta: la treu de la llista de seguida i la torna a posar al
  /// mateix lloc si el servidor ho rebutja. Retorna el missatge d'error, o
  /// null si ha anat bé.
  Future<String?> delete(String favouriteRouteId) async {
    final index = _routes.indexWhere(
      (route) => route.favouriteRouteId == favouriteRouteId,
    );
    if (index < 0) return null;

    final removed = _routes[index];
    _routes = [..._routes]..removeAt(index);
    _setStatus(
      _routes.isEmpty ? SavedRoutesStatus.empty : SavedRoutesStatus.loaded,
    );

    try {
      await _service.delete(favouriteRouteId);
      return null;
    } on FavouriteRoutesException catch (error) {
      if (!_disposed) {
        _routes = [..._routes]..insert(index.clamp(0, _routes.length), removed);
        _setStatus(SavedRoutesStatus.loaded);
      }
      return error.message;
    }
  }

  void _onSessionChanged() {
    final signedIn = _session.isSignedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    if (!signedIn) FavouriteRoutesApiService.clearLocal();
    unawaited(load());
  }

  void _onRouteCreated() {
    if (_session.isSignedIn) unawaited(refresh());
  }

  void _setStatus(SavedRoutesStatus status) {
    if (_disposed) return;
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    FavouriteRoutesApiService.createdCount.removeListener(_onRouteCreated);
    if (_ownsService) _service.dispose();
    super.dispose();
  }
}
