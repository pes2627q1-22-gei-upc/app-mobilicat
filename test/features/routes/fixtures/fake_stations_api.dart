import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/services/favourite_stations_api_service.dart';

/// «Servidor» en memòria: les respostes es poden aturar o fer fallar.
class FakeStationsApi extends FavouriteStationsApiService {
  FakeStationsApi(SessionService session, [List<FavouriteStation>? initial])
    : server = List.of(initial ?? const []),
      super(session: session);

  List<FavouriteStation> server;
  Exception? error;
  Completer<void>? gate;
  int fetches = 0;
  int creates = 0;

  @override
  Future<List<FavouriteStation>> fetchAll() async {
    fetches++;
    final snapshot = List.of(server);
    await gate?.future;
    if (error != null) throw error!;
    return snapshot;
  }

  @override
  Future<FavouriteStation> create({
    required String stationId,
    required String name,
    int color = FavouriteStationsApiService.defaultColor,
  }) async {
    creates++;
    await gate?.future;
    if (error != null) throw error!;
    final saved = FavouriteStation(
      stationId: stationId,
      name: name,
      stationName: 'Del servidor',
    );
    server = [saved, ...server];
    return saved;
  }

  @override
  Future<void> delete(String stationId) async {
    await gate?.future;
    if (error != null) throw error!;
    server = [
      for (final station in server)
        if (station.stationId != stationId) station,
    ];
  }
}
