import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_page.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';

/// Tot el que cal per prellenar el full de programar un trajecte (US #273):
/// d'un itinerari, d'una ruta desada o del que sigui.
@immutable
class ScheduleTripDraft {
  const ScheduleTripDraft({
    required this.origin,
    required this.destination,
    required this.suggestedName,
    this.favouriteRouteId,
    this.timeMode,
    this.minuteOfDay,
    this.weekdays = const {},
    this.date,
    this.durationMinutes,
  });

  /// Del detall d'un itinerari: surt a l'hora de l'itinerari, el dia que
  /// és, i es proposa el nom del destí. El detall no sap què va cercar
  /// l'usuari (hora d'arribada o de sortida), així que es parteix de la
  /// sortida de l'itinerari.
  factory ScheduleTripDraft.fromItinerary(Itinerary itinerary) {
    final start = itinerary.startTime.toLocal();
    return ScheduleTripDraft(
      origin: ScheduledTripPlace(
        name: itinerary.origin.name,
        point: itinerary.origin.point,
      ),
      destination: ScheduledTripPlace(
        name: itinerary.destination.name,
        point: itinerary.destination.point,
      ),
      suggestedName: itinerary.destination.name,
      timeMode: ScheduledTripTimeMode.departAt,
      minuteOfDay: start.hour * 60 + start.minute,
      date: ScheduledTrip.dateOnly(start),
      durationMinutes: _minutes(itinerary.duration),
    );
  }

  /// D'una recomanació de la pantalla principal (US #30): els mateixos
  /// origen i destí, el mateix tipus d'hora (sortida o arribada), la mateixa
  /// hora habitual i, com que és un patró, es repeteix els dies de la
  /// recomanació. El nom proposat és el del destí.
  factory ScheduleTripDraft.fromRecommendation(
    MobilityRecommendation recommendation,
  ) {
    return ScheduleTripDraft(
      origin: ScheduledTripPlace(
        name: recommendation.origin.label,
        point: recommendation.origin.point,
      ),
      destination: ScheduledTripPlace(
        name: recommendation.destination.label,
        point: recommendation.destination.point,
      ),
      suggestedName: recommendation.destination.label,
      timeMode: recommendation.timePreference == TimePreference.arriveBy
          ? ScheduledTripTimeMode.arriveBy
          : ScheduledTripTimeMode.departAt,
      minuteOfDay: recommendation.usualMinuteOfDay,
      weekdays: recommendation.weekdays.toSet(),
    );
  }

  /// D'una ruta desada: l'hora i el tipus d'hora que té la ruta, i la
  /// durada de l'itinerari desat si es pot calcular. Retorna null si la
  /// ruta no té trams.
  static ScheduleTripDraft? fromFavouriteRoute(FavouriteRoute route) {
    final first = route.firstStretch;
    final last = route.lastStretch;
    if (first == null || last == null) return null;

    final start = ScheduledTrip.parseMinuteOfDay(route.route.startTime);
    final end = ScheduledTrip.parseMinuteOfDay(route.route.endTime);
    // Si arriba després de mitjanit, la resta surt negativa.
    final duration = start == null || end == null
        ? null
        : _minutes(Duration(minutes: (end - start) % (24 * 60)));
    return ScheduleTripDraft(
      origin: _placeOf(first.from),
      destination: _placeOf(last.to),
      suggestedName: route.name,
      favouriteRouteId: route.favouriteRouteId,
      timeMode: route.timePreference == TimePreference.arriveBy
          ? ScheduledTripTimeMode.arriveBy
          : ScheduledTripTimeMode.departAt,
      minuteOfDay: ScheduledTrip.parseMinuteOfDay(route.targetTime) ?? start,
      weekdays: route.weekdays.toSet(),
      durationMinutes: duration,
    );
  }

  final ScheduledTripPlace origin;
  final ScheduledTripPlace destination;
  final String suggestedName;
  final String? favouriteRouteId;
  final ScheduledTripTimeMode? timeMode;
  final int? minuteOfDay;

  /// Dies de la setmana de la ruta desada; si n'hi ha, el trajecte es
  /// repeteix aquests dies. Si és buit, és d'un sol cop.
  final Set<Weekday> weekdays;

  /// Dia proposat; si és null, el que es passi a [showScheduleTripSheet].
  final DateTime? date;
  final int? durationMinutes;

  static int? _minutes(Duration duration) {
    final minutes = (duration.inSeconds / 60).ceil();
    return minutes > 0 ? minutes : null;
  }

  static ScheduledTripPlace _placeOf(StretchLocation location) {
    final name = location.name?.trim();
    return ScheduledTripPlace(
      name: name == null || name.isEmpty ? tr('Punt al mapa') : name,
      point: location.point,
    );
  }
}

/// Obre el full de programar un trajecte prellenat amb [draft]. [onSave]
/// es crida amb el trajecte (sense id) quan l'usuari el desa.
Future<void> showScheduleTripSheet(
  BuildContext context,
  ScheduleTripDraft draft, {
  required ValueChanged<ScheduledTrip> onSave,
  DateTime? date,
  DateTime? today,
  GoogleCalendarService? googleCalendar,
}) {
  final google = googleCalendar ?? GoogleCalendarService.instance;
  // Sense esperar-lo: el commutador surt quan se sap que el compte hi és.
  unawaited(google.refresh());
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ListenableBuilder(
      listenable: google,
      builder: (context, _) => ScheduledTripSheet(
        today: today ?? DateTime.now(),
        initialDate: draft.date ?? date,
        origin: draft.origin,
        destination: draft.destination,
        suggestedName: draft.suggestedName,
        favouriteRouteId: draft.favouriteRouteId,
        initialTimeMode: draft.timeMode,
        initialMinuteOfDay: draft.minuteOfDay,
        initialRecurrence: draft.weekdays.isEmpty
            ? ScheduledTripRecurrence.once
            : ScheduledTripRecurrence.weekly,
        initialWeekdays: draft.weekdays,
        durationMinutes: draft.durationMinutes,
        showGoogleSync: google.status.available,
        googleConnected: google.status.connected,
        onSave: onSave,
      ),
    ),
  );
}

/// El que es diu en desar [trip]: [done], o que no s'ha pogut copiar a Google
/// Calendar. En aquest cas torna a mirar si el compte encara hi és connectat.
String savedTripMessage(
  ScheduledTrip? trip,
  String done,
  GoogleCalendarService googleCalendar,
) {
  if (trip == null || !trip.isMissingInGoogle) return done;
  unawaited(googleCalendar.refresh());
  return tr('Trajecte desat, però no s’ha pogut afegir a Google Calendar.');
}

/// Programa un trajecte des d'un itinerari o d'una ruta desada: demana
/// iniciar sessió si cal, obre el full prellenat i, en desar, afegeix el
/// trajecte i avisa amb un «Veure» que obre el calendari. Retorna si s'ha
/// desat.
Future<bool> scheduleTrip(
  BuildContext context,
  ScheduleTripDraft draft, {
  ScheduledTripsService? service,
  SavedRoutesViewModel? savedRoutes,
  GoogleCalendarService? googleCalendar,
}) async {
  if (!SessionService.instance.isSignedIn) {
    final wentToSignIn = await askToSignIn(
      context,
      title: tr('Inicia sessió per programar trajectes'),
    );
    if (!wentToSignIn || !SessionService.instance.isSignedIn) return false;
    if (!context.mounted) return false;
  }

  final trips = service ?? ScheduledTripsService.instance;
  final google = googleCalendar ?? GoogleCalendarService.instance;
  final messenger = ScaffoldMessenger.of(context);
  ScheduledTrip? toSave;
  await showScheduleTripSheet(
    context,
    draft,
    googleCalendar: google,
    onSave: (trip) => toSave = trip,
  );
  final trip = toSave;
  if (trip == null) return false;

  final ScheduledTrip? saved;
  try {
    saved = await trips.add(trip);
  } on ScheduledTripsException catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
    return false;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          savedTripMessage(saved, tr('Trajecte programat'), google),
        ),
        action: SnackBarAction(
          label: tr('Veure'),
          onPressed: () {
            if (!context.mounted) return;
            unawaited(
              openScheduledTrips(
                context,
                savedRoutes: savedRoutes,
                service: service,
                googleCalendar: googleCalendar,
              ),
            );
          },
        ),
      ),
    );
  return true;
}
