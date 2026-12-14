import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_api_service.dart';
import 'package:app_mobilicat/features/routes/services/google_calendar_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_api_service.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/schedule_trip_actions.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';

/// Obre el calendari de trajectes programats (US #272). Si no hi ha sessió,
/// primer demana iniciar-la, com la resta de funcions del compte.
Future<void> openScheduledTrips(
  BuildContext context, {
  SavedRoutesViewModel? savedRoutes,
  ScheduledTripsService? service,
  GoogleCalendarService? googleCalendar,
}) async {
  if (!SessionService.instance.isSignedIn) {
    final wentToSignIn = await askToSignIn(
      context,
      title: tr('Inicia sessió per programar trajectes'),
    );
    if (!wentToSignIn || !SessionService.instance.isSignedIn) return;
    if (!context.mounted) return;
  }
  await Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (context) => ScheduledTripsPage(
        savedRoutes: savedRoutes,
        service: service,
        googleCalendar: googleCalendar,
      ),
    ),
  );
}

/// El calendari de trajectes programats connectat al servei: la vista
/// ([ScheduledTripsScreen]) més el que passa en tocar un trajecte o
/// programar-ne un de nou.
class ScheduledTripsPage extends StatefulWidget {
  const ScheduledTripsPage({
    super.key,
    this.savedRoutes,
    this.service,
    this.googleCalendar,
    this.clock,
  });

  /// De les rutes desades surten els trajectes nous. Si és null, la pàgina
  /// carrega les seves.
  final SavedRoutesViewModel? savedRoutes;

  /// Per als tests; per defecte, el de l'app.
  final ScheduledTripsService? service;

  /// Per als tests; per defecte, el de l'app.
  final GoogleCalendarService? googleCalendar;

  /// Per als tests; per defecte, l'hora real.
  final DateTime Function()? clock;

  @override
  State<ScheduledTripsPage> createState() => _ScheduledTripsPageState();
}

class _ScheduledTripsPageState extends State<ScheduledTripsPage> {
  late final ScheduledTripsService _service =
      widget.service ?? ScheduledTripsService.instance;

  late final GoogleCalendarService _google =
      widget.googleCalendar ?? GoogleCalendarService.instance;

  late final SavedRoutesViewModel _savedRoutes =
      widget.savedRoutes ?? SavedRoutesViewModel();

  @override
  void initState() {
    super.initState();
    if (widget.savedRoutes == null) unawaited(_savedRoutes.load());
    // Pot haver-hi canvis fets des d'un altre dispositiu.
    unawaited(_run(_service.refresh));
    unawaited(_google.refresh());
  }

  @override
  void dispose() {
    if (widget.savedRoutes == null) _savedRoutes.dispose();
    super.dispose();
  }

  DateTime get _now => (widget.clock ?? DateTime.now)();

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Fa [action] i n'explica el resultat: [done], si n'hi ha, o l'error.
  Future<void> _run(Future<void> Function() action, {String? done}) async {
    var message = done;
    try {
      await action();
    } on ScheduledTripsException catch (error) {
      message = error.message;
    }
    if (mounted && message != null) _showMessage(message);
  }

  /// Desa un trajecte amb [action] i diu si no s'ha pogut copiar a Google.
  Future<void> _save(Future<ScheduledTrip?> Function() action) async {
    ScheduledTrip? saved;
    await _run(() async {
      saved = await action();
      if (!mounted) return;
      _showMessage(savedTripMessage(saved, tr('Trajecte desat'), _google));
    });
  }

  Future<void> _toggleGoogle(bool connect) async {
    if (!connect && !await _confirmDisconnect()) return;
    var message = connect
        ? tr('Google Calendar connectat. Obre un trajecte per afegir-l’hi.')
        : tr('Google Calendar desconnectat.');
    try {
      final done = connect
          ? await _google.connect()
          : await _google.disconnect();
      if (!done) return;
      // El backend ha canviat què hi ha a Google.
      unawaited(_run(_service.refresh));
    } on GoogleCalendarException catch (error) {
      message = error.message;
    }
    if (mounted) _showMessage(message);
  }

  Future<bool> _confirmDisconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Vols desconnectar Google Calendar?')),
        content: Text(
          tr(
            'Els trajectes deixaran de sincronitzar-se. Els que ja són al teu '
            'calendari de Google s’hi quedaran.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Desconnecta')),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _edit(ScheduledTrip trip) async {
    await _showSheet(
      ScheduledTripSheet(
        today: _now,
        initial: trip,
        showGoogleSync: _google.status.available,
        googleConnected: _google.status.connected,
        onSave: (updated) => unawaited(_save(() => _service.update(updated))),
        onDelete: (removed) => unawaited(
          _run(
            () => _service.remove(removed.id),
            done: tr('Trajecte esborrat'),
          ),
        ),
      ),
    );
  }

  Future<void> _add(DateTime day) async {
    final routes = [
      for (final route in _savedRoutes.routes)
        if (ScheduleTripDraft.fromFavouriteRoute(route) != null) route,
    ];
    if (routes.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Programa un trajecte')),
          content: Text(
            tr(
              'Desa una ruta o obre un itinerari per programar-ne un '
              'trajecte.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('D’acord')),
            ),
          ],
        ),
      );
      return;
    }

    final route = await showModalBottomSheet<FavouriteRoute>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _RoutePicker(routes: routes),
    );
    if (route == null || !mounted) return;

    await showScheduleTripSheet(
      context,
      ScheduleTripDraft.fromFavouriteRoute(route)!,
      date: day,
      today: _now,
      googleCalendar: _google,
      onSave: (trip) => unawaited(_save(() => _service.add(trip))),
    );
  }

  Future<void> _showSheet(Widget sheet) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => sheet,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_service, _google]),
      builder: (context, _) => ScheduledTripsScreen(
        trips: _service.trips,
        today: _now,
        showGoogleSync: _google.status.available,
        googleSyncEnabled: _google.status.connected,
        googleAccount: _google.status.account,
        onToggleGoogleSync: _google.busy ? null : _toggleGoogle,
        onAdd: _add,
        onTapTrip: _edit,
      ),
    );
  }
}

/// Llista de rutes desades per triar-ne una i programar-ne un trajecte.
class _RoutePicker extends StatelessWidget {
  const _RoutePicker({required this.routes});

  final List<FavouriteRoute> routes;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              tr('Tria una ruta desada'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final route in routes)
                  if (ScheduleTripDraft.fromFavouriteRoute(route)
                      case final draft?)
                    ListTile(
                      leading: Icon(
                        Icons.bookmark_rounded,
                        color: AppTheme.primaryOf(context),
                      ),
                      title: Text(route.name),
                      subtitle: Text(
                        '${draft.origin.name} → ${draft.destination.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, route),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
