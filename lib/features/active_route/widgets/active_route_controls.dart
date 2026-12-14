import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/active_route/services/active_route_api_service.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/active_route/widgets/affectations_notice.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Botó «Iniciar trajecte» o «Finalitzar trajecte» del detall d'un itinerari
/// (#314) i, si és la ruta activa, el que l'afecta. No surt si ja ha passat o
/// no se'n poden seguir les línies.
class ActiveRouteControls extends StatefulWidget {
  const ActiveRouteControls({
    required this.itinerary,
    required this.askToSignIn,
    required this.onOpen,
    super.key,
  });

  final Itinerary itinerary;
  final Future<void> Function() askToSignIn;

  /// Obre el detall d'un altre itinerari: l'alternativa.
  final ValueChanged<Itinerary> onOpen;

  @override
  State<ActiveRouteControls> createState() => _ActiveRouteControlsState();
}

class _ActiveRouteControlsState extends State<ActiveRouteControls> {
  final ActiveRouteStore _store = ActiveRouteStore.instance;
  bool _isBusy = false;

  Future<void> _start() async {
    if (!SessionService.instance.isSignedIn) {
      await widget.askToSignIn();
      if (!mounted || !SessionService.instance.isSignedIn) return;
    }
    final current = _store.route;
    // L'alternativa ja es tria per canviar: no cal preguntar-ho.
    if (current != null &&
        !identical(widget.itinerary, _store.alternative) &&
        !await _confirmReplace(current.destinationName)) {
      return;
    }
    await _run(
      () => _store.start(widget.itinerary),
      tr('Trajecte iniciat. T’avisarem si hi ha una incidència o un retard.'),
    );
  }

  Future<bool> _confirmReplace(String destination) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Vols canviar de trajecte?')),
        content: Text(
          tr('Es finalitzarà el que estàs fent cap a {0}.', [destination]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Canvia')),
          ),
        ],
      ),
    );
    return accepted ?? false;
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    if (_isBusy || !mounted) return;
    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    var message = done;
    try {
      await action();
    } on ActiveRouteException catch (error) {
      message = error.message;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final itinerary = widget.itinerary;
        final isActive = _store.isActive(itinerary);
        if (!isActive &&
            (!ActiveRouteApiService.canFollow(itinerary) ||
                itinerary.endTime.isBefore(DateTime.now()))) {
          return const SizedBox.shrink();
        }
        final affectations = isActive
            ? _store.route!.affectations
            : const <RouteAffectation>[];
        final alternative = _store.alternative;
        final icon = _isBusy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(isActive ? Icons.stop_rounded : Icons.navigation_rounded);
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (affectations.isNotEmpty)
                AffectationsNotice(
                  affectations: affectations,
                  action: alternative == null
                      ? null
                      : FilledButton.icon(
                          onPressed: () => widget.onOpen(alternative),
                          icon: const Icon(Icons.alt_route_rounded),
                          label: Text(alternativeLabel(alternative)),
                        ),
                ),
              if (isActive)
                OutlinedButton.icon(
                  onPressed: _isBusy
                      ? null
                      : () => _run(_store.finish, tr('Trajecte finalitzat.')),
                  icon: icon,
                  label: Text(tr('Finalitzar trajecte')),
                )
              else
                FilledButton.icon(
                  onPressed: _isBusy ? null : _start,
                  icon: icon,
                  label: Text(tr('Iniciar trajecte')),
                ),
            ],
          ),
        );
      },
    );
  }
}
