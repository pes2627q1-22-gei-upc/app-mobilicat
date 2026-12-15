import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/expected_delay.dart';
import 'package:app_mobilicat/features/routes/model/arrival_estimate.dart';
import 'package:app_mobilicat/features/routes/model/route_congestion.dart';
import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Mitjà de transport d'un tram.
enum LegMode {
  walk,

  /// Bicicleta de l'usuari (`BIKE` de `GET /routes`).
  bike,

  /// Bicicleta compartida d'estació: Bicing, Ambici... (`BIKE_SHARE`).
  bikeShare,
  bus,
  subway,
  rail,
  tram,
  funicular,
  ferry;

  /// Tipus de línia de `GET /routes` (`transitMode`, enum TRoute del
  /// backend) o `WALK` per als trams a peu.
  static LegMode fromApi(String? value) {
    switch (value?.toUpperCase()) {
      case 'BUS':
      case 'TROLLEYBUS':
        return LegMode.bus;
      case 'SUBWAY':
        return LegMode.subway;
      case 'RAIL':
      case 'MONORAIL':
        return LegMode.rail;
      case 'TRAM':
      case 'CABLE_TRAM':
        return LegMode.tram;
      case 'FUNICULAR':
      case 'AERIAL_LIFT':
        return LegMode.funicular;
      case 'FERRY':
        return LegMode.ferry;
      default:
        return LegMode.walk;
    }
  }

  bool get isTransit => !isStreet;

  /// Trams pel carrer: a peu o en bicicleta.
  bool get isStreet =>
      this == LegMode.walk || this == LegMode.bike || this == LegMode.bikeShare;

  /// Trams en bicicleta, pròpia o compartida.
  bool get isCycling => this == LegMode.bike || this == LegMode.bikeShare;

  /// Color dels trams sense línia (a peu i en bicicleta), al mapa i al
  /// detall. Els de transport públic fan servir el de la línia.
  Color get color => switch (this) {
    LegMode.bike => bikeColor,
    LegMode.bikeShare => bikeShareColor,
    _ => walkColor,
  };

  static const Color walkColor = Color(0xFF5A6072);
  static const Color bikeColor = Color(0xFF1B8A4B);
  static const Color bikeShareColor = Color(0xFFD9381E);

  IconData get icon {
    switch (this) {
      case LegMode.walk:
        return Icons.directions_walk_rounded;
      case LegMode.bike:
        return Icons.directions_bike_rounded;
      case LegMode.bikeShare:
        return Icons.pedal_bike_rounded;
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
      case LegMode.ferry:
        return Icons.directions_boat_rounded;
    }
  }

  /// Nom en català, p. ex. per a l'accessibilitat.
  String get label {
    switch (this) {
      case LegMode.walk:
        return tr('A peu');
      case LegMode.bike:
        return tr('Bicicleta');
      case LegMode.bikeShare:
        return tr('Bici compartida');
      case LegMode.bus:
        return tr('Autobús');
      case LegMode.subway:
        return tr('Metro');
      case LegMode.rail:
        return tr('Tren');
      case LegMode.tram:
        return tr('Tramvia');
      case LegMode.funicular:
        return tr('Funicular');
      case LegMode.ferry:
        return tr('Vaixell');
    }
  }
}

/// Bicis i llocs lliures d'una estació de bici compartida, en temps real.
@immutable
class BikeAvailability {
  const BikeAvailability({required this.bikes, required this.docks});

  final int bikes;
  final int docks;

  @override
  bool operator ==(Object other) =>
      other is BikeAvailability && other.bikes == bikes && other.docks == docks;

  @override
  int get hashCode => Object.hash(bikes, docks);
}

/// Lloc d'inici o final d'un tram (adreça, parada o estació de bicis).
@immutable
class ItineraryPlace {
  const ItineraryPlace({
    required this.name,
    required this.point,
    this.stationId,
    this.bikeAvailability,
  });

  final String name;
  final LatLng point;

  /// Estació de bicicleta compartida on s'agafa o es deixa la bici. És el
  /// mateix id que `stationId` de `GET /stations`.
  final String? stationId;

  /// Disponibilitat de l'estació quan es va calcular la ruta, si se sap.
  final BikeAvailability? bikeAvailability;

  bool get isBikeStation => stationId != null;

  ItineraryPlace withName(String value) => ItineraryPlace(
    name: value,
    point: point,
    stationId: stationId,
    bikeAvailability: bikeAvailability,
  );

  ItineraryPlace withBikeAvailability(BikeAvailability? value) =>
      ItineraryPlace(
        name: name,
        point: point,
        stationId: stationId,
        bikeAvailability: value,
      );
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
  const ItineraryAlert({required this.title, this.description, this.id});

  final String title;
  final String? description;

  /// Identificador de l'operador. Una incidència que afecta diversos trams
  /// arriba repetida a cada un amb el mateix id.
  final String? id;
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

/// Identificadors del backend d'un tram de transport públic, per seguir-lo
/// mentre l'usuari el fa (US #50).
@immutable
class TransitIds {
  const TransitIds({
    required this.routeId,
    required this.fromStopId,
    required this.toStopId,
    this.intermediateStopIds = const [],
  });

  final String routeId;
  final String fromStopId;
  final String toStopId;
  final List<String> intermediateStopIds;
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
    this.expectedDelay,
    this.boardingCongestion,
    this.alightingCongestion,
    this.transitIds,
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

  /// Retard habitual de la línia a la parada de pujada (US #33), només si no
  /// hi ha temps real.
  final ExpectedDelay? expectedDelay;

  /// Afluència prevista a la parada on es puja i a la que es baixa (US #196).
  final StopCongestion? boardingCongestion;
  final StopCongestion? alightingCongestion;

  /// Null si el tram no ve de `GET /routes` o el backend no en té la línia.
  final TransitIds? transitIds;

  Duration get duration => endTime.difference(startTime);

  /// El mateix tram amb un altre origen o destí.
  ItineraryLeg withPlaces({ItineraryPlace? from, ItineraryPlace? to}) =>
      ItineraryLeg(
        mode: mode,
        from: from ?? this.from,
        to: to ?? this.to,
        startTime: startTime,
        endTime: endTime,
        otp: otp,
        scheduledStartTime: scheduledStartTime,
        isRealtime: isRealtime,
        line: line,
        intermediateStops: intermediateStops,
        points: points,
        distanceMeters: distanceMeters,
        alerts: alerts,
        expectedDelay: expectedDelay,
        boardingCongestion: boardingCongestion,
        alightingCongestion: alightingCongestion,
        transitIds: transitIds,
      );

  /// El mateix tram a unes altres hores, p. ex. un altre dia. El temps real,
  /// les incidències i l'afluència eren d'aquell moment i no es conserven.
  ItineraryLeg withTimes(DateTime startTime, DateTime endTime) => ItineraryLeg(
    mode: mode,
    from: from.withBikeAvailability(null),
    to: to.withBikeAvailability(null),
    startTime: startTime,
    endTime: endTime,
    otp: otp,
    line: line,
    intermediateStops: [
      for (final stop in intermediateStops)
        ItineraryStop(name: stop.name, point: stop.point),
    ],
    points: points,
    distanceMeters: distanceMeters,
    transitIds: transitIds,
  );

  ItineraryLeg withTransitIds(TransitIds? value) => ItineraryLeg(
    mode: mode,
    from: from,
    to: to,
    startTime: startTime,
    endTime: endTime,
    otp: otp,
    scheduledStartTime: scheduledStartTime,
    isRealtime: isRealtime,
    line: line,
    intermediateStops: intermediateStops,
    points: points,
    distanceMeters: distanceMeters,
    alerts: alerts,
    expectedDelay: expectedDelay,
    boardingCongestion: boardingCongestion,
    alightingCongestion: alightingCongestion,
    transitIds: value,
  );

  /// Retard respecte de l'horari (positiu = tard), si hi ha temps real.
  int? get delayMinutes {
    final scheduled = scheduledStartTime;
    if (!isRealtime || scheduled == null) return null;
    return (startTime.difference(scheduled).inSeconds / 60).round();
  }

  /// Color per dibuixar el tram: el de la línia o el del mitjà (a peu,
  /// bicicleta).
  Color get color => line?.color ?? mode.color;
}

/// Un itinerari complet, de l'origen al destí.
@immutable
class Itinerary {
  const Itinerary({
    required this.legs,
    this.reliability,
    this.congestionLevel,
    this.arrivalEstimate,
  });

  /// Trams en ordre. Mai buit.
  final List<ItineraryLeg> legs;

  /// Fiabilitat de la ruta (US #34). Null sense transport públic.
  final RouteReliability? reliability;

  /// Afluència de la parada més plena de la ruta (US #196). Null si no se'n
  /// tenen dades.
  final CongestionLevel? congestionLevel;

  /// Si s'arriba a l'hora demanada (US #29). Null si no se n'ha demanat cap.
  final ArrivalEstimate? arrivalEstimate;

  /// Els mateixos trams amb canvis (noms, disponibilitat de bicis...): la
  /// resta de dades de la ruta es conserva.
  Itinerary withLegs(List<ItineraryLeg> value) => Itinerary(
    legs: value,
    reliability: reliability,
    congestionLevel: congestionLevel,
    arrivalEstimate: arrivalEstimate,
  );

  /// Parades on s'espera aglomeració, en ordre. Un transbord dins la mateixa
  /// estació hi surt un sol cop, amb el nivell més alt.
  List<CrowdedStop> get crowdedStops {
    final stops = <String, StopCongestion>{};
    for (final leg in legs) {
      for (final (place, congestion) in [
        (leg.from, leg.boardingCongestion),
        (leg.to, leg.alightingCongestion),
      ]) {
        if (congestion == null || !congestion.level.isCrowded) continue;
        final known = stops[place.name];
        if (known == null || congestion.level.index > known.level.index) {
          stops[place.name] = congestion;
        }
      }
    }
    return [
      for (final MapEntry(:key, :value) in stops.entries)
        (name: key, congestion: value),
    ];
  }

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

  /// Metres en bicicleta (pròpia o compartida).
  double get bikeDistanceMeters => legs
      .where((leg) => leg.mode.isCycling)
      .fold(0, (total, leg) => total + (leg.distanceMeters ?? 0));

  bool get hasTransit => legs.any((leg) => leg.mode.isTransit);

  bool get usesOwnBike => legs.any((leg) => leg.mode == LegMode.bike);

  bool get usesBikeShare => legs.any((leg) => leg.mode == LegMode.bikeShare);

  /// Combina bicicleta i transport públic (US #21).
  bool get isMultimodal => hasTransit && legs.any((leg) => leg.mode.isCycling);

  /// Mitjà principal, per agrupar l'itinerari al planificador: transport
  /// públic si n'hi ha; si no, bici compartida, bici pròpia o a peu.
  LegMode get mainMode {
    if (hasTransit) return transitLegs.first.mode;
    if (usesBikeShare) return LegMode.bikeShare;
    if (usesOwnBike) return LegMode.bike;
    return LegMode.walk;
  }

  /// Incidències oficials de la ruta, cadascuna un sol cop encara que
  /// afecti diversos trams.
  List<ItineraryAlert> get alerts {
    final seen = <String>{};
    return [
      for (final leg in legs)
        for (final alert in leg.alerts)
          if (alert.id == null || seen.add(alert.id!)) alert,
    ];
  }

  /// El mateix itinerari amb nom per a l'origen i el destí.
  ///
  /// `GET /routes` no els dona nom (són els punts que ha enviat l'app), de
  /// manera que s'hi posa el del planificador, p. ex. "La meva ubicació".
  Itinerary withEndpointNames({
    required String origin,
    required String destination,
  }) {
    final named = [...legs];
    ItineraryLeg rename(ItineraryLeg leg, {String? from, String? to}) =>
        leg.withPlaces(
          from: from == null || leg.from.name.isNotEmpty
              ? null
              : leg.from.withName(from),
          to: to == null || leg.to.name.isNotEmpty ? null : leg.to.withName(to),
        );

    named[0] = rename(named.first, from: origin);
    named[named.length - 1] = rename(named.last, to: destination);
    return withLegs(named);
  }

  /// L'`itinerary` de `POST /me/favourite-routes` (#187): de cada tram, el
  /// mitjà, les hores i els extrems, amb els ids de la nostra base de dades.
  /// Un tram de transport públic hi porta la línia i les dues parades, com
  /// una parada desada, i no el viatge d'aquell dia.
  ///
  /// Retorna null si no es pot construir: un tram de transport sense línia
  /// ni parades de la base de dades (itinerari que no ve de l'API) o més de
  /// 20 trams.
  Map<String, dynamic>? toFavouritePayload() {
    if (legs.isEmpty || legs.length > 20) return null;

    final payloadLegs = <Map<String, dynamic>>[];
    for (final leg in legs) {
      final ids = leg.transitIds;
      if (leg.mode.isTransit && ids == null) return null;

      Map<String, dynamic> place(ItineraryPlace value, String? stopId) => {
        'lat': value.point.latitude,
        'lon': value.point.longitude,
        'stopId': ?stopId,
        'stationId': ?value.stationId,
      };

      payloadLegs.add({
        'mode': switch (leg.mode) {
          LegMode.walk => 'WALK',
          LegMode.bike => 'BIKE',
          LegMode.bikeShare => 'BIKE_SHARE',
          _ => 'PUBLIC_TRANSPORT',
        },
        'startTime': leg.startTime.millisecondsSinceEpoch,
        'endTime': leg.endTime.millisecondsSinceEpoch,
        'from': place(leg.from, ids?.fromStopId),
        'to': place(leg.to, ids?.toStopId),
        'routeId': ?ids?.routeId,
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
