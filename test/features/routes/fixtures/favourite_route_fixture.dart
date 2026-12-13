import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/services/favourite_routes_api_service.dart';

Map<String, dynamic> _location(
  String type,
  String? id,
  String? name,
  double lon,
  double lat,
) {
  return {
    'type': type,
    'id': id,
    'name': name,
    'geom': {
      'type': 'Point',
      'coordinates': [lon, lat],
    },
  };
}

/// Ruta desada de prova: a peu → transport públic, de «Casa» a «Feina».
FavouriteRoute sampleFavourite({
  String id = 'fav-1',
  String name = 'Casa a la feina',
  List<String> weekdays = const [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
  ],
  String timePreference = 'DEPART_AT',
  String? toName = 'Feina',
  String toType = 'STOP',
}) {
  return FavouriteRoute.fromJson({
    'favouriteRouteId': id,
    'personalizedRouteId': 'pr-$id',
    'name': name,
    'weekdays': weekdays,
    'targetTime': '08:30',
    'timePreference': timePreference,
    'route': {
      'startTime': '08:30:00',
      'endTime': '08:57:00',
      'medianOffset': 0,
      'stretches': [
        {
          'sequence': 1,
          'mode': 'WALK',
          'startTime': '08:30:00',
          'endTime': '08:35:00',
          'medianTime': 300,
          'fiability': 1,
          'from': _location('LOCATION', null, 'Casa', 2.16, 41.37),
          'to': _location('STOP', 'stop-1', 'Catalunya', 2.17, 41.38),
          'tripId': null,
        },
        {
          'sequence': 2,
          'mode': 'PUBLIC_TRANSPORT',
          'startTime': '08:35:00',
          'endTime': '08:57:00',
          'medianTime': 1320,
          'fiability': 0.9,
          'from': _location('STOP', 'stop-1', 'Catalunya', 2.17, 41.38),
          'to': _location(
            toType,
            toType == 'STOP' || toType == 'STATION' ? 'place-2' : null,
            toName,
            2.18,
            41.4,
          ),
          'tripId': 'TMB:trip-1',
        },
      ],
    },
  });
}

/// Servei amb respostes programades, sense xarxa.
class FakeFavouriteRoutesService extends FavouriteRoutesApiService {
  FakeFavouriteRoutesService({List<FavouriteRoute>? routes})
    : routes = routes ?? [];

  List<FavouriteRoute> routes;
  FavouriteRoutesException? error;
  int fetchCalls = 0;
  final renamed = <(String, String?)>[];
  final deleted = <String>[];

  @override
  Future<List<FavouriteRoute>> fetchAll() async {
    fetchCalls++;
    if (error != null) throw error!;
    return List.of(routes);
  }

  @override
  Future<FavouriteRoute> update(
    String favouriteRouteId, {
    String? name,
    Set<Weekday>? weekdays,
    String? targetTime,
    TimePreference? timePreference,
  }) async {
    renamed.add((favouriteRouteId, name));
    if (error != null) throw error!;
    final old = routes.firstWhere(
      (r) => r.favouriteRouteId == favouriteRouteId,
    );
    return sampleFavourite(id: old.favouriteRouteId, name: name ?? old.name);
  }

  @override
  Future<void> delete(String favouriteRouteId) async {
    deleted.add(favouriteRouteId);
    if (error != null) throw error!;
  }
}
