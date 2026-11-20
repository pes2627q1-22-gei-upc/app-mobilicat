import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Mitjà de transport d'un tram (`mode` d'OTP: WALK, BUS, SUBWAY...).
enum LegMode {
  walk,
  bus,
  subway,
  rail,
  tram,
  funicular;

  static LegMode fromApi(String? value) {
    switch (value?.toUpperCase()) {
      case 'BUS':
      case 'TROLLEYBUS':
        return LegMode.bus;
      case 'SUBWAY':
      case 'METRO':
        return LegMode.subway;
      case 'RAIL':
      case 'TRAIN':
        return LegMode.rail;
      case 'TRAM':
        return LegMode.tram;
      case 'FUNICULAR':
      case 'CABLE_CAR':
      case 'GONDOLA':
        return LegMode.funicular;
      default:
        return LegMode.walk;
    }
  }

  bool get isTransit => this != LegMode.walk;

  IconData get icon {
    switch (this) {
      case LegMode.walk:
        return Icons.directions_walk_rounded;
      case LegMode.bus:
        return Icons.directions_bus_rounded;
      case LegMode.subway:
        return Icons.subway_rounded;
      case LegMode.rail:
        return Icons.train_rounded;
      case LegMode.tram:
        return Icons.tram_rounded;
      case LegMode.funicular:
        return Icons.landscape_rounded;
    }
  }

  /// Nom en català, p. ex. per a l'accessibilitat.
  String get label {
    switch (this) {
      case LegMode.walk:
        return 'A peu';
      case LegMode.bus:
        return 'Autobús';
      case LegMode.subway:
        return 'Metro';
      case LegMode.rail:
        return 'Tren';
      case LegMode.tram:
        return 'Tramvia';
      case LegMode.funicular:
        return 'Funicular';
    }
  }
}

/// Lloc d'inici o final d'un tram (adreça o parada).
@immutable
class ItineraryPlace {
  const ItineraryPlace({required this.name, required this.point});

  final String name;
  final LatLng point;
}

/// Parada intermèdia d'un tram de transport públic.
@immutable
class ItineraryStop {
  const ItineraryStop({required this.name, required this.point, this.time});

  final String name;
  final LatLng point;

  /// Hora prevista de pas per la parada.
  final DateTime? time;
}

/// Línia d'un tram de transport públic.
@immutable
class ItineraryLine {
  const ItineraryLine({
    required this.shortName,
    required this.color,
    this.textColor = Colors.white,
    this.headsign,
  });

  /// Nom curt de la línia, p. ex. "L3" o "V15".
  final String shortName;
  final Color color;
  final Color textColor;

  /// Direcció (destinació del viatge).
  final String? headsign;
}

/// Incidència que afecta un tram.
@immutable
class ItineraryAlert {
  const ItineraryAlert({required this.title, this.description});

  final String title;
  final String? description;
}

/// Identificadors d'OpenTripPlanner d'un tram, necessaris per desar la ruta
/// (#187). Només hi són si l'itinerari ve de l'API.
@immutable
class OtpLegRef {
  const OtpLegRef({
    required this.mode,
    this.fromStopId,
    this.toStopId,
    this.fromStationId,
    this.toStationId,
    this.tripId,
  });

  /// `mode` tal com el retorna OTP (WALK, BUS, SUBWAY...).
  final String mode;

  /// `gtfsId` de les parades d'origen i destí (`feedId:id`).
  final String? fromStopId;
  final String? toStopId;

  /// Identificadors d'estació de vehicles de lloguer (bicicleta compartida).
  final String? fromStationId;
  final String? toStationId;

  /// `gtfsId` del viatge, només en trams de transport públic.
  final String? tripId;
}

/// Un tram de l'itinerari: un tros a peu o un trajecte en una línia.
@immutable
class ItineraryLeg {
  const ItineraryLeg({
    required this.mode,
    required this.from,
    required this.to,
    required this.startTime,
    required this.endTime,
    this.otp,
    this.scheduledStartTime,
    this.isRealtime = false,
    this.line,
    this.intermediateStops = const [],
    this.points = const [],
    this.distanceMeters,
    this.alerts = const [],
  });

  final LegMode mode;
  final ItineraryPlace from;
  final ItineraryPlace to;

  /// Hora de sortida (en temps real si [isRealtime]).
  final DateTime startTime;
  final DateTime endTime;

  /// Identificadors d'OTP; null si el tram no ve de l'API.
  final OtpLegRef? otp;

  /// Hora de sortida segons l'horari teòric, si és diferent.
  final DateTime? scheduledStartTime;

  /// Si les hores venen del temps real de l'operador.
  final bool isRealtime;

  /// Línia, només per als trams de transport públic.
  final ItineraryLine? line;
  final List<ItineraryStop> intermediateStops;

  /// Recorregut del tram per dibuixar-lo al mapa.
  final List<LatLng> points;
  final double? distanceMeters;
  final List<ItineraryAlert> alerts;

  Duration get duration => endTime.difference(startTime);

  /// Retard respecte de l'horari (positiu = tard), si hi ha temps real.
  int? get delayMinutes {
    final scheduled = scheduledStartTime;
    if (!isRealtime || scheduled == null) return null;
    return (startTime.difference(scheduled).inSeconds / 60).round();
  }

  /// Color per dibuixar el tram: el de la línia, o gris si és a peu.
  Color get color => line?.color ?? const Color(0xFF5A6072);
}

/// Un itinerari complet, de l'origen al destí.
@immutable
class Itinerary {
  const Itinerary({required this.legs});

  /// Trams en ordre. Mai buit.
  final List<ItineraryLeg> legs;

  ItineraryPlace get origin => legs.first.from;
  ItineraryPlace get destination => legs.last.to;
  DateTime get startTime => legs.first.startTime;
  DateTime get endTime => legs.last.endTime;
  Duration get duration => endTime.difference(startTime);

  List<ItineraryLeg> get transitLegs =>
      legs.where((leg) => leg.mode.isTransit).toList();

  /// Nombre de transbords: canvis entre línies.
  int get transfers {
    final count = transitLegs.length;
    return count > 1 ? count - 1 : 0;
  }

  /// Metres a peu de tot l'itinerari.
  double get walkDistanceMeters => legs
      .where((leg) => leg.mode == LegMode.walk)
      .fold(0, (total, leg) => total + (leg.distanceMeters ?? 0));

  List<ItineraryAlert> get alerts => [for (final leg in legs) ...leg.alerts];

  /// L'`itinerary` de `POST /me/favourite-routes`: els trams tal com els va
  /// retornar OTP, reduïts a `mode`, hores, llocs i ids (#187).
  ///
  /// Retorna null si no es pot construir: un tram sense identificadors d'OTP
  /// (itinerari que no ve de l'API), un tram de transport sense viatge o més
  /// de 20 trams.
  Map<String, dynamic>? toFavouritePayload() {
    if (legs.isEmpty || legs.length > 20) return null;

    final payloadLegs = <Map<String, dynamic>>[];
    for (final leg in legs) {
      final otp = leg.otp;
      if (otp == null) return null;
      final tripId = otp.tripId;
      if (leg.mode.isTransit && (tripId == null || tripId.isEmpty)) {
        return null;
      }

      Map<String, dynamic> place(
        ItineraryPlace value,
        String? stopId,
        String? stationId,
      ) => {
        'lat': value.point.latitude,
        'lon': value.point.longitude,
        if (stopId != null) 'stop': {'gtfsId': stopId},
        if (stationId != null) 'vehicleRentalStation': {'stationId': stationId},
      };

      payloadLegs.add({
        'mode': otp.mode,
        'startTime': leg.startTime.millisecondsSinceEpoch,
        'endTime': leg.endTime.millisecondsSinceEpoch,
        'from': place(leg.from, otp.fromStopId, otp.fromStationId),
        'to': place(leg.to, otp.toStopId, otp.toStationId),
        if (tripId != null && tripId.isNotEmpty) 'trip': {'gtfsId': tripId},
      });
    }
    return {'legs': payloadLegs};
  }

  /// Tots els punts del recorregut, per encabir-lo al mapa.
  List<LatLng> get allPoints => [
    for (final leg in legs)
      ...(leg.points.isEmpty ? [leg.from.point, leg.to.point] : leg.points),
  ];
}
