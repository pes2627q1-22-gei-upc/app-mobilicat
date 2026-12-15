import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/home/widgets/expected_delay_chip.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/widgets/multimodal_widgets.dart';
import 'package:flutter/material.dart';

/// Colors de les incidències (ambre): text fosc perquè es llegeixi bé.
const incidentColor = Color(0xFF8A4B00);
const incidentBackground = Color(0xFFFFF4E5);
const incidentBorder = Color(0xFFF5C27A);

/// Colors de les incidències segons el mode (en fosc, ambre clar sobre
/// marró fosc).
Color incidentColorOf(BuildContext context) =>
    AppTheme.pick(context, incidentColor, AppTheme.darkWarning);
Color incidentBackgroundOf(BuildContext context) =>
    AppTheme.pick(context, incidentBackground, const Color(0xFF3D2E17));
Color incidentBorderOf(BuildContext context) =>
    AppTheme.pick(context, incidentBorder, const Color(0xFF6B4E22));

const _walkRailColor = Color(0xFF8E95A5);
const _timeColumnWidth = 52.0;
const _railColumnWidth = 28.0;

/// Insígnia d'una línia amb el seu color i número (p. ex. "L3").
class LineBadge extends StatelessWidget {
  const LineBadge({required this.line, required this.mode, super.key});

  final ItineraryLine line;
  final LegMode mode;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${mode.label} ${line.shortName}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: line.color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(mode.icon, size: 15, color: line.textColor),
            const SizedBox(width: 3),
            Text(
              line.shortName,
              style: TextStyle(
                color: line.textColor,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Llista de trams pas a pas: caminar, esperar, pujar a una línia (amb les
/// parades intermèdies plegables), baixar i fer transbord.
class ItineraryTimeline extends StatelessWidget {
  const ItineraryTimeline({
    required this.itinerary,
    super.key,
    this.selectedLeg,
    this.onLegTap,
  });

  final Itinerary itinerary;
  final int? selectedLeg;
  final ValueChanged<int>? onLegTap;

  @override
  Widget build(BuildContext context) {
    final legs = itinerary.legs;
    final rows = <Widget>[
      _TimelineRow(
        time: itinerary.startTime,
        marker: const _PlaceMarker(),
        rail: _Rail.forLeg(legs.first),
        child: _PlaceTitle(
          title: itinerary.origin.name,
          subtitle: tr('Origen'),
        ),
      ),
    ];

    for (var i = 0; i < legs.length; i++) {
      final leg = legs[i];
      final previous = i > 0 ? legs[i - 1] : null;
      final next = i + 1 < legs.length ? legs[i + 1] : null;
      final selected = selectedLeg == i;
      void onTap() => onLegTap?.call(i);

      if (leg.mode == LegMode.walk) {
        // Caminar entre dos vehicles (línies o bici) és un canvi.
        final isTransfer =
            previous != null &&
            next != null &&
            previous.mode != LegMode.walk &&
            next.mode != LegMode.walk;
        rows.add(
          _TimelineRow(
            rail: const _Rail.walk(),
            selected: selected,
            onTap: onTap,
            child: _WalkStep(
              leg: leg,
              isTransfer: isTransfer,
              changeFrom: isTransfer ? previous : null,
              changeTo: isTransfer ? next : null,
            ),
          ),
        );
        continue;
      }

      if (leg.mode.isCycling) {
        rows.addAll(
          _cyclingRows(
            leg,
            next: next,
            changeFrom: previous != null && previous.mode != LegMode.walk
                ? previous
                : null,
            selected: selected,
            onTap: onTap,
          ),
        );
        continue;
      }

      // Espera a l'andana abans de pujar.
      final waitStart = previous?.endTime ?? leg.startTime;
      final wait = leg.startTime.difference(waitStart);
      if (wait.inMinutes >= 1) {
        rows.add(
          _TimelineRow(
            rail: const _Rail.walk(),
            child: _WaitStep(wait: wait),
          ),
        );
      }

      rows
        ..add(
          _TimelineRow(
            time: leg.startTime,
            scheduledTime: leg.delayMinutes == 0
                ? null
                : leg.scheduledStartTime,
            isRealtime: leg.isRealtime,
            marker: _StopMarker(color: leg.color),
            rail: _Rail.forLeg(leg),
            selected: selected,
            onTap: onTap,
            child: _TransitStep(leg: leg),
          ),
        )
        ..add(
          _TimelineRow(
            time: leg.endTime,
            marker: _StopMarker(color: leg.color),
            rail: next == null ? null : _Rail.forLeg(next),
            child: _PlaceTitle(
              title: tr('Baixa a {0}', [leg.to.name]),
              subtitle: next == null
                  ? null
                  : tr('Final del tram en {0}', [leg.mode.label.toLowerCase()]),
            ),
          ),
        );
    }

    if (!legs.last.mode.isTransit) {
      rows.add(
        _TimelineRow(
          time: itinerary.endTime,
          marker: const _DestinationMarker(),
          child: _PlaceTitle(
            title: itinerary.destination.name,
            subtitle: tr('Destí'),
          ),
        ),
      );
    }

    return Column(children: rows);
  }

  /// Files d'un tram en bicicleta (US #21, #118). Amb bici compartida,
  /// també on s'agafa i on es deixa, a les estacions.
  List<Widget> _cyclingRows(
    ItineraryLeg leg, {
    required ItineraryLeg? next,
    required ItineraryLeg? changeFrom,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final shared = leg.mode == LegMode.bikeShare;
    final rail = _Rail.forLeg(leg);
    return [
      if (shared)
        _TimelineRow(
          time: leg.startTime,
          marker: SizedBox.square(
            dimension: 22,
            child: BikeStopMarker(mode: leg.mode),
          ),
          rail: rail,
          child: _PlaceTitle(
            title: tr('Agafa una bici a {0}', [leg.from.name]),
            subtitle: switch (leg.from.bikeAvailability) {
              final availability? => tr('{0} bicis disponibles ara', [
                availability.bikes,
              ]),
              null => tr('Estació de bici compartida'),
            },
            trailing: changeFrom == null
                ? null
                : ModeChangeIndicator(from: changeFrom, to: leg),
          ),
        ),
      _TimelineRow(
        rail: rail,
        selected: selected,
        onTap: onTap,
        child: _CycleStep(leg: leg),
      ),
      if (shared)
        _TimelineRow(
          time: leg.endTime,
          marker: SizedBox.square(
            dimension: 22,
            child: BikeStopMarker(mode: leg.mode, dropOff: true),
          ),
          rail: next == null ? null : _Rail.forLeg(next),
          child: _PlaceTitle(
            title: tr('Deixa la bici a {0}', [leg.to.name]),
            subtitle: switch (leg.to.bikeAvailability) {
              final availability? => tr('{0} llocs lliures ara', [
                availability.docks,
              ]),
              null => tr('Comprova que hi hagi lloc lliure'),
            },
          ),
        ),
    ];
  }
}

/// Fila de la llista: hora a l'esquerra, marcador i línia vertical (el
/// "rail"), i el contingut a la dreta.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.child,
    this.time,
    this.scheduledTime,
    this.isRealtime = false,
    this.marker,
    this.rail,
    this.selected = false,
    this.onTap,
  });

  final Widget child;
  final DateTime? time;

  /// Hora teòrica, ratllada si el temps real la canvia.
  final DateTime? scheduledTime;
  final bool isRealtime;
  final Widget? marker;

  /// Línia que baixa des del marcador fins a la fila següent.
  final _Rail? rail;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final rowTime = time;
    final scheduled = scheduledTime;

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _timeColumnWidth,
            child: rowTime == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatDepartureTime(rowTime),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isRealtime
                              ? departureLiveColorOf(context)
                              : AppTheme.textPrimaryOf(context),
                        ),
                      ),
                      if (scheduled != null)
                        Text(
                          formatDepartureTime(scheduled),
                          style: TextStyle(
                            fontSize: 12,
                            color: departureScheduledColorOf(context),
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
          ),
          SizedBox(
            width: _railColumnWidth,
            child: Column(
              children: [
                ?marker,
                if (rail != null) Expanded(child: rail!),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: child,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return row;

    return Material(
      color: selected
          ? AppTheme.primaryDark.withValues(alpha: 0.06)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: row,
      ),
    );
  }
}

/// Línia vertical entre files: contínua del color de la línia, o de punts
/// grisos quan es camina o s'espera.
class _Rail extends StatelessWidget {
  const _Rail.walk() : color = _walkRailColor, dotted = true;

  const _Rail.line(this.color) : dotted = false;

  /// Contínua per a les línies i la bici; de punts per caminar.
  factory _Rail.forLeg(ItineraryLeg leg) =>
      leg.mode == LegMode.walk ? const _Rail.walk() : _Rail.line(leg.color);

  final Color color;
  final bool dotted;

  @override
  Widget build(BuildContext context) {
    if (!dotted) {
      return Center(child: Container(width: 6, color: color));
    }
    return CustomPaint(
      painter: _DottedRailPainter(color),
      child: const SizedBox.expand(),
    );
  }
}

class _DottedRailPainter extends CustomPainter {
  const _DottedRailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final x = size.width / 2;
    for (var y = 6.0; y < size.height; y += 9) {
      canvas.drawCircle(Offset(x, y), 2.4, paint);
    }
  }

  @override
  bool shouldRepaint(_DottedRailPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PlaceMarker extends StatelessWidget {
  const _PlaceMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: AppTheme.primaryDark, width: 4),
      ),
    );
  }
}

class _DestinationMarker extends StatelessWidget {
  const _DestinationMarker();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.location_on_rounded,
      size: 24,
      color: AppTheme.primaryOf(context),
    );
  }
}

class _StopMarker extends StatelessWidget {
  const _StopMarker({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 4),
      ),
    );
  }
}

class _PlaceTitle extends StatelessWidget {
  const _PlaceTitle({required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;

  /// P. ex. l'indicador de canvi de mitjà.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = subtitle;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimaryOf(context),
          ),
        ),
        if (text != null)
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
      ],
    );
    if (trailing == null) return column;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column),
        const SizedBox(width: 8),
        trailing!,
      ],
    );
  }
}

/// Tram a peu: "Camina 4 min · 300 m", o "Transbord" entre dues línies.
class _WalkStep extends StatelessWidget {
  const _WalkStep({
    required this.leg,
    required this.isTransfer,
    this.changeFrom,
    this.changeTo,
  });

  final ItineraryLeg leg;
  final bool isTransfer;

  /// En un canvi, els vehicles d'abans i de després (#118).
  final ItineraryLeg? changeFrom;
  final ItineraryLeg? changeTo;

  @override
  Widget build(BuildContext context) {
    final minutes = (leg.duration.inSeconds / 60).ceil();
    final distance = leg.distanceMeters;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            isTransfer
                ? Icons.transfer_within_a_station_rounded
                : leg.mode.icon,
            size: 22,
            color: AppTheme.textSecondaryOf(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isTransfer
                      ? tr('Transbord · camina {0} min', [minutes])
                      : tr('Camina {0} min', [minutes]),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimaryOf(context),
                  ),
                ),
                Text(
                  [
                    if (distance != null)
                      RouteOptionsSheet.formatDistance(distance),
                    tr('fins a {0}', [leg.to.name]),
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
          if (changeFrom != null && changeTo != null) ...[
            const SizedBox(width: 8),
            ModeChangeIndicator(from: changeFrom!, to: changeTo!),
          ],
        ],
      ),
    );
  }
}

/// Tram en bicicleta: «En bici 12 min · 3,1 km fins a …».
class _CycleStep extends StatelessWidget {
  const _CycleStep({required this.leg});

  final ItineraryLeg leg;

  @override
  Widget build(BuildContext context) {
    final minutes = (leg.duration.inSeconds / 60).ceil();
    final distance = leg.distanceMeters;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          LegModeChip(mode: leg.mode),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  leg.mode == LegMode.bikeShare
                      ? tr('En bici compartida {0} min', [minutes])
                      : tr('En bici {0} min', [minutes]),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimaryOf(context),
                  ),
                ),
                Text(
                  [
                    if (distance != null)
                      RouteOptionsSheet.formatDistance(distance),
                    tr('fins a {0}', [leg.to.name]),
                  ].join(' · '),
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
    );
  }
}

class _WaitStep extends StatelessWidget {
  const _WaitStep({required this.wait});

  final Duration wait;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            Icons.hourglass_bottom_rounded,
            size: 20,
            color: AppTheme.textMutedOf(context),
          ),
          const SizedBox(width: 8),
          Text(
            tr('Espera {0} min', [wait.inMinutes]),
            style: TextStyle(
              fontSize: 13,
              fontStyle: FontStyle.italic,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pujada a una línia: parada, línia i direcció, temps real o teòric,
/// incidències i parades intermèdies plegables.
class _TransitStep extends StatelessWidget {
  const _TransitStep({required this.leg});

  final ItineraryLeg leg;

  @override
  Widget build(BuildContext context) {
    final line = leg.line!;
    final delay = leg.delayMinutes;
    final headsign = line.headsign;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          leg.from.name,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimaryOf(context),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            LineBadge(line: line, mode: leg.mode),
            if (headsign != null)
              Text(
                tr('direcció {0}', [headsign]),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            DepartureSourceChip(isRealtime: leg.isRealtime),
            if (leg.expectedDelay case final expectedDelay?
                when !leg.isRealtime)
              ExpectedDelayChip(delay: expectedDelay),
            if (delay != null && delay > 0) _DelayChip(text: '+$delay min'),
            if (delay != null && delay < 0)
              _DelayChip(
                text: tr('{0} min avançat', [delay.abs()]),
                early: true,
              ),
          ],
        ),
        for (final alert in leg.alerts) ...[
          const SizedBox(height: 8),
          _AlertCard(alert: alert),
        ],
        const SizedBox(height: 6),
        _IntermediateStops(leg: leg),
      ],
    );
  }
}

class _DelayChip extends StatelessWidget {
  const _DelayChip({required this.text, this.early = false});

  final String text;
  final bool early;

  @override
  Widget build(BuildContext context) {
    final color = early
        ? departureEarlyColorOf(context)
        : departureLateColorOf(context);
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

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert});

  final ItineraryAlert alert;

  @override
  Widget build(BuildContext context) {
    final description = alert.description;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: incidentBackgroundOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: incidentBorderOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: incidentColorOf(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: incidentColorOf(context),
                  ),
                ),
                if (description != null)
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: incidentColorOf(context),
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

/// "2 parades · 5 min", que en tocar-ho mostra les parades intermèdies.
class _IntermediateStops extends StatefulWidget {
  const _IntermediateStops({required this.leg});

  final ItineraryLeg leg;

  @override
  State<_IntermediateStops> createState() => _IntermediateStopsState();
}

class _IntermediateStopsState extends State<_IntermediateStops> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final leg = widget.leg;
    final stops = leg.intermediateStops;
    // Parades fins a baixar, incloent-hi la de baixada.
    final rides = stops.length + 1;
    final minutes = (leg.duration.inSeconds / 60).ceil();
    final summary =
        '${rides == 1 ? tr('1 parada') : tr('{0} parades', [rides])} · '
        '$minutes min';

    if (stops.isEmpty) {
      return Text(
        summary,
        style: TextStyle(
          fontSize: 13,
          color: AppTheme.textSecondaryOf(context),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.navyOf(context, AppTheme.primaryMedium),
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                  color: AppTheme.navyOf(context, AppTheme.primaryMedium),
                  semanticLabel: _expanded
                      ? tr('Amagar parades intermèdies')
                      : tr('Mostrar parades intermèdies'),
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          for (final stop in stops)
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: leg.color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      stop.name,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                  ),
                  if (stop.time != null)
                    Text(
                      formatDepartureTime(stop.time!),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}
