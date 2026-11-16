import 'dart:async';

import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Estat del planificador origen → destí (Taiga #83).
///
/// Funciona com a Google Maps: en obrir-lo, l'origen és la ubicació actual i
/// es pot canviar escrivint, triant una parada o seleccionant un punt al mapa.
class RoutePlannerViewModel extends ChangeNotifier {
  RoutePlannerViewModel({
    RouteOptionsService? optionsService,
    GeocoderService? geocoder,
  }) : _optionsService = optionsService ?? const EstimatedRouteOptionsService(),
       _geocoder = geocoder ?? IcgcGeocoderService(),
       _ownsGeocoder = geocoder == null;

  final RouteOptionsService _optionsService;
  final GeocoderService _geocoder;
  final bool _ownsGeocoder;

  /// Mínim de lletres abans de consultar el geocodificador.
  static const int minPlaceQueryLength = 3;

  /// Espera entre tecles abans de cercar, per no fer una petició per lletra.
  static const Duration placeSearchDelay = Duration(milliseconds: 300);

  static const String placeSearchErrorMessage =
      'No s’han pogut cercar adreces. Comprova la connexió.';

  static const int maxStopSuggestions = 6;
  static const String optionsErrorMessage =
      'No s’han pogut calcular les opcions del trajecte.';

  bool _disposed = false;
  bool _isOpen = false;
  PlannerPlace? _origin;
  PlannerPlace? _destination;
  PlannerField? _editingField;
  PlannerField? _pickingField;
  String _query = '';
  List<RouteOption> _options = [];
  bool _isLoadingOptions = false;
  String? _optionsError;

  // Cada càlcul té una versió: les respostes antigues s'ignoren.
  int _optionsRequestVersion = 0;

  List<PlannerPlace> _placeSuggestions = [];
  bool _isSearchingPlaces = false;
  String? _placeSearchError;
  Timer? _placeSearchTimer;
  int _placeSearchVersion = 0;

  bool get isOpen => _isOpen;
  PlannerPlace? get origin => _origin;
  PlannerPlace? get destination => _destination;

  /// Camp on l'usuari està escrivint, si n'hi ha cap.
  PlannerField? get editingField => _editingField;

  /// Camp que l'usuari està triant movent el mapa, si n'hi ha cap.
  PlannerField? get pickingField => _pickingField;
  bool get isPickingOnMap => _pickingField != null;

  String get query => _query;
  List<RouteOption> get options => List.unmodifiable(_options);
  bool get isLoadingOptions => _isLoadingOptions;
  String? get optionsError => _optionsError;

  /// Llocs reals (adreces, carrers, municipis...) que coincideixen amb el text.
  List<PlannerPlace> get placeSuggestions =>
      List.unmodifiable(_placeSuggestions);
  bool get isSearchingPlaces => _isSearchingPlaces;
  String? get placeSearchError => _placeSearchError;

  bool get hasBothEnds => _origin != null && _destination != null;

  /// Es mostren les opcions quan hi ha origen i destí i no s'està editant.
  bool get showsOptions =>
      _isOpen && hasBothEnds && _editingField == null && !isPickingOnMap;

  /// Obre el planificador amb la ubicació actual com a origen.
  void open({LatLng? currentLocation}) {
    if (_disposed) return;

    _isOpen = true;
    if (_origin == null && currentLocation != null) {
      _origin = PlannerPlace.currentLocation(currentLocation);
    }
    _editingField = _destination == null ? PlannerField.destination : null;
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// Obre el planificador amb un destí ja triat (p. ex. pitjant el mapa).
  void openWithDestination(
    PlannerPlace destination, {
    LatLng? currentLocation,
  }) {
    if (_disposed) return;

    _isOpen = true;
    _destination = destination;
    if (_origin == null && currentLocation != null) {
      _origin = PlannerPlace.currentLocation(currentLocation);
    }
    _editingField = null;
    _pickingField = null;
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// Actualitza l'origen quan arriba (o canvia) la posició GPS.
  ///
  /// Només substitueix un origen buit o que ja era la ubicació actual.
  void updateCurrentLocation(LatLng location) {
    if (_disposed || !_isOpen) return;

    final current = _origin;
    if (current != null && current.kind != PlaceKind.currentLocation) return;
    if (current?.point == location) return;

    _origin = PlannerPlace.currentLocation(location);
    _refreshOptions();
  }

  void startEditing(PlannerField field) {
    if (_disposed || _editingField == field) return;

    _editingField = field;
    _pickingField = null;
    _query = '';
    _resetPlaceSearch();
    notifyListeners();
  }

  void stopEditing() {
    if (_disposed || _editingField == null) return;

    _editingField = null;
    _query = '';
    _resetPlaceSearch();
    notifyListeners();
  }

  void updateQuery(String query) {
    if (_disposed || query == _query) return;

    _query = query;
    _schedulePlaceSearch();
    notifyListeners();
  }

  /// Cerca predictiva: espera que l'usuari pari d'escriure i consulta el
  /// geocodificador. Les respostes d'un text anterior s'ignoren.
  void _schedulePlaceSearch() {
    _placeSearchTimer?.cancel();
    final version = ++_placeSearchVersion;
    final text = _query.trim();

    if (text.length < minPlaceQueryLength) {
      _placeSuggestions = [];
      _isSearchingPlaces = false;
      _placeSearchError = null;
      return;
    }

    _isSearchingPlaces = true;
    _placeSearchError = null;
    _placeSearchTimer = Timer(placeSearchDelay, () {
      if (_disposed || version != _placeSearchVersion) return;
      unawaited(_searchPlaces(text, version));
    });
  }

  Future<void> _searchPlaces(String text, int version) async {
    try {
      final places = await _geocoder.autocomplete(text);
      if (_disposed || version != _placeSearchVersion) return;
      _placeSuggestions = places;
      _placeSearchError = null;
    } on Object catch (error) {
      if (_disposed || version != _placeSearchVersion) return;
      debugPrint('Error cercant adreces: $error');
      _placeSuggestions = [];
      _placeSearchError = placeSearchErrorMessage;
    }
    _isSearchingPlaces = false;
    notifyListeners();
  }

  void _resetPlaceSearch() {
    _placeSearchTimer?.cancel();
    ++_placeSearchVersion;
    _placeSuggestions = [];
    _isSearchingPlaces = false;
    _placeSearchError = null;
  }

  /// Assigna un lloc al camp que s'està editant (per defecte, el destí).
  void selectPlace(PlannerPlace place) {
    if (_disposed) return;

    _setField(_editingField ?? PlannerField.destination, place);
    _editingField = _missingField();
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// Passa al mode "Tria al mapa" per al camp indicat.
  void startPickingOnMap([PlannerField? field]) {
    if (_disposed) return;

    _pickingField = field ?? _editingField ?? PlannerField.destination;
    _editingField = null;
    _query = '';
    _resetPlaceSearch();
    notifyListeners();
  }

  /// Confirma el punt central del mapa com a origen o destí.
  void confirmMapPick(LatLng point) {
    final field = _pickingField;
    if (_disposed || field == null) return;

    _setField(field, PlannerPlace.mapPoint(point));
    _pickingField = null;
    _editingField = _missingField();
    _refreshOptions();
  }

  /// Com a Google Maps: després de triar un punt, si encara en falta un,
  /// es passa directament a demanar-lo.
  PlannerField? _missingField() {
    if (_destination == null) return PlannerField.destination;
    if (_origin == null) return PlannerField.origin;
    return null;
  }

  void cancelMapPick() {
    if (_disposed || _pickingField == null) return;

    _pickingField = null;
    notifyListeners();
  }

  /// Intercanvia origen i destí.
  void swap() {
    if (_disposed) return;

    final previousOrigin = _origin;
    _origin = _destination;
    _destination = previousOrigin;
    _refreshOptions();
  }

  /// Tanca el planificador i oblida l'origen i el destí.
  void close() {
    if (_disposed) return;

    ++_optionsRequestVersion;
    _isOpen = false;
    _origin = null;
    _destination = null;
    _editingField = null;
    _pickingField = null;
    _query = '';
    _resetPlaceSearch();
    _options = [];
    _isLoadingOptions = false;
    _optionsError = null;
    notifyListeners();
  }

  /// Parades carregades que coincideixen amb el text escrit.
  List<Stop> stopSuggestions(Iterable<Stop> stops) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return const [];

    return stops
        .where(
          (stop) =>
              stop.name.toLowerCase().contains(query) ||
              stop.lines.any((line) => line.toLowerCase().contains(query)),
        )
        .take(maxStopSuggestions)
        .toList();
  }

  void _setField(PlannerField field, PlannerPlace place) {
    switch (field) {
      case PlannerField.origin:
        _origin = place;
      case PlannerField.destination:
        _destination = place;
    }
  }

  void _refreshOptions() {
    final requestVersion = ++_optionsRequestVersion;
    final origin = _origin;
    final destination = _destination;

    if (origin == null || destination == null) {
      _options = [];
      _isLoadingOptions = false;
      _optionsError = null;
      notifyListeners();
      return;
    }

    _isLoadingOptions = true;
    _optionsError = null;
    notifyListeners();

    _optionsService
        .fetchOptions(origin: origin.point, destination: destination.point)
        .then(
          (options) {
            if (_disposed || requestVersion != _optionsRequestVersion) return;
            _options = options;
          },
          onError: (Object error, StackTrace stackTrace) {
            if (_disposed || requestVersion != _optionsRequestVersion) return;
            debugPrint('Error calculant les opcions del trajecte: $error');
            _options = [];
            _optionsError = optionsErrorMessage;
          },
        )
        .whenComplete(() {
          if (_disposed || requestVersion != _optionsRequestVersion) return;
          _isLoadingOptions = false;
          notifyListeners();
        })
        .ignore();
  }

  @override
  void dispose() {
    _disposed = true;
    _placeSearchTimer?.cancel();
    if (_ownsGeocoder) _geocoder.dispose();
    super.dispose();
  }
}
