import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Petició de portar el mapa a un lloc concret, p. ex. des de la llista de
/// desats. Cada petició és un objecte nou, de manera que el mateix lloc es pot
/// tornar a obrir.
@immutable
sealed class MapTargetRequest {
  const MapTargetRequest();
}

/// Obre la fitxa d'una parada i hi centra el mapa.
final class OpenStopRequest extends MapTargetRequest {
  const OpenStopRequest(this.stop);

  final Stop stop;
}

/// Obre la fitxa d'una línia, amb el recorregut dibuixat al mapa.
final class OpenLineRequest extends MapTargetRequest {
  const OpenLineRequest(this.line);

  final FavouriteLine line;
}

/// Només centra el mapa en un punt (p. ex. una estació de bicicletes).
final class ShowPointRequest extends MapTargetRequest {
  const ShowPointRequest(this.point);

  final LatLng point;
}

/// Bústia on qualsevol pantalla (el perfil des de la pestanya o des del botó
/// del mapa) deixa una petició per al mapa. `AppShell` l'atén: tanca les
/// pantalles obertes, mostra la pestanya del mapa i li passa la petició.
class MapTargetInbox {
  /// Instància de l'app. Es pot substituir als tests.
  static MapTargetInbox instance = MapTargetInbox();

  final ValueNotifier<MapTargetRequest?> requests = ValueNotifier(null);

  // ignore: use_setters_to_change_properties, és una ordre, no una propietat.
  void post(MapTargetRequest request) => requests.value = request;
}
