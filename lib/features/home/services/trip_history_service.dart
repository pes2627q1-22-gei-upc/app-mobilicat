import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/frequent_places_service.dart';
import 'package:app_mobilicat/features/home/services/saved_places_store.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Envia al backend els trajectes que l'usuari cerca i inicia
/// (`POST /me/trip-history`): els que repeteix són les seves recomanacions
/// (US #30).
///
/// - Només amb sessió i amb les recomanacions activades (#337).
/// - Un extrem que és a prop d'un lloc freqüent hi va amb el seu nom i tipus:
///   «La teva ubicació» no diria res en una recomanació.
/// - Si falla no es diu res ni es torna a provar: una cerca de menys no canvia
///   cap hàbit.
class TripHistoryService {
  TripHistoryService({
    http.Client? client,
    SessionService? session,
    SettingsViewModel? settings,
    SavedPlacesStore? savedPlaces,
    Future<List<FrequentPlace>> Function()? frequentPlaces,
    this._now = DateTime.now,
  }) : _session = session ?? SessionService.instance,
       _settingsOverride = settings,
       _savedPlaces = savedPlaces ?? const LocalSavedPlacesStore(),
       _frequentPlaces =
           frequentPlaces ?? FrequentPlacesService.instance.getPlaces,
       _client = AuthenticatedClient(
         session ?? SessionService.instance,
         inner: client ?? http.Client(),
       );

  static final TripHistoryService instance = TripHistoryService();

  static const String path = '/me/trip-history';
  static const Duration _timeout = Duration(seconds: 15);

  /// A menys d'això d'un lloc, s'hi considera que hi és.
  static const double samePlaceMeters = 150;

  /// Les opcions es recalculen sovint (GPS, preferències...): la mateixa cerca
  /// no es torna a enviar fins passada aquesta estona.
  static const Duration repeatAfter = Duration(minutes: 30);

  /// El màxim que accepta el backend.
  static const int _maxNameLength = 200;

  final SessionService _session;
  final SettingsViewModel? _settingsOverride;
  final SavedPlacesStore _savedPlaces;
  final Future<List<FrequentPlace>> Function() _frequentPlaces;
  final AuthenticatedClient _client;
  final DateTime Function() _now;

  SettingsViewModel get _settings =>
      _settingsOverride ?? SettingsViewModel.instance;

  /// Últimes cerques enviades.
  List<_Search> _searches = const [];

  bool get _isAllowed =>
      _session.isSignedIn && _settings.settings.recommendationsEnabled;

  /// L'usuari ha demanat com anar d'[origin] a [destination], ara o per
  /// arribar-hi a [arriveBy].
  Future<void> recordSearch(
    PlannerPlace origin,
    PlannerPlace destination, {
    DateTime? arriveBy,
  }) async {
    if (!_isAllowed) return;
    final now = _now();
    final search = _Search(
      userId: _session.userId,
      origin: origin.point,
      destination: destination.point,
      arriveBy: arriveBy,
      at: now,
    );
    _searches = [
      for (final other in _searches)
        if (now.difference(other.at) < repeatAfter) other,
    ];
    if (_searches.any(search.isSameAs)) return;
    _searches = [..._searches, search];

    await _send(
      kind: 'SEARCHED',
      origin: (origin.label, origin.point),
      destination: (destination.label, destination.point),
      timeMode: arriveBy == null ? 'DEPART_AT' : 'ARRIVE_BY',
      time: arriveBy ?? now,
    );
  }

  /// L'usuari comença a seguir [itinerary].
  Future<void> recordStart(Itinerary itinerary) async {
    final origin = itinerary.origin;
    final destination = itinerary.destination;
    if (!_isAllowed) return;

    await _send(
      kind: 'STARTED',
      origin: (origin.name, origin.point),
      destination: (destination.name, destination.point),
      timeMode: 'DEPART_AT',
      time: itinerary.startTime,
    );
  }

  Future<void> _send({
    required String kind,
    required (String, LatLng) origin,
    required (String, LatLng) destination,
    required String timeMode,
    required DateTime time,
  }) async {
    try {
      final known = await _knownPlaces();
      final response = await _client
          .post(
            _uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'kind': kind,
              'origin': _placeJson(origin, known, withType: false),
              'destination': _placeJson(destination, known, withType: true),
              'timeMode': timeMode,
              'time': time.toUtc().toIso8601String(),
            }),
          )
          .timeout(_timeout);
      if (response.statusCode >= 300) {
        debugPrint(
          'Historial de trajectes: el servidor ha respost '
          '${response.statusCode}',
        );
      }
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar el trajecte: $error');
    }
  }

  Uri get _uri {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Els llocs freqüents i els preferits del planificador (Casa, Feina...).
  Future<List<_KnownPlace>> _knownPlaces() async {
    final favourites = await _savedPlaces.loadFavourites();
    return [
      for (final place in await _frequentPlaces())
        _KnownPlace(place.label, place.type, place.location),
      for (final MapEntry(:key, :value) in favourites.entries)
        _KnownPlace(key.label, switch (key) {
          FavouriteSlot.home => FrequentPlaceType.home,
          FavouriteSlot.work => FrequentPlaceType.work,
          FavouriteSlot.university => FrequentPlaceType.university,
        }, value.point),
    ];
  }

  Map<String, Object> _placeJson(
    (String, LatLng) place,
    List<_KnownPlace> known, {
    required bool withType,
  }) {
    final (label, point) = place;
    final near =
        [
          for (final other in known)
            if (_meters(other.point, point) <= samePlaceMeters) other,
        ]..sort(
          (a, b) => _meters(a.point, point).compareTo(_meters(b.point, point)),
        );
    final match = near.firstOrNull;
    // Sense nom (p. ex. un itinerari vell), el de les coordenades.
    final name = [
      match?.label ?? '',
      label,
      PlannerPlace.mapPoint(point).label,
    ].map((text) => text.trim()).firstWhere((text) => text.isNotEmpty);
    return {
      'name': name.substring(0, name.length.clamp(0, _maxNameLength)),
      if (withType) 'type': (match?.type ?? FrequentPlaceType.custom).apiValue,
      'lat': point.latitude,
      'lon': point.longitude,
    };
  }
}

double _meters(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

/// Un lloc que l'usuari ha desat amb nom.
class _KnownPlace {
  const _KnownPlace(this.label, this.type, this.point);

  final String label;
  final FrequentPlaceType type;
  final LatLng point;
}

class _Search {
  const _Search({
    required this.userId,
    required this.origin,
    required this.destination,
    required this.arriveBy,
    required this.at,
  });

  final String? userId;
  final LatLng origin;
  final LatLng destination;
  final DateTime? arriveBy;
  final DateTime at;

  bool isSameAs(_Search other) =>
      other.userId == userId &&
      other.arriveBy == arriveBy &&
      _meters(other.origin, origin) <= TripHistoryService.samePlaceMeters &&
      _meters(other.destination, destination) <=
          TripHistoryService.samePlaceMeters;
}
