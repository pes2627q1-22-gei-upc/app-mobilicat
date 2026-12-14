import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Hora fixa dels tests de recomanacions.
final DateTime sampleNow = DateTime.utc(2026, 12, 14, 7, 10);

/// «Cap a la feina?» els feiners cap a les 08:30, amb sortida d'aquí a 10 min.
MobilityRecommendation sampleRecommendation({
  String id = 'rec_42',
  String origin = 'Casa',
  DateTime? now,
  FrequentPlaceType kind = FrequentPlaceType.work,
  String destination = 'Campus Nord',
  List<Weekday>? weekdays,
  TimePreference timePreference = TimePreference.departAt,
  int timesSeen = 12,
  bool withSuggestion = true,
  Duration leaveIn = const Duration(minutes: 10),
}) {
  return MobilityRecommendation(
    id: id,
    origin: RecommendationPlace(
      label: origin,
      point: const LatLng(41.387, 2.17),
    ),
    destination: RecommendationPlace(
      label: destination,
      point: const LatLng(41.388, 2.113),
    ),
    destinationKind: kind,
    weekdays:
        weekdays ??
        const [
          Weekday.monday,
          Weekday.tuesday,
          Weekday.wednesday,
          Weekday.thursday,
          Weekday.friday,
        ],
    usualMinuteOfDay: 8 * 60 + 30,
    timePreference: timePreference,
    timesSeen: timesSeen,
    confidence: 0.85,
    suggestion: withSuggestion
        ? RecommendationSuggestion(
            leaveAt: (now ?? sampleNow).add(leaveIn),
            vehicleDeparture: (now ?? sampleNow).add(
              leaveIn + const Duration(minutes: 8),
            ),
            lineName: 'L3',
            lineColor: const Color(0xFF33A02C),
            lineTextColor: Colors.white,
            stopName: 'Plaça Catalunya',
          )
        : null,
  );
}
