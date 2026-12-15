import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/map_target_request.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/model/favourite_station.dart';
import 'package:app_mobilicat/features/routes/viewmodel/favourites_viewmodel.dart';
import 'package:app_mobilicat/features/routes/widgets/departure_countdown.dart';
import 'package:flutter/material.dart';

/// Llista de parades i línies desades, amb les properes sortides de cada
/// parada (#192). Es toca una parada o una línia per veure-la al mapa.
class FavouritesScreen extends StatefulWidget {
  const FavouritesScreen({
    super.key,
    this.viewModel,
    this.onOpenStop,
    this.onOpenLine,
    this.onShowPoint,
  });

  /// Per als tests; per defecte, el de l'app.
  final FavouritesViewModel? viewModel;

  /// Es crida en tocar una parada que es pot obrir al mapa. Per defecte, deixa
  /// la petició a la bústia del mapa.
  final ValueChanged<Stop>? onOpenStop;

  /// Es crida en tocar una línia.
  final ValueChanged<FavouriteLine>? onOpenLine;

  /// Es crida en tocar una estació de bicicletes.
  final ValueChanged<FavouriteStation>? onShowPoint;

  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen>
    with WidgetsBindingObserver {
  late final FavouritesViewModel _viewModel =
      widget.viewModel ?? FavouritesViewModel();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_viewModel.load());
    _viewModel.setVisible(visible: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.viewModel == null) {
      _viewModel.dispose();
    } else {
      // El del test el tanca qui l'ha creat; aquí només s'atura l'avís.
      _viewModel.setVisible(visible: false);
    }
    super.dispose();
  }

  /// Amb l'app en segon pla no cal actualitzar les sortides.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _viewModel.setVisible(visible: state == AppLifecycleState.resumed);
  }

  void _showMessage(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openLogin() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
    );
  }

  void _openStation(FavouriteStation station) {
    if (station.isBikeStation) {
      final request = station.toShowPointRequest();
      if (request == null) {
        _showMessage(tr('Aquesta estació no es pot veure al mapa.'));
        return;
      }
      final callback = widget.onShowPoint;
      if (callback != null) {
        callback(station);
      } else {
        MapTargetInbox.instance.post(request);
      }
      return;
    }

    final stop = _viewModel.stopFor(station);
    if (stop == null) {
      _showMessage(tr('Aquesta parada no es pot obrir al mapa.'));
      return;
    }
    final callback = widget.onOpenStop;
    if (callback != null) {
      callback(stop);
    } else {
      MapTargetInbox.instance.post(OpenStopRequest(stop));
    }
  }

  void _openLine(FavouriteLine line) {
    final callback = widget.onOpenLine;
    if (callback != null) {
      callback(line);
    } else {
      MapTargetInbox.instance.post(OpenLineRequest(line));
    }
  }

  Future<void> _removeStation(FavouriteStation station) async =>
      _showMessage(await _viewModel.removeStation(station));

  Future<void> _removeLine(FavouriteLine line) async =>
      _showMessage(await _viewModel.removeLine(line));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        centerTitle: false,
        title: Text(
          tr('Desats'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _body(),
      ),
    );
  }

  Widget _body() {
    final vm = _viewModel;
    if (!vm.isSignedIn) {
      return _Message(
        icon: Icons.lock_outline_rounded,
        title: tr('Inicia sessió per veure les teves parades i línies desades'),
        actionLabel: tr('Inicia sessió'),
        onAction: _openLogin,
      );
    }
    if (vm.isLoading && vm.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final stations = vm.stations;
    final lines = vm.lines;

    // Si falla tot i no hi ha res a mostrar, l'error ocupa la pantalla.
    if (vm.stationsFailed && vm.linesFailed && vm.isEmpty) {
      return _Message(
        icon: Icons.error_outline_rounded,
        title: tr('No s’han pogut carregar els teus desats.'),
        actionLabel: tr('Torna-ho a provar'),
        onAction: () => unawaited(vm.load()),
      );
    }

    if (vm.isEmpty && !vm.stationsFailed && !vm.linesFailed) {
      return RefreshIndicator(
        onRefresh: vm.refresh,
        child: _Message(
          icon: Icons.bookmark_border_rounded,
          title: tr('Encara no tens parades ni línies desades'),
          hint: tr(
            'Toca el punt de llibre de la fitxa d’una parada o d’una '
            'línia per desar-la aquí.',
          ),
          scrollable: true,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _SectionTitle(tr('Parades')),
          if (vm.stationsFailed)
            _SectionError(
              message: tr('No s’han pogut carregar les parades.'),
              onRetry: () => unawaited(vm.load()),
            )
          else if (stations.isEmpty)
            _SectionHint(tr('Encara no tens parades desades.')),
          for (final station in stations) ...[
            _StationCard(
              station: station,
              departures: vm.departuresOf(station.stationId),
              hasDepartures: vm.hasDepartures(station),
              stop: vm.stopFor(station),
              removing: vm.isStationPending(station.stationId),
              onTap: () => _openStation(station),
              onRemove: () => unawaited(_removeStation(station)),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          _SectionTitle(tr('Línies')),
          if (vm.linesFailed)
            _SectionError(
              message: tr('No s’han pogut carregar les línies.'),
              onRetry: () => unawaited(vm.load()),
            )
          else if (lines.isEmpty)
            _SectionHint(tr('Encara no tens línies desades.')),
          for (final line in lines) ...[
            _LineCard(
              line: line,
              removing: vm.isLinePending(line),
              onTap: () => _openLine(line),
              onRemove: () => unawaited(_removeLine(line)),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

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

class _SectionHint extends StatelessWidget {
  const _SectionHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        style: TextStyle(color: AppTheme.textSecondaryOf(context)),
      ),
    );
  }
}

/// Avís petit dins d'una secció que no s'ha pogut carregar; l'altra secció
/// es mostra igualment.
class _SectionError extends StatelessWidget {
  const _SectionError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: AppTheme.textSecondaryOf(context),
          ),
          Text(
            message,
            style: TextStyle(color: AppTheme.textSecondaryOf(context)),
          ),
          TextButton(onPressed: onRetry, child: Text(tr('Torna-ho a provar'))),
        ],
      ),
    );
  }
}

/// Una parada desada amb les seves properes sortides.
class _StationCard extends StatelessWidget {
  const _StationCard({
    required this.station,
    required this.departures,
    required this.hasDepartures,
    required this.stop,
    required this.removing,
    required this.onTap,
    required this.onRemove,
  });

  final FavouriteStation station;
  final StopDepartures? departures;
  final bool hasDepartures;
  final Stop? stop;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final realName = station.stationName?.trim();
    final state = departures;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    station.isBikeStation
                        ? Icons.pedal_bike_rounded
                        : Icons.directions_bus_rounded,
                    color: AppTheme.primaryOf(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          station.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        if (realName != null &&
                            realName.isNotEmpty &&
                            realName != station.name)
                          Text(
                            realName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppTheme.textSecondaryOf(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Treu de les desades'),
                    icon: Icon(
                      Icons.bookmark_rounded,
                      color: AppTheme.primaryOf(context),
                    ),
                    onPressed: removing ? null : onRemove,
                  ),
                ],
              ),
              if (hasDepartures && state != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _Departures(state: state, stop: stop),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Departures extends StatelessWidget {
  const _Departures({required this.state, required this.stop});

  final StopDepartures state;
  final Stop? stop;

  @override
  Widget build(BuildContext context) {
    switch (state.status) {
      case DeparturesStatus.loading:
        return const Padding(
          padding: EdgeInsets.only(top: 4),
          child: LinearProgressIndicator(minHeight: 2),
        );
      case DeparturesStatus.failed:
        return _DeparturesNote(tr('No s’han pogut carregar les sortides'));
      case DeparturesStatus.loaded:
        final empty = _DeparturesNote(tr('No hi ha pròximes sortides.'));
        if (state.arrivals.isEmpty) return empty;
        return Column(
          children: [
            const Divider(height: 12),
            // Sense temps real, els temps són teòrics (en gris) i s'avisa.
            if (!state.arrivals.any((arrival) => arrival.isRealtime))
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: ScheduledTimesNotice(),
              ),
            UpcomingDepartures(
              arrivals: state.arrivals,
              empty: empty,
              itemBuilder: (context, arrival, countdown) => _DepartureRow(
                arrival: arrival,
                countdown: countdown,
                color: stop?.colorOfLine(arrival.line) ?? AppTheme.primaryDark,
              ),
            ),
          ],
        );
    }
  }
}

class _DeparturesNote extends StatelessWidget {
  const _DeparturesNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: AppTheme.textSecondaryOf(context),
        ),
      ),
    );
  }
}

/// Una sortida: línia, destinació i hora (amb els minuts que falten).
class _DepartureRow extends StatelessWidget {
  const _DepartureRow({
    required this.arrival,
    required this.countdown,
    required this.color,
  });

  final LineArrival arrival;

  /// Temps que falta («3 min», «Arribant»), calculat per
  /// [UpcomingDepartures].
  final String countdown;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final time = arrival.effectiveTime;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          _LineBadge(name: arrival.line, color: color),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Text(
              arrival.destination,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  countdown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: departureCountdownColor(arrival, context),
                  ),
                ),
                if (time != null)
                  Text(
                    formatDepartureTime(time),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondaryOf(context),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LineBadge extends StatelessWidget {
  const _LineBadge({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 40, maxWidth: 76),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          // Algunes línies tenen el color blanc a l'API.
          color: color.computeLuminance() > 0.7
              ? AppTheme.textPrimaryOf(context)
              : Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }
}

/// Una línia desada.
class _LineCard extends StatelessWidget {
  const _LineCard({
    required this.line,
    required this.removing,
    required this.onTap,
    required this.onRemove,
  });

  final FavouriteLine line;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final operatorName = line.operatorName?.trim();
    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          child: Row(
            children: [
              _LineBadge(name: line.name, color: Color(line.colorValue)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  operatorName == null || operatorName.isEmpty
                      ? tr('Línia {0}', [line.name])
                      : operatorName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Treu de les desades'),
                icon: Icon(
                  Icons.bookmark_rounded,
                  color: AppTheme.primaryOf(context),
                ),
                onPressed: removing ? null : onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Missatge a pantalla completa (sense sessió, buit o error). Com el de la
/// pestanya Rutes.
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

    if (!scrollable) {
      return Center(child: SingleChildScrollView(child: content));
    }
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: content),
        ),
      ),
    );
  }
}
