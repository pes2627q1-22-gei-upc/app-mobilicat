import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/services/departure_legend_storage.dart';
import 'package:app_mobilicat/features/home/widgets/expected_delay_chip.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:app_mobilicat/features/occupancy/widgets/occupancy_chip.dart';
import 'package:flutter/material.dart';

const _lateColor = Color(0xFFB42318);
const _earlyColor = Color(0xFF1A5DB0);
const _timeColor = Color(0xFF1E244B);

/// Retard i cancel·lació en mode fosc (el vermell fosc no es llegiria).
const departureLateColorDark = Color(0xFFFF9E9E);

/// Avançament en mode fosc.
const departureEarlyColorDark = Color(0xFF8AB4F8);

/// Vermell del retard i de «Cancel·lat» segons el mode.
Color departureLateColorOf(BuildContext context) =>
    AppTheme.pick(context, _lateColor, departureLateColorDark);

/// Blau de l'avançament segons el mode.
Color departureEarlyColorOf(BuildContext context) =>
    AppTheme.pick(context, _earlyColor, departureEarlyColorDark);

/// Color de l'hora de sortida i dels textos de la llegenda segons el mode.
Color departureTimeColorOf(BuildContext context) =>
    AppTheme.pick(context, _timeColor, AppTheme.darkTextPrimary);

/// Color de les sortides en temps real (verd). Prou fosc per llegir-se bé
/// sobre blanc i sobre el seu fons clar.
const departureLiveColor = Color(0xFF1B7F45);

/// Color de les sortides amb l'horari teòric (gris).
const departureScheduledColor = Color(0xFF5A6072);

/// Verd de temps real en mode fosc: el fosc no es llegiria sobre fons fosc.
const departureLiveColorDark = Color(0xFF5CCB8F);

/// Verd de temps real segons el mode (clar o fosc).
Color departureLiveColorOf(BuildContext context) =>
    AppTheme.isDark(context) ? departureLiveColorDark : departureLiveColor;

/// Gris de l'horari previst segons el mode (clar o fosc).
Color departureScheduledColorOf(BuildContext context) =>
    AppTheme.isDark(context)
    ? AppTheme.darkTextSecondary
    : departureScheduledColor;

/// Hora en format HH:mm, en l'hora local del dispositiu.
String formatDepartureTime(DateTime time) {
  final local = time.toLocal();
  final hours = local.hour.toString().padLeft(2, '0');
  final minutes = local.minute.toString().padLeft(2, '0');
  return '$hours:$minutes';
}

/// Temps que falta per a una sortida: "Ara", "En 4 min"...
String departureCountdownText(LineArrival arrival, [DateTime? now]) {
  if (arrival.status == DepartureStatus.cancelled) return tr('Cancel·lat');
  if (arrival.status == DepartureStatus.skipped) return tr('No para');

  final minutes = arrival.minutesLeft(now);
  if (minutes == null) return tr('Hora no disponible');
  if (minutes <= 0) return tr('Ara');
  return tr('En {0} min', [minutes]);
}

/// Color dels minuts que falten: verd si són en temps real, gris si són de
/// l'horari teòric (i vermell si la sortida s'ha cancel·lat).
///
/// Amb [context], els colors s'adapten al mode fosc.
Color departureCountdownColor(LineArrival arrival, [BuildContext? context]) {
  final live = context == null
      ? departureLiveColor
      : departureLiveColorOf(context);
  final scheduled = context == null
      ? departureScheduledColor
      : departureScheduledColorOf(context);
  if (arrival.status == DepartureStatus.cancelled) {
    return context == null ? _lateColor : departureLateColorOf(context);
  }
  if (arrival.status == DepartureStatus.skipped) return scheduled;
  return arrival.isRealtime ? live : scheduled;
}

/// Hora d'una sortida amb la diferència entre el temps real i l'horari
/// teòric: hora teòrica ratllada si no coincideix, hora real, el retard
/// ("+3 min"), l'avançament o "Puntual", i l'origen de l'hora: "En directe"
/// (verd) o "Horari previst" (gris).
class DepartureTimeInfo extends StatelessWidget {
  const DepartureTimeInfo({
    required this.arrival,
    super.key,
    this.showCountdown = true,
    this.showPlatform = true,
    this.store,
  });

  final LineArrival arrival;
  final bool showCountdown;
  final bool showPlatform;

  /// Ocupació informada pels usuaris. Per als tests; per defecte, la de l'app.
  final OccupancyStore? store;

  @override
  Widget build(BuildContext context) {
    final occupancyStore = store ?? OccupancyStore.instance;
    // Es torna a pintar quan l'usuari informa de l'ocupació.
    return ListenableBuilder(
      listenable: occupancyStore,
      builder: (context, _) => _build(context, occupancyStore),
    );
  }

  Widget _build(BuildContext context, OccupancyStore occupancyStore) {
    final scheduled = arrival.scheduledTime;
    final effective = arrival.effectiveTime;
    final delay = arrival.delayMinutes;
    final platform = arrival.platform;

    final children = <Widget>[];

    switch (arrival.status) {
      case DepartureStatus.cancelled:
        if (scheduled != null) children.add(_struck(context, scheduled));
        children.add(
          _StatusChip(
            text: tr('Cancel·lat'),
            color: departureLateColorOf(context),
          ),
        );
      case DepartureStatus.skipped:
        if (scheduled != null) children.add(_struck(context, scheduled));
        children.add(
          _StatusChip(
            text: tr('No para en aquesta parada'),
            color: departureScheduledColorOf(context),
          ),
        );
      case DepartureStatus.scheduled:
        // Hora teòrica ratllada només si el temps real la canvia.
        if (delay != null && delay != 0 && scheduled != null) {
          children.add(_struck(context, scheduled));
        }
        if (effective != null) {
          children.add(
            Text(
              formatDepartureTime(effective),
              style: TextStyle(
                fontWeight: arrival.isRealtime
                    ? FontWeight.bold
                    : FontWeight.normal,
                fontSize: 14,
                color: arrival.isRealtime
                    ? departureTimeColorOf(context)
                    : departureScheduledColorOf(context),
              ),
            ),
          );
        }
        if (showCountdown) {
          children.add(
            Text(
              departureCountdownText(arrival).toLowerCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: departureCountdownColor(arrival, context),
              ),
            ),
          );
        }
        final delayChip = _delayChip(context, delay);
        if (delayChip != null) children.add(delayChip);
        children.add(DepartureSourceChip(isRealtime: arrival.isRealtime));
        // Sense temps real, el retard habitual (US #33).
        final expectedDelay = arrival.expectedDelay;
        if (!arrival.isRealtime && expectedDelay != null) {
          children.add(ExpectedDelayChip(delay: expectedDelay));
        }
        // Ocupació del viatge (US #41), amb l'últim informe de l'usuari.
        final occupancy = occupancyStore.resolve(
          arrival.journeyId,
          arrival.occupancy,
        );
        if (occupancy != null) {
          children.add(OccupancyChip(estimate: occupancy));
        }
    }

    if (showPlatform && platform != null && platform.isNotEmpty) {
      children.add(
        Text(
          tr('· Via {0}', [platform]),
          style: TextStyle(color: AppTheme.greyTextOf(context), fontSize: 14),
        ),
      );
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: children,
    );
  }

  Widget _struck(BuildContext context, DateTime time) {
    return Text(
      formatDepartureTime(time),
      style: TextStyle(
        decoration: TextDecoration.lineThrough,
        color: departureScheduledColorOf(context),
        fontSize: 14,
      ),
    );
  }

  /// Retard, avançament o "Puntual"; només per a sortides en temps real.
  Widget? _delayChip(BuildContext context, int? delay) {
    if (!arrival.isRealtime || delay == null) return null;
    if (delay > 0) {
      return _StatusChip(
        text: '+$delay min',
        color: departureLateColorOf(context),
      );
    }
    if (delay < 0) {
      return _StatusChip(
        text: tr('{0} min avançat', [delay.abs()]),
        color: departureEarlyColorOf(context),
      );
    }
    return _StatusChip(
      text: tr('Puntual'),
      color: departureLiveColorOf(context),
    );
  }
}

/// Indica d'on surt l'hora: "En directe" (temps real de l'operador, verd)
/// o "Horari previst" (horari teòric, gris). Porta icona i text perquè la
/// diferència no depengui només del color.
/// Avís breu quan cap sortida no és en temps real (#137): els temps que es
/// veuen són de l'horari previst. Fa servir el mateix gris i la mateixa
/// icona que «Horari previst» de [DepartureSourceChip].
class ScheduledTimesNotice extends StatelessWidget {
  const ScheduledTimesNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final color = departureScheduledColorOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              tr('Horari previst: no hi ha dades en temps real'),
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DepartureSourceChip extends StatelessWidget {
  const DepartureSourceChip({required this.isRealtime, super.key});

  final bool isRealtime;

  @override
  Widget build(BuildContext context) {
    final color = isRealtime
        ? departureLiveColorOf(context)
        : departureScheduledColorOf(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isRealtime ? Icons.sensors_rounded : Icons.schedule_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isRealtime ? tr('En directe') : tr('Horari previst'),
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Explicació breu dels dos tipus d'hora, que es mostra la primera vegada
/// que s'obre una fitxa amb sortides.
class DepartureLegend extends StatelessWidget {
  const DepartureLegend({required this.onDismiss, super.key});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.pick(
          context,
          const Color(0xFFF4F6FA),
          AppTheme.darkSurfaceVariant,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: AppTheme.navyOf(context, const Color(0xFF384A78)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Com llegir les hores'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: departureTimeColorOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                _LegendRow(
                  isRealtime: true,
                  text: tr('temps real de l’operador'),
                ),
                const SizedBox(height: 6),
                _LegendRow(
                  isRealtime: false,
                  text: tr('hora teòrica de l’horari'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: onDismiss,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.pick(
                  context,
                  AppTheme.primaryDark,
                  AppTheme.navBarBlue,
                ),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              child: Text(
                tr('Entesos'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mostra la [DepartureLegend] només fins que l'usuari prem "Entesos".
class DepartureLegendGate extends StatefulWidget {
  const DepartureLegendGate({super.key, this.storage});

  /// Es pot substituir als tests.
  final DepartureLegendStorage? storage;

  @override
  State<DepartureLegendGate> createState() => _DepartureLegendGateState();
}

class _DepartureLegendGateState extends State<DepartureLegendGate> {
  late final DepartureLegendStorage _storage =
      widget.storage ?? DepartureLegendStorage();
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final dismissed = await _storage.isDismissed();
    if (mounted && !dismissed) setState(() => _visible = true);
  }

  void _dismiss() {
    setState(() => _visible = false);
    unawaited(_storage.dismiss());
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DepartureLegend(onDismiss: _dismiss),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.isRealtime, required this.text});

  final bool isRealtime;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        DepartureSourceChip(isRealtime: isRealtime),
        Text(
          text,
          style: TextStyle(fontSize: 13, color: departureTimeColorOf(context)),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
