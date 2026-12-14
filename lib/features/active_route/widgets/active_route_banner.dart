import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/active_route/viewmodel/active_route_store.dart';
import 'package:app_mobilicat/features/active_route/widgets/affectations_notice.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:flutter/material.dart';

/// Bàner de la ruta activa, visible a totes les pestanyes (#307). Quan una
/// incidència o un retard l'afecta, canvia de color i diu què passa.
class ActiveRouteBanner extends StatefulWidget {
  const ActiveRouteBanner({required this.onOpen, super.key});

  /// Obre el detall de la ruta activa o de l'alternativa.
  final ValueChanged<Itinerary> onOpen;

  @override
  State<ActiveRouteBanner> createState() => _ActiveRouteBannerState();
}

class _ActiveRouteBannerState extends State<ActiveRouteBanner> {
  final ActiveRouteStore _store = ActiveRouteStore.instance;

  /// Avisos que l'usuari ha amagat. Si n'arriba un altre, es torna a veure.
  Set<String> _dismissed = {};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final route = _store.route;
        if (route == null) return const SizedBox.shrink();
        final ids = {for (final item in route.affectations) item.id};
        final isWarning = !_dismissed.containsAll(ids);
        return isWarning
            ? _buildWarning(context, route, ids)
            : _buildInProgress(context, route);
      },
    );
  }

  Widget _buildWarning(
    BuildContext context,
    ActiveRoute route,
    Set<String> ids,
  ) {
    final [first, ...others] = route.affectations;
    final color = affectationColorOf(context);
    final itinerary = route.itinerary;
    final alternative = _store.alternative;
    return _Bar(
      background: affectationBackgroundOf(context),
      color: color,
      icon: first.type.icon,
      title: first.title,
      subtitle: switch (others.length) {
        0 => tr('A la teva ruta cap a {0}', [route.destinationName]),
        1 => tr('I 1 avís més a la teva ruta'),
        final count => tr('I {0} avisos més a la teva ruta', [count]),
      },
      onTap: itinerary == null ? null : () => widget.onOpen(itinerary),
      action: alternative == null
          ? null
          : FilledButton.tonalIcon(
              onPressed: () => widget.onOpen(alternative),
              icon: const Icon(Icons.alt_route_rounded, size: 18),
              label: Text(alternativeLabel(alternative)),
            ),
      trailing: IconButton(
        tooltip: tr('Amaga l’avís'),
        onPressed: () => setState(() => _dismissed = ids),
        icon: Icon(Icons.close_rounded, color: color),
      ),
    );
  }

  Widget _buildInProgress(BuildContext context, ActiveRoute route) {
    final color = AppTheme.primaryOf(context);
    final itinerary = route.itinerary;
    return _Bar(
      background: AppTheme.surfaceOf(context),
      color: color,
      icon: Icons.navigation_rounded,
      title: tr('Trajecte en curs cap a {0}', [route.destinationName]),
      onTap: itinerary == null ? null : () => widget.onOpen(itinerary),
      // Sense l'itinerari no es pot obrir el detall per finalitzar-lo.
      trailing: itinerary == null
          ? IconButton(
              tooltip: tr('Finalitzar trajecte'),
              onPressed: () => unawaited(_store.tryFinish()),
              icon: Icon(Icons.stop_rounded, color: color),
            )
          : Icon(Icons.chevron_right_rounded, color: color),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.background,
    required this.color,
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.subtitle,
    this.action,
  });

  final Color background;
  final Color color;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: background,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                        if (subtitle case final text?)
                          Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.textPrimaryOf(context),
                            ),
                          ),
                        if (action case final action?)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: action,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
