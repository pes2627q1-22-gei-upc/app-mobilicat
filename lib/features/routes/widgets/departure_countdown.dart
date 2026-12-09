import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:flutter/material.dart';

/// Temps que falta per a una sortida: «Arribant» si falta menys d'un minut i,
/// si no, els minuts sencers que falten («3 min», «1 min»).
String countdownLabel(DateTime departure, DateTime now) {
  final left = departure.difference(now);
  if (left < const Duration(minutes: 1)) return tr('Arribant');
  return tr('{0} min', [left.inMinutes]);
}

/// Construeix la fila d'una sortida amb el text del compte enrere.
typedef DepartureCountdownBuilder = Widget Function(
  BuildContext context,
  LineArrival arrival,
  String label,
);

/// Les properes sortides del quadre de control (#135), amb un compte enrere
/// que baixa sol.
///
/// - Cada [tickInterval] es torna a calcular el temps que falta a partir de
///   l'hora de cada sortida, sense demanar dades noves al servidor.
/// - Les sortides que ja han passat desapareixen; si no en queda cap, es
///   mostra [empty] fins que arribin les noves.
class UpcomingDepartures extends StatefulWidget {
  const UpcomingDepartures({
    required this.arrivals,
    required this.itemBuilder,
    required this.empty,
    this.tickInterval = const Duration(seconds: 5),
    this.clock = DateTime.now,
    super.key,
  });

  /// Sortides ordenades per hora.
  final List<LineArrival> arrivals;
  final DepartureCountdownBuilder itemBuilder;

  /// El que es mostra quan totes les sortides han passat.
  final Widget empty;

  /// Cada quant s'actualitza el compte enrere.
  final Duration tickInterval;

  /// Hora actual. Es pot substituir als tests.
  final DateTime Function() clock;

  @override
  State<UpcomingDepartures> createState() => _UpcomingDeparturesState();
}

class _UpcomingDeparturesState extends State<UpcomingDepartures> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void didUpdateWidget(UpcomingDepartures oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tickInterval != widget.tickInterval) _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(widget.tickInterval, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final upcoming = [
      for (final arrival in widget.arrivals)
        if (arrival.effectiveTime case final time? when !time.isBefore(now))
          (arrival, time),
    ];
    if (upcoming.isEmpty) return widget.empty;

    return Column(
      children: [
        for (final (arrival, time) in upcoming)
          widget.itemBuilder(context, arrival, countdownLabel(time, now)),
      ],
    );
  }
}
