import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/scheduled_trip.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_screen.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:app_mobilicat/features/routes/widgets/scheduled_trip_sheet.dart';
import 'package:flutter/material.dart';

/// Obre el calendari de trajectes programats (US #272). Si no hi ha sessió,
/// primer demana iniciar-la, com la resta de funcions del compte.
Future<void> openScheduledTrips(
  BuildContext context, {
  required SavedRoutesViewModel savedRoutes,
  ScheduledTripsService? service,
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
      builder: (context) =>
          ScheduledTripsPage(savedRoutes: savedRoutes, service: service),
    ),
  );
}

/// El calendari de trajectes programats connectat al servei: la vista
/// ([ScheduledTripsScreen]) més el que passa en tocar un trajecte o
/// programar-ne un de nou.
class ScheduledTripsPage extends StatefulWidget {
  const ScheduledTripsPage({
    required this.savedRoutes,
    super.key,
    this.service,
    this.clock,
  });

  /// De les rutes desades surten els trajectes nous.
  final SavedRoutesViewModel savedRoutes;

  /// Per als tests; per defecte, el de l'app.
  final ScheduledTripsService? service;

  /// Per als tests; per defecte, l'hora real.
  final DateTime Function()? clock;

  @override
  State<ScheduledTripsPage> createState() => _ScheduledTripsPageState();
}

class _ScheduledTripsPageState extends State<ScheduledTripsPage> {
  late final ScheduledTripsService _service =
      widget.service ?? ScheduledTripsService.instance;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit(ScheduledTrip trip) async {
    await _showSheet(
      ScheduledTripSheet(
        today: _now,
        initial: trip,
        showGoogleSync: false,
        onSave: (updated) {
          unawaited(_service.update(updated));
          _showMessage(tr('Trajecte desat'));
        },
        onDelete: (removed) {
          unawaited(_service.remove(removed.id));
          _showMessage(tr('Trajecte esborrat'));
        },
      ),
    );
  }

  Future<void> _add(DateTime day) async {
    final routes = [
      for (final route in widget.savedRoutes.routes)
        if (route.firstStretch != null && route.lastStretch != null) route,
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

    await _showSheet(
      ScheduledTripSheet(
        today: _now,
        initialDate: day,
        origin: _placeOf(route.firstStretch!.from),
        destination: _placeOf(route.lastStretch!.to),
        suggestedName: route.name,
        favouriteRouteId: route.favouriteRouteId,
        showGoogleSync: false,
        onSave: (trip) {
          unawaited(_service.add(trip));
          _showMessage(tr('Trajecte desat'));
        },
      ),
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
      listenable: _service,
      builder: (context, _) => ScheduledTripsScreen(
        trips: _service.trips,
        today: _now,
        showGoogleSync: false,
        onAdd: _add,
        onTapTrip: _edit,
      ),
    );
  }
}

/// Origen o destí d'una ruta desada, amb el punt si se'n coneix.
ScheduledTripPlace _placeOf(StretchLocation location) {
  final name = location.name?.trim();
  return ScheduledTripPlace(
    name: name == null || name.isEmpty ? tr('Punt al mapa') : name,
    point: location.point,
  );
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
                  ListTile(
                    leading: Icon(
                      Icons.bookmark_rounded,
                      color: AppTheme.primaryOf(context),
                    ),
                    title: Text(route.name),
                    subtitle: Text(
                      '${_placeOf(route.firstStretch!.from).name} → '
                      '${_placeOf(route.lastStretch!.to).name}',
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
