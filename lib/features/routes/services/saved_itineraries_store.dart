import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/share/model/itinerary_codec.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L'itinerari triat de cada ruta desada, al dispositiu.
///
/// El backend només en retorna els extrems, les hores i el mitjà de cada tram:
/// sense les línies ni el recorregut no es pot tornar a ensenyar l'itinerari.
/// Les rutes desades des d'un altre dispositiu, doncs, no en tenen.
class SavedItinerariesStore {
  const SavedItinerariesStore();

  /// Al dispositiu hi caben recorreguts més llargs que en un enllaç.
  static const int _maxLength = 200000;

  static String keyFor(String favouriteRouteId) =>
      'routes.saved_itinerary.v1.$favouriteRouteId';

  /// Els de les rutes que només viuen mentre l'app és oberta.
  static final Map<String, Itinerary> _localItineraries = {};

  /// Desa l'itinerari de [route]. Si no es pot, la ruta es continua podent
  /// obrir al planificador.
  Future<void> save(FavouriteRoute route, Itinerary itinerary) async {
    if (route.isLocal) {
      _localItineraries[route.favouriteRouteId] = itinerary;
      return;
    }
    final code = ItineraryCodec.encode(itinerary, limit: _maxLength);
    if (code == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        keyFor(route.favouriteRouteId),
        jsonEncode({
          'itinerary': code,
          // Els enllaços no en porten, però calen per iniciar el trajecte.
          'transitIds': [
            for (final leg in itinerary.legs) _idsToJson(leg.transitIds),
          ],
        }),
      );
    } on Object catch (error) {
      debugPrint('No s’ha pogut desar l’itinerari de la ruta: $error');
    }
  }

  /// Null si no n'hi ha o no es pot llegir.
  Future<Itinerary?> load(FavouriteRoute route) async {
    if (route.isLocal) return _localItineraries[route.favouriteRouteId];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(keyFor(route.favouriteRouteId));
      final json = raw == null ? null : jsonDecode(raw);
      if (json is! Map) return null;
      final code = json['itinerary'];
      final itinerary = ItineraryCodec.tryDecode(
        code is String ? code : null,
        limit: _maxLength,
      );
      final ids = json['transitIds'];
      if (itinerary == null ||
          ids is! List ||
          ids.length != itinerary.legs.length) {
        return itinerary;
      }
      return itinerary.withLegs([
        for (final (index, leg) in itinerary.legs.indexed)
          leg.withTransitIds(_idsFromJson(ids[index])),
      ]);
    } on Object catch (error) {
      debugPrint('No s’ha pogut llegir l’itinerari de la ruta: $error');
      return null;
    }
  }

  Future<void> remove(String favouriteRouteId) async {
    _localItineraries.remove(favouriteRouteId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(keyFor(favouriteRouteId));
    } on Object catch (error) {
      debugPrint('No s’ha pogut esborrar l’itinerari de la ruta: $error');
    }
  }

  static Map<String, Object>? _idsToJson(TransitIds? ids) => ids == null
      ? null
      : {
          'routeId': ids.routeId,
          'fromStopId': ids.fromStopId,
          'toStopId': ids.toStopId,
          'intermediateStopIds': ids.intermediateStopIds,
        };

  static TransitIds? _idsFromJson(Object? json) {
    if (json is! Map) return null;
    final routeId = json['routeId'];
    final from = json['fromStopId'];
    final to = json['toStopId'];
    final stops = json['intermediateStopIds'];
    if (routeId is! String || from is! String || to is! String) return null;
    return TransitIds(
      routeId: routeId,
      fromStopId: from,
      toStopId: to,
      intermediateStopIds: [if (stops is List) ...stops.whereType<String>()],
    );
  }
}

/// [itinerary] passat al proper dia de [weekdays] que encara no s'ha acabat,
/// a les mateixes hores. Una ruta desada és un trajecte habitual: ensenyar-la
/// amb la data en què es va desar no serviria.
Itinerary itineraryOnNextDay(
  Itinerary itinerary,
  Iterable<Weekday> weekdays, {
  DateTime? now,
}) {
  final from = now ?? DateTime.now();
  final start = itinerary.startTime.toLocal();
  // En UTC per comptar dies sencers encara que canviï l'hora oficial.
  final days = DateTime.utc(
    from.year,
    from.month,
    from.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  DateTime shift(DateTime time, int by) {
    final t = time.toLocal();
    return DateTime(t.year, t.month, t.day + by, t.hour, t.minute, t.second);
  }

  for (var ahead = 0; ahead <= 7; ahead++) {
    final by = days + ahead;
    final day = Weekday.values[shift(start, by).weekday - 1];
    if (weekdays.isNotEmpty && !weekdays.contains(day)) continue;
    if (!shift(itinerary.endTime, by).isAfter(from)) continue;
    return Itinerary(
      legs: [
        for (final leg in itinerary.legs)
          leg.withTimes(shift(leg.startTime, by), shift(leg.endTime, by)),
      ],
    );
  }
  return itinerary;
}
