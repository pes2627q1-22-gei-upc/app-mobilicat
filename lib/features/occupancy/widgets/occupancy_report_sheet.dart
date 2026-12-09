import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/occupancy/model/occupancy.dart';
import 'package:app_mobilicat/features/occupancy/services/occupancy_api_service.dart';
import 'package:app_mobilicat/features/occupancy/viewmodel/occupancy_store.dart';
import 'package:flutter/material.dart';

/// Construeix l'informe amb el nivell triat i, des d'una parada, la sortida
/// triada.
typedef OccupancyReportBuilder = OccupancyReport Function(
  OccupancyLevel level,
  LineArrival? departure,
);

/// Sortides de les quals es pot informar: les que circulen i tenen línia i
/// viatge (l'informe va lligat al viatge concret).
List<LineArrival> reportableDepartures(Iterable<LineArrival> departures) => [
  for (final departure in departures)
    if (departure.status == DepartureStatus.scheduled &&
        (departure.routeId?.isNotEmpty ?? false) &&
        (departure.journeyId?.isNotEmpty ?? false))
      departure,
];

/// Flux complet per informar de l'ocupació (US #41):
/// 1. Sense sessió, la demana (cal haver iniciat sessió).
/// 2. Obre el full: des d'una parada, primer es tria la sortida
///    ([departures]); després, el nivell.
/// 3. Si s'envia bé, ho confirma amb un avís.
Future<void> startOccupancyReport(
  BuildContext context, {
  required String subtitle,
  required OccupancyReportBuilder buildReport,
  List<LineArrival> departures = const [],
  Color Function(String line)? lineColorOf,
  OccupancyStore? store,
}) async {
  final occupancy = store ?? OccupancyStore.instance;

  if (!occupancy.isSignedIn) {
    final signedIn = await _askToSignIn(context);
    if (!signedIn || !context.mounted || !occupancy.isSignedIn) return;
  }

  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => OccupancyReportSheet(
      subtitle: subtitle,
      departures: departures,
      lineColorOf: lineColorOf,
      onSubmit: (level, departure) =>
          occupancy.report(buildReport(level, departure)),
    ),
  );

  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(tr('Gràcies per informar de l’ocupació!'))),
      );
  }
}

/// Retorna si l'usuari ha acabat iniciant sessió.
Future<bool> _askToSignIn(BuildContext context) async {
  final wantsSignIn = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Inicia sessió per informar de l’ocupació')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Cancel·la')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Inicia sessió')),
        ),
      ],
    ),
  );
  if (wantsSignIn != true || !context.mounted) return false;

  await Navigator.push<bool>(
    context,
    MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
  );
  return true;
}

/// Full inferior «Com va de ple?» (#316, #319).
///
/// Amb [departures] (des d'una parada) primer es tria de quina sortida
/// s'informa. Després es toca el nivell (buit, moderat o ple) i s'envia
/// directament. Si [onSubmit] llança un [OccupancyException], el full en
/// mostra el missatge i es queda obert; si acaba bé, es tanca amb `true`.
class OccupancyReportSheet extends StatefulWidget {
  const OccupancyReportSheet({
    required this.subtitle,
    required this.onSubmit,
    super.key,
    this.departures = const [],
    this.lineColorOf,
  });

  /// Què s'està valorant, p. ex. «Línia V15 · Barceloneta» o el nom de la
  /// parada.
  final String subtitle;
  final List<LineArrival> departures;
  final Color Function(String line)? lineColorOf;
  final Future<void> Function(OccupancyLevel level, LineArrival? departure)
  onSubmit;

  static Key levelKey(OccupancyLevel level) =>
      Key('occupancy_level_${level.name}');

  static Key departureKey(int index) => Key('occupancy_departure_$index');

  @override
  State<OccupancyReportSheet> createState() => _OccupancyReportSheetState();
}

class _OccupancyReportSheetState extends State<OccupancyReportSheet> {
  LineArrival? _departure;
  OccupancyLevel? _sending;
  String? _error;

  bool get _choosingDeparture =>
      widget.departures.isNotEmpty && _departure == null;

  Future<void> _send(OccupancyLevel level) async {
    setState(() {
      _sending = level;
      _error = null;
    });
    try {
      await widget.onSubmit(level, _departure);
      if (mounted) Navigator.pop(context, true);
    } on OccupancyException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = null;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _choosingDeparture
              ? _buildDepartures(context)
              : _buildLevels(context),
        ),
      ),
    );
  }

  Widget _title(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.bold,
      color: AppTheme.textPrimaryOf(context),
    ),
  );

  Widget _subtitle(String text) => Text(
    text,
    style: TextStyle(fontSize: 14, color: AppTheme.textSecondaryOf(context)),
  );

  Widget _buildDepartures(BuildContext context) {
    return Column(
      key: const ValueKey('departures'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(tr('Quin vehicle?')),
        const SizedBox(height: 4),
        _subtitle(tr('Tria la sortida de la qual vols informar.')),
        const SizedBox(height: 12),
        for (final (index, departure) in widget.departures.indexed)
          ListTile(
            key: OccupancyReportSheet.departureKey(index),
            contentPadding: EdgeInsets.zero,
            leading: _LineBadge(
              text: departure.line,
              color:
                  widget.lineColorOf?.call(departure.line) ??
                  AppTheme.primaryDark,
            ),
            title: Text(
              departure.destination,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
            trailing: Text(
              departureCountdownText(departure).toLowerCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: departureCountdownColor(departure, context),
              ),
            ),
            onTap: () => setState(() => _departure = departure),
          ),
      ],
    );
  }

  Widget _buildLevels(BuildContext context) {
    final departure = _departure;
    final subtitle = departure == null
        ? widget.subtitle
        : '${departure.line} → ${departure.destination}';

    return Column(
      key: const ValueKey('levels'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (departure != null)
              IconButton(
                tooltip: tr('Enrere'),
                onPressed: _sending == null
                    ? () => setState(() {
                        _departure = null;
                        _error = null;
                      })
                    : null,
                icon: Icon(
                  Icons.arrow_back,
                  color: AppTheme.primaryOf(context),
                ),
              ),
            Expanded(child: _title(tr('Com va de ple?'))),
          ],
        ),
        const SizedBox(height: 4),
        _subtitle(subtitle),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final level in OccupancyLevel.values) ...[
              if (level != OccupancyLevel.values.first)
                const SizedBox(width: 10),
              Expanded(
                child: _LevelButton(
                  key: OccupancyReportSheet.levelKey(level),
                  level: level,
                  sending: _sending == level,
                  onTap: _sending == null ? () => _send(level) : null,
                ),
              ),
            ],
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
        const SizedBox(height: 12),
        Text(
          tr('El teu informe ajuda els altres a triar millor.'),
          style: TextStyle(fontSize: 12, color: AppTheme.textMutedOf(context)),
        ),
      ],
    );
  }
}

/// Botó gran d'un nivell: icona i nom del color del nivell.
class _LevelButton extends StatelessWidget {
  const _LevelButton({
    required this.level,
    required this.sending,
    required this.onTap,
    super.key,
  });

  final OccupancyLevel level;
  final bool sending;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = level.color;
    return Semantics(
      button: true,
      label: level.label,
      excludeSemantics: true,
      child: Material(
        color: color.withAlpha(onTap == null && !sending ? 12 : 26),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withAlpha(140), width: 1.5),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 34,
                  child: sending
                      ? Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: color,
                            ),
                          ),
                        )
                      : Icon(level.icon, size: 34, color: color),
                ),
                const SizedBox(height: 8),
                Text(
                  level.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineBadge extends StatelessWidget {
  const _LineBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }
}
