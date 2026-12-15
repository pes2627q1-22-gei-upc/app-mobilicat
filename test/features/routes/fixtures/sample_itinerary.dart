import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

// Itinerari de prova per als tests: un transbord (L3 i L5 de metro), un tram
// en temps real amb retard, un amb horari teòric i una incidència.
// Coordenades reals de les estacions; hores inventades.

const _balmes = ItineraryPlace(
  name: 'Carrer de Balmes, 12',
  point: LatLng(41.38585, 2.16545),
);
const _catalunyaL3 = ItineraryPlace(
  name: 'Catalunya',
  point: LatLng(41.38640, 2.16860),
);
const _diagonalL3 = ItineraryPlace(
  name: 'Diagonal',
  point: LatLng(41.39675, 2.15940),
);
const _diagonalL5 = ItineraryPlace(
  name: 'Diagonal',
  point: LatLng(41.39610, 2.16110),
);
const _sagradaFamiliaL5 = ItineraryPlace(
  name: 'Sagrada Família',
  point: LatLng(41.40360, 2.17470),
);
const _basilica = ItineraryPlace(
  name: 'Basílica de la Sagrada Família',
  point: LatLng(41.40365, 2.17590),
);

const _l3 = Color(0xFF339933);
const _l5 = Color(0xFF0074BE);

/// Itinerari de prova amb un transbord: L3 i L5 de metro.
///
/// Amb [withOtp], cada tram du els identificadors d'OTP i, els de metro, la
/// línia i les parades de la base de dades, com si vingués de l'API, i es pot
/// desar.
// ignore: avoid_positional_boolean_parameters
Itinerary sampleItinerary([DateTime? day, bool withOtp = false]) {
  final base = day ?? DateTime.now();
  DateTime at(int hour, int minute) =>
      DateTime(base.year, base.month, base.day, hour, minute);

  return Itinerary(
    legs: [
      ItineraryLeg(
        mode: LegMode.walk,
        otp: withOtp ? const OtpLegRef(mode: 'WALK') : null,
        from: _balmes,
        to: _catalunyaL3,
        startTime: at(9, 0),
        endTime: at(9, 4),
        distanceMeters: 300,
        points: const [
          LatLng(41.38585, 2.16545),
          LatLng(41.38610, 2.16700),
          LatLng(41.38640, 2.16860),
        ],
      ),
      ItineraryLeg(
        mode: LegMode.subway,
        otp: withOtp
            ? const OtpLegRef(
                mode: 'SUBWAY',
                fromStopId: 'TMB:1.111',
                toStopId: 'TMB:1.112',
                tripId: 'TMB:trip-l3',
              )
            : null,
        transitIds: withOtp
            ? const TransitIds(
                routeId: 'route-l3',
                fromStopId: 'stop-catalunya-l3',
                toStopId: 'stop-diagonal-l3',
              )
            : null,
        from: _catalunyaL3,
        to: _diagonalL3,
        startTime: at(9, 8),
        scheduledStartTime: at(9, 6),
        endTime: at(9, 13),
        isRealtime: true,
        line: const ItineraryLine(
          shortName: 'L3',
          color: _l3,
          headsign: 'Trinitat Nova',
        ),
        intermediateStops: [
          ItineraryStop(
            name: 'Passeig de Gràcia',
            point: const LatLng(41.39160, 2.16500),
            time: at(9, 10),
          ),
        ],
        points: const [
          LatLng(41.38640, 2.16860),
          LatLng(41.39160, 2.16500),
          LatLng(41.39675, 2.15940),
        ],
      ),
      ItineraryLeg(
        mode: LegMode.walk,
        otp: withOtp ? const OtpLegRef(mode: 'WALK') : null,
        from: _diagonalL3,
        to: _diagonalL5,
        startTime: at(9, 13),
        endTime: at(9, 16),
        distanceMeters: 180,
        points: const [
          LatLng(41.39675, 2.15940),
          LatLng(41.39640, 2.16030),
          LatLng(41.39610, 2.16110),
        ],
      ),
      ItineraryLeg(
        mode: LegMode.subway,
        otp: withOtp
            ? const OtpLegRef(
                mode: 'SUBWAY',
                fromStopId: 'TMB:2.221',
                toStopId: 'TMB:2.222',
                tripId: 'TMB:trip-l5',
              )
            : null,
        transitIds: withOtp
            ? const TransitIds(
                routeId: 'route-l5',
                fromStopId: 'stop-diagonal-l5',
                toStopId: 'stop-sagrada-familia-l5',
              )
            : null,
        from: _diagonalL5,
        to: _sagradaFamiliaL5,
        startTime: at(9, 18),
        endTime: at(9, 23),
        line: const ItineraryLine(
          shortName: 'L5',
          color: _l5,
          headsign: 'Vall d’Hebron',
        ),
        intermediateStops: [
          ItineraryStop(
            name: 'Verdaguer',
            point: const LatLng(41.39940, 2.16730),
            time: at(9, 20),
          ),
        ],
        points: const [
          LatLng(41.39610, 2.16110),
          LatLng(41.39940, 2.16730),
          LatLng(41.40360, 2.17470),
        ],
        alerts: const [
          ItineraryAlert(
            title: 'Ascensor fora de servei a Sagrada Família',
            description:
                'L’ascensor de la sortida Marina no funciona. Fes servir les '
                'escales mecàniques de la sortida Provença.',
          ),
        ],
      ),
      ItineraryLeg(
        mode: LegMode.walk,
        otp: withOtp ? const OtpLegRef(mode: 'WALK') : null,
        from: _sagradaFamiliaL5,
        to: _basilica,
        startTime: at(9, 23),
        endTime: at(9, 26),
        distanceMeters: 170,
        points: const [LatLng(41.40360, 2.17470), LatLng(41.40365, 2.17590)],
      ),
    ],
  );
}
