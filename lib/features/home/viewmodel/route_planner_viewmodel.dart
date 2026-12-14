import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/fallback_geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/services/route_options_service.dart';
import 'package:app_mobilicat/features/home/services/saved_places_store.dart';
import 'package:app_mobilicat/features/home/services/trip_history_service.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/account_route_preferences_store.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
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
    SavedPlacesStore? savedPlaces,
    RoutePreferencesStore? preferencesStore,
    TripHistoryService? tripHistory,
    this._userLocation,
    this._mapCenter,
  }) : _optionsService = optionsService ?? BackendRouteOptionsService(),
       _geocoder = geocoder ?? FallbackGeocoderService(),
       _ownsGeocoder = geocoder == null,
       _savedPlaces = savedPlaces ?? const LocalSavedPlacesStore(),
       _tripHistory = tripHistory ?? TripHistoryService.instance,
       _preferencesStore =
           preferencesStore ?? AccountRoutePreferencesStore.instance {
    _preferencesChanges = _preferencesStore.changes.listen(_usePreferences);
    unawaited(_loadSavedPlaces());
    unawaited(_loadPreferences());
  }

  final RouteOptionsService _optionsService;
  final GeocoderService _geocoder;
  final bool _ownsGeocoder;
  final SavedPlacesStore _savedPlaces;

  /// Les cerques són la base de les recomanacions (US #30).
  final TripHistoryService _tripHistory;
  final RoutePreferencesStore _preferencesStore;
  late final StreamSubscription<RoutePreferences> _preferencesChanges;

  /// Ubicació de l'usuari, si l'app ja la té, i centre del mapa: els llocs
  /// propers surten primer a la cerca.
  final LatLng? Function()? _userLocation;
  final LatLng? Function()? _mapCenter;

  /// Nombre màxim de llocs a l'historial (Taiga #84).
  static const int maxRecentPlaces = 10;

  /// Mínim de lletres abans de consultar el geocodificador.
  static const int minPlaceQueryLength = 3;

  /// Espera entre tecles abans de cercar, per no fer una petició per lletra.
  static const Duration placeSearchDelay = Duration(milliseconds: 250);

  static String get placeSearchErrorMessage =>
      tr('No s’han pogut cercar adreces. Comprova la connexió.');

  static const int maxStopSuggestions = 6;
  static String get optionsErrorMessage =>
      tr('No s’han pogut calcular les opcions del trajecte.');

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
  String? _placeAttribution;
  bool _distancesFromUser = true;
  bool _isSearchingPlaces = false;
  String? _placeSearchError;
  Timer? _placeSearchTimer;
  int _placeSearchVersion = 0;

  List<PlannerPlace> _recentPlaces = [];
  final Map<FavouriteSlot, PlannerPlace> _favourites = {};
  FavouriteSlot? _favouriteBeingSet;

  RoutePreferences _preferences = RoutePreferences.defaults;

  /// Les preferències ja han canviat (l'usuari o les del compte): el que
  /// arribi del dispositiu després no les ha de trepitjar.
  bool _preferencesChanged = false;

  DateTime? _targetArrival;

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

  /// Font dels [placeSuggestions], per mostrar-la a sota.
  String? get placeAttribution => _placeAttribution;

  /// Si les distàncies dels [placeSuggestions] són fins a l'usuari (o fins
  /// al centre del mapa, quan no se'n sap la ubicació).
  bool get distancesFromUser => _distancesFromUser;
  bool get isSearchingPlaces => _isSearchingPlaces;
  String? get placeSearchError => _placeSearchError;

  /// Últims llocs triats, el més recent primer.
  List<PlannerPlace> get recentPlaces => List.unmodifiable(_recentPlaces);

  /// Llocs preferits ja desats (amb l'adreça real, no el nom del preferit).
  Map<FavouriteSlot, PlannerPlace> get favourites =>
      Map.unmodifiable(_favourites);

  /// Preferit sense lloc que s'està desant: el proper lloc triat serà seu.
  FavouriteSlot? get favouriteBeingSet => _favouriteBeingSet;

  /// Preferències de ruta (US #24): prioritat, mitjans i accessibilitat.
  RoutePreferences get preferences => _preferences;

  /// Hora a què l'usuari vol arribar (US #29), o null si no n'ha dit cap.
  DateTime? get targetArrival => _targetArrival;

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

  /// Obre el planificador amb origen i destí ja triats (p. ex. una ruta
  /// desada) i en calcula les opcions.
  void openWithRoute(PlannerPlace origin, PlannerPlace destination) {
    if (_disposed) return;

    _isOpen = true;
    _origin = origin;
    _destination = destination;
    _editingField = null;
    _pickingField = null;
    _favouriteBeingSet = null;
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// Obre el planificador amb un origen ja triat (p. ex. des d'una parada)
  /// i deixa el destí buit amb el focus posat per seleccionar-lo.
  void openWithOrigin(PlannerPlace origin) {
    if (_disposed) return;

    _isOpen = true;
    _origin = origin;
    _destination = null;
    _editingField = PlannerField.destination;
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
    _favouriteBeingSet = null;
    _query = '';
    _resetPlaceSearch();
    notifyListeners();
  }

  void stopEditing() {
    if (_disposed || _editingField == null) return;

    _editingField = null;
    _favouriteBeingSet = null;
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
      _placeAttribution = null;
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
    final userLocation = _userLocation?.call();
    final near = userLocation ?? _mapCenter?.call();
    try {
      final result = await _geocoder.autocomplete(text, near: near);
      if (_disposed || version != _placeSearchVersion) return;
      _placeSuggestions = result.places;
      _placeAttribution = result.attribution;
      _distancesFromUser = userLocation != null;
      _placeSearchError = null;
    } on Object catch (error) {
      if (_disposed || version != _placeSearchVersion) return;
      debugPrint('Error cercant adreces: $error');
      _placeSuggestions = [];
      _placeAttribution = null;
      _placeSearchError = placeSearchErrorMessage;
    }
    _isSearchingPlaces = false;
    notifyListeners();
  }

  void _resetPlaceSearch() {
    _placeSearchTimer?.cancel();
    ++_placeSearchVersion;
    _placeSuggestions = [];
    _placeAttribution = null;
    _isSearchingPlaces = false;
    _placeSearchError = null;
  }

  /// Assigna un lloc al camp que s'està editant (per defecte, el destí).
  void selectPlace(PlannerPlace place) {
    if (_disposed) return;

    _assign(_editingField ?? PlannerField.destination, place);
    _editingField = _missingField();
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// Assigna un lloc a un camp. Si s'està desant un preferit, el lloc es desa
  /// com a tal (el camp mostra el nom del preferit); si no, va a l'historial.
  void _assign(PlannerField field, PlannerPlace place) {
    final slot = _favouriteBeingSet;
    if (slot == null) {
      _setField(field, place);
      _recordRecent(place);
      return;
    }

    _favouriteBeingSet = null;
    // La ubicació actual canvia: com a preferit es desa el punt concret.
    final saved = place.kind == PlaceKind.currentLocation
        ? PlannerPlace.mapPoint(place.point)
        : place;
    _favourites[slot] = saved;
    unawaited(_savedPlaces.saveFavourites(Map.of(_favourites)));
    _setField(field, _asFavourite(slot, saved));
  }

  /// El lloc amb el nom del preferit i l'adreça real com a descripció.
  PlannerPlace _asFavourite(FavouriteSlot slot, PlannerPlace saved) {
    return PlannerPlace(
      label: slot.label,
      point: saved.point,
      kind: saved.kind,
      description: saved.label,
    );
  }

  void _recordRecent(PlannerPlace place) {
    if (place.kind == PlaceKind.currentLocation) return;

    // Sense repetits: si ja hi era, puja al capdavant.
    _recentPlaces = [
      place,
      ..._recentPlaces.where((recent) => !recent.isSamePlace(place)),
    ].take(maxRecentPlaces).toList();
    unawaited(_savedPlaces.saveRecents(List.of(_recentPlaces)));
  }

  /// Tria un preferit: si ja té lloc l'assigna al camp que s'està editant;
  /// si no, comença a desar-lo (el proper lloc triat serà el preferit).
  void selectFavourite(FavouriteSlot slot) {
    if (_disposed) return;

    final saved = _favourites[slot];
    if (saved == null) {
      startSettingFavourite(slot);
      return;
    }

    _favouriteBeingSet = null;
    _setField(
      _editingField ?? PlannerField.destination,
      _asFavourite(slot, saved),
    );
    _editingField = _missingField();
    _query = '';
    _resetPlaceSearch();
    _refreshOptions();
  }

  /// El proper lloc que es triï es desarà com a aquest preferit.
  void startSettingFavourite(FavouriteSlot slot) {
    if (_disposed) return;

    _favouriteBeingSet = slot;
    notifyListeners();
  }

  /// Treu un lloc de l'historial.
  void removeRecent(PlannerPlace place) {
    if (_disposed) return;

    final before = _recentPlaces.length;
    _recentPlaces = [
      for (final recent in _recentPlaces)
        if (!recent.isSamePlace(place)) recent,
    ];
    if (_recentPlaces.length == before) return;

    unawaited(_savedPlaces.saveRecents(List.of(_recentPlaces)));
    notifyListeners();
  }

  Future<void> _loadSavedPlaces() async {
    try {
      final recents = await _savedPlaces.loadRecents();
      final favourites = await _savedPlaces.loadFavourites();
      if (_disposed) return;

      // Allò triat mentre es llegia té prioritat sobre el que hi havia desat.
      _recentPlaces = [
        ..._recentPlaces,
        ...recents.where(
          (saved) => !_recentPlaces.any((recent) => recent.isSamePlace(saved)),
        ),
      ].take(maxRecentPlaces).toList();
      _favourites.addAll({...favourites, ..._favourites});
      notifyListeners();
    } on Object catch (error) {
      debugPrint('Error carregant els llocs desats: $error');
    }
  }

  /// Canvia les preferències de ruta, les desa com a preferències per
  /// defecte i torna a calcular les opcions del trajecte.
  void updatePreferences(RoutePreferences preferences) {
    if (_disposed) return;

    if (_usePreferences(preferences)) {
      unawaited(_preferencesStore.save(preferences));
    }
  }

  /// Passa a fer servir unes altres preferències, sense desar-les. Retorna si
  /// són diferents de les que hi havia.
  bool _usePreferences(RoutePreferences preferences) {
    _preferencesChanged = true;
    if (preferences == _preferences) return false;

    _preferences = preferences;
    _refreshOptions();
    return true;
  }

  /// Una hora que ha passat fa menys d'això es considera d'avui (s'hi arriba
  /// tard); si fa més, de demà.
  static const Duration pastTargetTolerance = Duration(hours: 3);

  /// Dia i hora de la propera vegada que seran les [hour]:[minute].
  static DateTime targetAt(int hour, int minute, {DateTime? now}) {
    final from = now ?? DateTime.now();
    final today = DateTime(from.year, from.month, from.day, hour, minute);
    return from.difference(today) > pastTargetTolerance
        ? DateTime(from.year, from.month, from.day + 1, hour, minute)
        : today;
  }

  /// Canvia l'hora a què es vol arribar (null per treure-la) i torna a
  /// calcular les opcions. S'oblida en tancar el planificador.
  void setTargetArrival(DateTime? target) {
    if (_disposed || target == _targetArrival) return;

    _targetArrival = target;
    _refreshOptions();
  }

  Future<void> _loadPreferences() async {
    try {
      final saved = await _preferencesStore.load();
      if (_disposed || _preferencesChanged || saved == _preferences) return;

      _preferences = saved;
      // Si ja hi ha un trajecte calculat, es torna a calcular amb les desades.
      _refreshOptions();
    } on Object catch (error) {
      debugPrint('Error carregant les preferències de ruta: $error');
    }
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

    _assign(field, PlannerPlace.mapPoint(point));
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
    _favouriteBeingSet = null;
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

  /// Intercanvia origen i destí i espera les opcions del trajecte nou. Si no
  /// s'han pogut calcular, la llista és buida i [optionsError] diu per què.
  Future<List<RouteOption>> swapAndWait() async {
    swap();
    if (_isLoadingOptions) {
      final loaded = Completer<void>();
      void check() {
        if (!_isLoadingOptions && !loaded.isCompleted) loaded.complete();
      }

      addListener(check);
      await loaded.future;
      if (!_disposed) removeListener(check);
    }
    return options;
  }

  /// Tanca el planificador i oblida l'origen i el destí.
  void close() {
    if (_disposed) return;

    ++_optionsRequestVersion;
    _isOpen = false;
    _targetArrival = null;
    _origin = null;
    _destination = null;
    _editingField = null;
    _pickingField = null;
    _favouriteBeingSet = null;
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
    final targetArrival = _targetArrival;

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
        .fetchOptions(
          origin: origin.point,
          destination: destination.point,
          preferences: _preferences,
          targetArrival: targetArrival,
        )
        .then(
          (options) {
            if (_disposed || requestVersion != _optionsRequestVersion) return;
            _options = options;
            unawaited(
              _tripHistory.recordSearch(
                origin,
                destination,
                arriveBy: targetArrival,
              ),
            );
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
    unawaited(_preferencesChanges.cancel());
    if (_ownsGeocoder) _geocoder.dispose();
    super.dispose();
  }
}
