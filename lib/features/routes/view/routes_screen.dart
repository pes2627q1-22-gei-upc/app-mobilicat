import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/routes/model/favourite_route.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/model/route_reminder.dart';
import 'package:app_mobilicat/features/routes/services/route_reminders_service.dart';
import 'package:app_mobilicat/features/routes/services/saved_itineraries_store.dart';
import 'package:app_mobilicat/features/routes/services/scheduled_trips_service.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/schedule_trip_actions.dart';
import 'package:app_mobilicat/features/routes/view/scheduled_trips_page.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourite_stations_store.dart';
import 'package:app_mobilicat/features/routes/viewmodel/saved_routes_viewmodel.dart';
import 'package:flutter/material.dart';

/// Obre una ruta desada al planificador del mapa.
typedef OpenSavedRoute = void Function(
  PlannerPlace origin,
  PlannerPlace destination,
);

/// Pestanya Rutes: les parades i les rutes que l'usuari ha desat (#186).
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({
    required this.onOpenRoute,
    super.key,
    this.viewModel,
    this.stations,
    this.scheduledTrips,
    this.savedItineraries = const SavedItinerariesStore(),
  });

  /// L'itinerari triat de cada ruta desada.
  final SavedItinerariesStore savedItineraries;

  /// Busca les opcions d'ara d'una ruta, amb el seu origen i destí.
  final OpenSavedRoute onOpenRoute;

  /// Per als tests; per defecte, el de l'app.
  final SavedRoutesViewModel? viewModel;

  /// Parades desades. Per als tests; per defecte, les de l'app.
  final FavouriteStationsStore? stations;

  /// Trajectes programats. Per als tests; per defecte, els de l'app.
  final ScheduledTripsService? scheduledTrips;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  late final SavedRoutesViewModel _viewModel;
  late final FavouriteStationsStore _stations =
      widget.stations ?? FavouriteStationsStore.instance;

  @override
  void initState() {
    super.initState();
    _viewModel = widget.viewModel ?? SavedRoutesViewModel();
    unawaited(_viewModel.load());
    unawaited(_stations.load());
  }

  @override
  void dispose() {
    if (widget.viewModel == null) _viewModel.dispose();
    super.dispose();
  }

  void _showMessage(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    unawaited(_stations.load(force: true));
    _showMessage(await _viewModel.refresh());
  }

  Future<void> _removeStation(FavouriteStation station) async {
    _showMessage(
      await _stations.toggle(stationId: station.stationId, name: station.name),
    );
  }

  /// Passa al mapa i hi obre la parada (o hi mostra l'estació de bicis).
  void _openStation(FavouriteStation station) {
    if (station.isBikeStation) {
      final request = station.toShowPointRequest();
      if (request == null) {
        _showMessage(tr('Aquesta estació no es pot veure al mapa.'));
        return;
      }
      MapTargetInbox.instance.post(request);
      return;
    }
    final stop = station.toStop();
    if (stop == null) {
      _showMessage(tr('Aquesta parada no es pot obrir al mapa.'));
      return;
    }
    MapTargetInbox.instance.post(OpenStopRequest(stop));
  }

  /// Parades desades, a sobre de les rutes.
  List<Widget> _stationsSection() {
    final stations = _stations.stations;
    if (stations.isEmpty) return const [];
    return [
      _SectionTitle(tr('Parades desades')),
      for (final station in stations) ...[
        _StationCard(
          station: station,
          onTap: () => _openStation(station),
          onRemove: () => unawaited(_removeStation(station)),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
      _SectionTitle(tr('Rutes desades')),
    ];
  }

  Future<void> _openCalendar() => openScheduledTrips(
    context,
    savedRoutes: _viewModel,
    service: widget.scheduledTrips,
  );

  Future<void> _schedule(FavouriteRoute route) async {
    final draft = ScheduleTripDraft.fromFavouriteRoute(route);
    if (draft == null) {
      _showMessage(tr('Aquesta ruta no es pot programar.'));
      return;
    }
    await scheduleTrip(
      context,
      draft,
      service: widget.scheduledTrips,
      savedRoutes: _viewModel,
    );
  }

  Future<void> _openLogin() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
    );
  }

  /// Origen i destí de la ruta: del primer tram al darrer.
  static (PlannerPlace, PlannerPlace)? placesOf(FavouriteRoute route) {
    final from = route.firstStretch?.from;
    final to = route.lastStretch?.to;
    final fromPoint = from?.point;
    final toPoint = to?.point;
    if (from == null || to == null || fromPoint == null || toPoint == null) {
      return null;
    }
    return (
      PlannerPlace.address(label: _placeName(from), point: fromPoint),
      PlannerPlace.address(label: _placeName(to), point: toPoint),
    );
  }

  /// Obre l'itinerari que es va desar. Les rutes que no en tenen (desades des
  /// d'un altre dispositiu o amb una versió anterior) s'obren al planificador.
  Future<void> _open(FavouriteRoute route) async {
    final saved = await widget.savedItineraries.load(route);
    if (!mounted) return;
    if (saved == null) {
      _searchNow(route);
      return;
    }
    final places = placesOf(route);
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (detailContext) {
          VoidCallback? search(
            PlannerPlace? origin,
            PlannerPlace? destination,
          ) => origin == null || destination == null
              ? null
              : () {
                  Navigator.pop(detailContext);
                  widget.onOpenRoute(origin, destination);
                };
          return RouteDetailScreen(
            itinerary: itineraryOnNextDay(saved, route.weekdays),
            savedRoute: route,
            scheduledTrips: widget.scheduledTrips,
            onSearchNow: search(places?.$1, places?.$2),
            onSwap: search(places?.$2, places?.$1),
          );
        },
      ),
    );
  }

  void _searchNow(FavouriteRoute route) {
    final places = placesOf(route);
    if (places == null) {
      _showMessage(tr('Aquesta ruta no es pot obrir al mapa.'));
      return;
    }
    widget.onOpenRoute(places.$1, places.$2);
  }

  Future<void> _rename(FavouriteRoute route) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(initialName: route.name),
    );
    if (name == null || name == route.name) return;
    final error = await _viewModel.rename(route.favouriteRouteId, name);
    if (error == null) {
      await RouteRemindersService.instance.rename(route.favouriteRouteId, name);
    }
    _showMessage(error);
  }

  Future<void> _delete(FavouriteRoute route) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Vols esborrar aquesta ruta?')),
        content: Text(route.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Esborra')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final error = await _viewModel.delete(route.favouriteRouteId);
    if (error == null) {
      await RouteRemindersService.instance.remove(route.favouriteRouteId);
      await widget.savedItineraries.remove(route.favouriteRouteId);
    }
    _showMessage(error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        centerTitle: false,
        title: Text(
          tr('Rutes'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        actions: [
          IconButton(
            tooltip: tr('Trajectes programats'),
            icon: Icon(
              Icons.calendar_month_rounded,
              color: AppTheme.primaryOf(context),
            ),
            onPressed: _openCalendar,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_viewModel, _stations]),
        builder: (context, _) => switch (_viewModel.status) {
          SavedRoutesStatus.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          SavedRoutesStatus.signedOut => _Message(
            icon: Icons.lock_outline_rounded,
            title: tr('Inicia sessió per veure les teves rutes desades'),
            actionLabel: tr('Inicia sessió'),
            onAction: _openLogin,
          ),
          // Sense parades desades, l'error ocupa tota la pantalla.
          SavedRoutesStatus.error when _stations.stations.isEmpty => _Message(
            icon: Icons.error_outline_rounded,
            title: _viewModel.errorMessage ?? tr('No s’han pogut carregar.'),
            actionLabel: tr('Torna-ho a provar'),
            onAction: _viewModel.load,
          ),
          SavedRoutesStatus.empty when _stations.stations.isEmpty =>
            RefreshIndicator(
              onRefresh: _refresh,
              child: _Message(
                icon: Icons.bookmark_border_rounded,
                title: tr('Encara no tens rutes desades'),
                hint: tr(
                  'Desa una ruta des del detall d’un itinerari, o una parada '
                  'amb el punt de llibre de la seva fitxa.',
                ),
                scrollable: true,
              ),
            ),
          // Si les rutes fallen (p. ex. el backend encara no té
          // /me/favourite-routes), les parades desades es mostren igualment.
          SavedRoutesStatus.empty ||
          SavedRoutesStatus.loaded ||
          SavedRoutesStatus.error => RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                ..._stationsSection(),
                if (_viewModel.status == SavedRoutesStatus.error)
                  _RoutesError(
                    message:
                        _viewModel.errorMessage ??
                        tr('No s’han pogut carregar les rutes.'),
                    onRetry: _viewModel.load,
                  )
                else if (_viewModel.routes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      tr('Encara no tens rutes desades.'),
                      style: TextStyle(
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                  ),
                for (final route in _viewModel.routes) ...[
                  ListenableBuilder(
                    listenable: RouteRemindersService.instance,
                    builder: (context, _) => _RouteCard(
                      route: route,
                      reminder: RouteRemindersService.instance.reminderFor(
                        route.favouriteRouteId,
                      ),
                      onTap: () => unawaited(_open(route)),
                      onSearchNow: () => _searchNow(route),
                      onSchedule: () => unawaited(_schedule(route)),
                      onRename: () => _rename(route),
                      onDelete: () => _delete(route),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        },
      ),
    );
  }
}

/// Avís petit, dins la llista, quan les rutes no s'han pogut carregar però
/// hi ha parades desades a sobre.
class _RoutesError extends StatelessWidget {
  const _RoutesError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: AppTheme.textSecondaryOf(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: AppTheme.textSecondaryOf(context)),
            ),
          ),
          TextButton(onPressed: onRetry, child: Text(tr('Torna-ho a provar'))),
        ],
      ),
    );
  }
}

String _placeName(StretchLocation location) {
  final name = location.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  return switch (location.type) {
    PlaceType.stop => tr('Parada'),
    PlaceType.station => tr('Estació de bicicletes'),
    PlaceType.parking || PlaceType.location => tr('Punt al mapa'),
  };
}

IconData _modeIcon(TransportMode mode) => switch (mode) {
  TransportMode.walk => Icons.directions_walk_rounded,
  TransportMode.bike => Icons.directions_bike_rounded,
  TransportMode.car => Icons.directions_car_rounded,
  TransportMode.publicTransport => Icons.directions_transit_rounded,
};

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: AppTheme.textSecondaryOf(context),
        ),
      ),
    );
  }
}

/// Una parada desada: el nom que li ha donat l'usuari i el nom real.
class _StationCard extends StatelessWidget {
  const _StationCard({
    required this.station,
    required this.onTap,
    required this.onRemove,
  });

  final FavouriteStation station;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final realName = station.stationName?.trim();
    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          station.isBikeStation
              ? Icons.pedal_bike_rounded
              : Icons.directions_bus_rounded,
          color: AppTheme.primaryOf(context),
        ),
        title: Text(
          station.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: realName == null || realName == station.name
            ? null
            : Text(realName, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: IconButton(
          tooltip: tr('Treu de les desades'),
          icon: Icon(
            Icons.bookmark_rounded,
            color: AppTheme.primaryOf(context),
          ),
          onPressed: onRemove,
        ),
      ),
    );
  }
}

enum _CardAction { searchNow, schedule, rename, delete }

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.route,
    required this.reminder,
    required this.onTap,
    required this.onSearchNow,
    required this.onSchedule,
    required this.onRename,
    required this.onDelete,
  });

  final FavouriteRoute route;

  /// Avís abans de sortir, si n'hi ha.
  final RouteReminder? reminder;
  final VoidCallback onTap;
  final VoidCallback onSearchNow;
  final VoidCallback onSchedule;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final first = route.firstStretch;
    final last = route.lastStretch;
    final ends = first == null || last == null
        ? null
        : '${_placeName(first.from)} → ${_placeName(last.to)}';

    // Un sol icona per a trams seguits del mateix mitjà.
    final modes = <TransportMode>[];
    for (final stretch in route.route.stretches) {
      if (modes.isEmpty || modes.last != stretch.mode) modes.add(stretch.mode);
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      route.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                    if (ends != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        ends,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondaryOf(context),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      '${weekdaysLabel(route.weekdays)} · '
                      '${route.scheduleLabel}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                    if (reminder case final reminder?) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.notifications_active_outlined,
                            size: 16,
                            color: AppTheme.primaryOf(context),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              tr('Avís {0} min abans de sortir ({1})', [
                                reminder.minutesBefore,
                                reminder.departureLabel,
                              ]),
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecondaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (modes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var i = 0; i < modes.length; i++) ...[
                            if (i > 0)
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: AppTheme.textMutedOf(context),
                              ),
                            Icon(
                              _modeIcon(modes[i]),
                              size: 18,
                              color: AppTheme.primaryOf(context),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<_CardAction>(
                tooltip: tr('Opcions de la ruta'),
                onSelected: (action) => switch (action) {
                  _CardAction.searchNow => onSearchNow(),
                  _CardAction.schedule => onSchedule(),
                  _CardAction.rename => onRename(),
                  _CardAction.delete => onDelete(),
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _CardAction.searchNow,
                    child: Text(tr('Cerca les opcions d’ara')),
                  ),
                  PopupMenuItem(
                    value: _CardAction.schedule,
                    child: Text(tr('Programa un trajecte')),
                  ),
                  PopupMenuItem(
                    value: _CardAction.rename,
                    child: Text(tr('Canvia el nom')),
                  ),
                  PopupMenuItem(
                    value: _CardAction.delete,
                    child: Text(tr('Esborra')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.hint,
    this.actionLabel,
    this.onAction,
    this.scrollable = false,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Permet el gest de refrescar (dins d'un RefreshIndicator).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 64,
            color: AppTheme.primaryOf(context).withAlpha(100),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );

    if (!scrollable) return Center(child: content);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: constraints.maxHeight,
          child: Center(child: content),
        ),
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _controller.text.trim();
    return AlertDialog(
      title: Text(tr('Canvia el nom')),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 50,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: tr('Nom')),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel·la')),
        ),
        FilledButton(
          onPressed: name.isEmpty ? null : () => Navigator.pop(context, name),
          child: Text(tr('Desa')),
        ),
      ],
    );
  }
}
