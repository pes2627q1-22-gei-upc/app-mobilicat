import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/departure_advice.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/viewmodel/departure_advice_controller.dart';
import 'package:app_mobilicat/features/routes/model/departure_alert.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Targeta "Surt en X min": a quina hora cal sortir de la ubicació actual per
/// arribar a un lloc freqüent amb transport públic (Taiga #28 / #141).
///
/// Un temporitzador refresca el compte enrere cada segon i li diu al
/// [controller] que avanci (canvi de sortida i actualització periòdica).
class DepartureAdviceCard extends StatefulWidget {
  const DepartureAdviceCard({
    required this.controller,
    required this.origin,
    required this.places,
    super.key,
    this.onClose,
    this.onSetReminder,
    this.canSetReminder,
    this.pendingAlert,
    this.onCancelReminder,
  });

  final DepartureAdviceController controller;
  final LatLng origin;

  /// Llocs freqüents que es poden triar com a destí. Mai buit.
  final List<FrequentPlace> places;

  /// Si existeix, apareix el botó per tancar la targeta.
  final VoidCallback? onClose;

  /// Si existeix, apareix el botó per activar un avís de la sortida. Rep la
  /// sortida mostrada i el lloc triat com a destí.
  final void Function(DepartureAdvice advice, FrequentPlace destination)?
  onSetReminder;

  /// Si encara es pot programar un avís per a la sortida. Si diu que no (p.
  /// ex. queda massa poc per sortir), el botó d'avís no apareix.
  final bool Function(DepartureAdvice advice)? canSetReminder;

  /// Avís pendent: si n'hi ha, la targeta el mostra i deixa cancel·lar-lo.
  final DepartureAlert? pendingAlert;

  /// Cancel·la l'avís pendent.
  final VoidCallback? onCancelReminder;

  @override
  State<DepartureAdviceCard> createState() => _DepartureAdviceCardState();
}

class _DepartureAdviceCardState extends State<DepartureAdviceCard> {
  Timer? _ticker;
  String? _selectedId;

  FrequentPlace get _selected => widget.places.firstWhere(
    (place) => place.id == _selectedId,
    orElse: _defaultPlace,
  );

  /// Per defecte, la feina; si no n'hi ha, el primer lloc.
  FrequentPlace _defaultPlace() => widget.places.firstWhere(
    (place) => place.type == FrequentPlaceType.work,
    orElse: () => widget.places.first,
  );

  @override
  void initState() {
    super.initState();
    _selectedId = _defaultPlace().id;
    _applyRoute();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) widget.controller.tick();
    });
  }

  @override
  void didUpdateWidget(DepartureAdviceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _applyRoute();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _applyRoute() {
    widget.controller.setRoute(
      origin: widget.origin,
      destination: _selected.location,
    );
  }

  void _select(FrequentPlace place) {
    setState(() => _selectedId = place.id);
    _applyRoute();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(20),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 50,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFF8E95A5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _buildHeader(context),
          if (widget.places.length > 1) _buildPlaceChips(),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBody(context),
                if (widget.pendingAlert != null)
                  _buildPendingAlert(context, widget.pendingAlert!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Icon(
          _selected.type.icon,
          size: 18,
          color: AppTheme.textSecondaryOf(context),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            tr('Cap a {0}', [_selected.label]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ),
        if (widget.onClose != null)
          IconButton(
            tooltip: tr('Tancar'),
            onPressed: widget.onClose,
            icon: const Icon(Icons.close_rounded),
            color: AppTheme.textSecondaryOf(context),
          )
        else
          const SizedBox(height: 48),
      ],
    );
  }

  Widget _buildPlaceChips() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: widget.places.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final place = widget.places[index];
          return ChoiceChip(
            avatar: Icon(place.type.icon, size: 16),
            label: Text(place.label),
            selected: place.id == _selected.id,
            onSelected: (_) => _select(place),
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final controller = widget.controller;
    final advice = controller.current;

    if (advice != null) return _buildAdvice(context, advice);

    final error = controller.error;
    if (error != null) {
      return _buildMessage(
        context,
        icon: Icons.cloud_off_rounded,
        title: error,
        color: Theme.of(context).colorScheme.error,
        withRetry: true,
      );
    }
    if (controller.isExhausted) {
      return _buildMessage(
        context,
        icon: Icons.running_with_errors_rounded,
        title: tr('Ja no hi arribes'),
        subtitle: tr('Cap altra sortida disponible ara mateix.'),
        color: Theme.of(context).colorScheme.error,
        withRetry: true,
      );
    }
    return _buildMessage(
      context,
      icon: Icons.schedule_rounded,
      title: tr('Calculant la sortida…'),
      color: AppTheme.textSecondaryOf(context),
      loading: true,
    );
  }

  /// Verd si queda temps, ambre si cal anar-se'n aviat i vermell si no
  /// s'hi arriba.
  Color _statusColor(BuildContext context, DepartureStatus status) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case DepartureStatus.relaxed:
        return scheme.primary;
      case DepartureStatus.soon:
      case DepartureStatus.leaveNow:
        return dark ? Colors.amber.shade300 : Colors.orange.shade800;
      case DepartureStatus.missed:
        return scheme.error;
    }
  }

  Widget _buildAdvice(BuildContext context, DepartureAdvice advice) {
    final now = widget.controller.now();
    final status = advice.statusAt(now);
    final color = _statusColor(context, status);
    final remaining = advice.remaining(now);
    final lineColor = advice.lineColor ?? color;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                headline(status, remaining),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: color,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                formatCountdown(remaining),
                key: const ValueKey('departure-countdown'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: lineColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  advice.lineName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: advice.lineTextColor ?? Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Parada: {0}', [advice.stopName]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                    Text(
                      tr('{0} surt a les {1}', [
                        advice.mode.label,
                        formatClock(advice.vehicleDeparture),
                      ]),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.controller.skippedPrevious) ...[
          const SizedBox(height: 8),
          Text(
            tr('Has perdut la sortida anterior. Et mostrem la següent.'),
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
        if (widget.onSetReminder != null &&
            widget.pendingAlert == null &&
            (widget.canSetReminder?.call(advice) ?? true)) ...[
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => widget.onSetReminder!(advice, _selected),
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(tr('Avisa’m abans de sortir')),
          ),
        ],
      ],
    );
  }

  /// "Avís a les 08:05" amb el botó per cancel·lar-lo. Tocar l'hora permet
  /// triar-ne un de nou, que substitueix l'anterior.
  Widget _buildPendingAlert(BuildContext context, DepartureAlert alert) {
    final advice = widget.controller.current;
    final onSet = widget.onSetReminder;
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('departure-pending-alert'),
              onPressed: onSet == null || advice == null
                  ? null
                  : () => onSet(advice, _selected),
              icon: const Icon(Icons.notifications_active),
              label: Text(tr('Avís a les {0}', [formatClock(alert.fireAt)])),
            ),
          ),
        ),
        if (widget.onCancelReminder != null)
          IconButton(
            tooltip: tr('Cancel·la l’avís'),
            onPressed: widget.onCancelReminder,
            icon: const Icon(Icons.notifications_off_outlined),
            color: AppTheme.textSecondaryOf(context),
          ),
      ],
    );
  }

  Widget _buildMessage(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color color,
    String? subtitle,
    bool withRetry = false,
    bool loading = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              else
                Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ],
          if (withRetry)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.controller.isLoading
                    ? null
                    : () => unawaited(widget.controller.refresh()),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(tr('Tornar a calcular')),
              ),
            ),
        ],
      ),
    );
  }

  /// Títol segons l'estat: "Surt en 12 min" o "Surt ara".
  static String headline(DepartureStatus status, Duration remaining) {
    if (status == DepartureStatus.leaveNow ||
        status == DepartureStatus.missed) {
      return tr('Surt ara');
    }
    // Arrodonit amunt: amb 4 min 10 s queden "5 min".
    final minutes = (remaining.inSeconds + 59) ~/ 60;
    if (minutes >= 60) {
      return tr('Surt en {0} h {1} min', [minutes ~/ 60, minutes % 60]);
    }
    return tr('Surt en {0} min', [minutes]);
  }

  /// Compte enrere "m:ss", o "h:mm:ss" a partir d'una hora. Mai negatiu.
  static String formatCountdown(Duration remaining) {
    final total = remaining.isNegative ? 0 : remaining.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = (total % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }

  /// Hora local "HH:mm".
  static String formatClock(DateTime time) {
    final local = time.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
