import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

// Rutes multimodals de prova (US #21): bici compartida fins al metro, i
// trams de `GET /routes` en JSON. Coordenades reals; hores inventades.

Map<String, dynamic> _point(double lat, double lon) => {
  'type': 'Point',
  'coordinates': [lon, lat],
};

Map<String, dynamic> stretchPlace(
  String? name,
  double lat,
  double lon, {
  String? stationId,
}) => {
  'name': name,
  'point': _point(lat, lon),
  'stopId': null,
  'stationId': stationId,
};

Map<String, dynamic> _line(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) => {
  'type': 'LineString',
  'coordinates': [
    [lon1, lat1],
    [lon2, lat2],
  ],
};

/// Tram de carrer (`WALK`, `BIKE`, `BIKE_SHARE`, `CAR`) de `GET /routes`.
Map<String, dynamic> streetStretch(
  String mode, {
  required String start,
  required String end,
  required Map<String, dynamic> from,
  required Map<String, dynamic> to,
  int meters = 500,
}) {
  final a = (from['point'] as Map)['coordinates'] as List;
  final b = (to['point'] as Map)['coordinates'] as List;
  return {
    'mode': mode,
    'startTime': start,
    'endTime': end,
    'distanceMeters': meters,
    'from': from,
    'to': to,
    'geometry': _line(
      a[1] as double,
      a[0] as double,
      b[1] as double,
      b[0] as double,
    ),
  };
}

/// Tram de metro L3 de `GET /routes`.
Map<String, dynamic> subwayStretch({
  required String start,
  required String end,
  required Map<String, dynamic> from,
  required Map<String, dynamic> to,
}) => {
  ...streetStretch(
    'PUBLIC_TRANSPORT',
    start: start,
    end: end,
    from: from,
    to: to,
  ),
  'transitMode': 'SUBWAY',
  'lineShortName': 'L3',
  'color': '#1EB53A',
  'textColor': '#FFFFFF',
};

final Map<String, dynamic> _origin = stretchPlace(null, 41.3800, 2.1600);
final Map<String, dynamic> _stationA = stretchPlace(
  'Bicing 101 - Pl. Espanya',
  41.3750,
  2.1490,
  stationId: 'st-101',
);
final Map<String, dynamic> _stationB = stretchPlace(
  'Bicing 202 - Catalunya',
  41.3866,
  2.1700,
  stationId: 'st-202',
);
final Map<String, dynamic> _catalunya = stretchPlace(
  'Catalunya',
  41.3864,
  2.1686,
);
final Map<String, dynamic> _diagonal = stretchPlace(
  'Diagonal',
  41.3960,
  2.1613,
);
final Map<String, dynamic> _destination = stretchPlace(null, 41.3990, 2.1600);

/// A peu → bici compartida (A → B) → a peu → L3 → a peu. 30 min.
Map<String, dynamic> bikeShareThenSubwayRoute() => {
  'stretches': [
    streetStretch(
      'WALK',
      start: '2026-12-11T08:00:00Z',
      end: '2026-12-11T08:03:00Z',
      from: _origin,
      to: _stationA,
      meters: 200,
    ),
    streetStretch(
      'BIKE_SHARE',
      start: '2026-12-11T08:04:00Z',
      end: '2026-12-11T08:14:00Z',
      from: _stationA,
      to: _stationB,
      meters: 2600,
    ),
    streetStretch(
      'WALK',
      start: '2026-12-11T08:14:00Z',
      end: '2026-12-11T08:16:00Z',
      from: _stationB,
      to: _catalunya,
      meters: 120,
    ),
    subwayStretch(
      start: '2026-12-11T08:18:00Z',
      end: '2026-12-11T08:25:00Z',
      from: _catalunya,
      to: _diagonal,
    ),
    streetStretch(
      'WALK',
      start: '2026-12-11T08:25:00Z',
      end: '2026-12-11T08:30:00Z',
      from: _diagonal,
      to: _destination,
      meters: 300,
    ),
  ],
};

/// Només bici compartida: a peu → bici (A → B) → a peu. 25 min.
Map<String, dynamic> bikeShareOnlyRoute() => {
  'stretches': [
    streetStretch(
      'WALK',
      start: '2026-12-11T08:00:00Z',
      end: '2026-12-11T08:03:00Z',
      from: _origin,
      to: _stationA,
      meters: 200,
    ),
    streetStretch(
      'BIKE_SHARE',
      start: '2026-12-11T08:03:00Z',
      end: '2026-12-11T08:20:00Z',
      from: _stationA,
      to: _stationB,
      meters: 4000,
    ),
    streetStretch(
      'WALK',
      start: '2026-12-11T08:20:00Z',
      end: '2026-12-11T08:25:00Z',
      from: _stationB,
      to: _destination,
      meters: 350,
    ),
  ],
};

/// Bici pròpia porta a porta: 18 min, 4,2 km.
Map<String, dynamic> ownBikeRoute() => {
  'stretches': [
    streetStretch(
      'BIKE',
      start: '2026-12-11T08:00:00Z',
      end: '2026-12-11T08:18:00Z',
      from: _origin,
      to: _destination,
      meters: 4200,
    ),
  ],
};

/// Només a peu: 40 min.
Map<String, dynamic> walkOnlyRoute() => {
  'stretches': [
    streetStretch(
      'WALK',
      start: '2026-12-11T08:00:00Z',
      end: '2026-12-11T08:40:00Z',
      from: _origin,
      to: _destination,
      meters: 3000,
    ),
  ],
};

/// Cotxe: l'app no l'ofereix.
Map<String, dynamic> carRoute() => {
  'stretches': [
    streetStretch(
      'CAR',
      start: '2026-12-11T08:00:00Z',
      end: '2026-12-11T08:10:00Z',
      from: _origin,
      to: _destination,
    ),
  ],
};

/// Itinerari ja llegit: a peu → bici compartida → a peu → L3 → a peu.
Itinerary bikeShareItinerary() {
  DateTime at(int minute) => DateTime(2026, 12, 11, 9, minute);
  const origin = ItineraryPlace(name: 'Casa', point: LatLng(41.38, 2.16));
  const stationA = ItineraryPlace(
    name: 'Bicing 101 - Pl. Espanya',
    point: LatLng(41.375, 2.149),
    stationId: 'st-101',
  );
  const stationB = ItineraryPlace(
    name: 'Bicing 202 - Catalunya',
    point: LatLng(41.3866, 2.17),
    stationId: 'st-202',
  );
  const catalunya = ItineraryPlace(
    name: 'Catalunya',
    point: LatLng(41.3864, 2.1686),
  );
  const diagonal = ItineraryPlace(
    name: 'Diagonal',
    point: LatLng(41.396, 2.1613),
  );
  const work = ItineraryPlace(name: 'Feina', point: LatLng(41.399, 2.16));

  return Itinerary(
    legs: [
      ItineraryLeg(
        mode: LegMode.walk,
        from: origin,
        to: stationA,
        startTime: at(0),
        endTime: at(3),
        distanceMeters: 200,
      ),
      ItineraryLeg(
        mode: LegMode.bikeShare,
        from: stationA,
        to: stationB,
        startTime: at(4),
        endTime: at(14),
        distanceMeters: 2600,
        points: const [LatLng(41.375, 2.149), LatLng(41.3866, 2.17)],
      ),
      ItineraryLeg(
        mode: LegMode.walk,
        from: stationB,
        to: catalunya,
        startTime: at(14),
        endTime: at(16),
        distanceMeters: 120,
      ),
      ItineraryLeg(
        mode: LegMode.subway,
        from: catalunya,
        to: diagonal,
        startTime: at(18),
        endTime: at(25),
        line: const ItineraryLine(shortName: 'L3', color: Color(0xFF1EB53A)),
      ),
      ItineraryLeg(
        mode: LegMode.walk,
        from: diagonal,
        to: work,
        startTime: at(25),
        endTime: at(30),
        distanceMeters: 300,
      ),
    ],
  );
}
