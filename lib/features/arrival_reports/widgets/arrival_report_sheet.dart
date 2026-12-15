import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/arrival_reports/model/arrival_report.dart';
import 'package:app_mobilicat/features/arrival_reports/services/arrival_reports_api_service.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/departure_time_info.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:flutter/material.dart';

/// Quant enrere i endavant es consideren «ara» les sortides d'una parada.
const Duration arrivalReportPast = Duration(minutes: 10);
const Duration arrivalReportAhead = Duration(minutes: 15);

/// Sortides de les quals es pot reportar l'arribada: les que circulen, tenen
/// `routeId` i són cap a ara ([arrivalReportPast] enrere, [arrivalReportAhead]
/// endavant, segons l'hora efectiva), per ordre d'hora.
List<LineArrival> arrivalReportCandidates(
  Iterable<LineArrival> departures, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final from = reference.subtract(arrivalReportPast);
  final to = reference.add(arrivalReportAhead);
  final result = [
    for (final departure in departures)
      if (departure.status == DepartureStatus.scheduled &&
          (departure.routeId?.isNotEmpty ?? false) &&
          departure.effectiveTime != null &&
          !departure.effectiveTime!.isBefore(from) &&
          !departure.effectiveTime!.isAfter(to))
        departure,
  ]..sort((a, b) => a.effectiveTime!.compareTo(b.effectiveTime!));
  return result;
}

/// Obre el full «Quin vehicle acaba d'arribar?» d'una parada (US #37).
/// Es dona per fet que l'usuari ja ha iniciat sessió. Retorna `true` si el
/// report s'ha enviat.
Future<bool> showArrivalReportSheet(
  BuildContext context, {
  required Stop stop,
  Color Function(String line)? lineColorOf,
  ArrivalReportsApiService? service,
  DateTime? now,
}) async {
  final api = service ?? ArrivalReportsApiService();
  var sent = false;
  try {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppTheme.surfaceOf(context),
      builder: (_) => ArrivalReportSheet(
        subtitle: stop.name,
        departures: arrivalReportCandidates(stop.arrivals, now: now),
        lineColorOf: lineColorOf,
        onSubmit: (departure) async {
          final result = await api.report(
            ArrivalReportRequest(
              stopId: departure.stopId ?? stop.id,
              routeId: departure.routeId!,
              directionId: departure.directionId,
            ),
          );
          sent = true;
          return result;
        },
      ),
    );
    return sent;
  } finally {
    if (service == null) api.dispose();
  }
}

/// Full inferior «Quin vehicle acaba d'arribar?» (#230, #231, #232).
///
/// 1. Llista les [departures] (ja filtrades); se'n tria una.
/// 2. «Ha arribat ara» crida [onSubmit]; mentre dura, no es pot tornar a
///    enviar.
/// 3. Si va bé, el full mostra el resum del report i el seu estat. Si llança
///    un [ArrivalReportException], en mostra el missatge i es pot reintentar.
class ArrivalReportSheet extends StatefulWidget {
  const ArrivalReportSheet({
    required this.subtitle,
    required this.departures,
    required this.onSubmit,
    super.key,
    this.lineColorOf,
  });

  /// Nom de la parada.
  final String subtitle;
  final List<LineArrival> departures;
  final Color Function(String line)? lineColorOf;
  final Future<ArrivalReportResult> Function(LineArrival departure) onSubmit;

  static Key departureKey(int index) => Key('arrival_departure_$index');
  static const Key confirmKey = Key('arrival_confirm');
  static const Key resultKey = Key('arrival_result');
  static const Key statusKey = Key('arrival_status');
  static const Key ambiguousKey = Key('arrival_ambiguous');
  static const Key errorKey = Key('arrival_error');
  static const Key closeKey = Key('arrival_close');

  @override
  State<ArrivalReportSheet> createState() => _ArrivalReportSheetState();
}

class _ArrivalReportSheetState extends State<ArrivalReportSheet> {
  LineArrival? _selected;
  bool _sending = false;
  String? _error;
  ArrivalReportResult? _result;

  Future<void> _send() async {
    final departure = _selected;
    if (departure == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(departure);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _result = result;
      });
    } on ArrivalReportException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error.message;
      });
      if (error.kind == ArrivalReportErrorKind.accountBlocked) {
        await showBlockedDialog(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_result != null) {
      body = _buildResult(context, _result!);
    } else if (widget.departures.isEmpty) {
      body = _buildEmpty(context);
    } else {
      body = _buildChoose(context);
    }
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: body,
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

  Widget _buildEmpty(BuildContext context) {
    return Column(
      key: const ValueKey('empty'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(tr('Quin vehicle acaba d’arribar?')),
        const SizedBox(height: 4),
        _subtitle(widget.subtitle),
        const SizedBox(height: 16),
        Text(
          tr(
            'No hi ha cap sortida propera de la qual es pugui '
            'reportar l’arribada.',
          ),
          style: TextStyle(color: AppTheme.textSecondaryOf(context)),
        ),
      ],
    );
  }

  Widget _buildChoose(BuildContext context) {
    final primary = AppTheme.primaryOf(context);
    return Column(
      key: const ValueKey('choose'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(tr('Quin vehicle acaba d’arribar?')),
        const SizedBox(height: 4),
        _subtitle(widget.subtitle),
        const SizedBox(height: 8),
        for (final (index, departure) in widget.departures.indexed)
          ListTile(
            key: ArrivalReportSheet.departureKey(index),
            contentPadding: EdgeInsets.zero,
            selected: identical(_selected, departure),
            selectedTileColor: primary.withValues(alpha: 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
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
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatDepartureTime(departure.effectiveTime!),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: departureCountdownColor(departure, context),
                  ),
                ),
                if (identical(_selected, departure)) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle, color: primary, size: 20),
                ],
              ],
            ),
            onTap: _sending
                ? null
                : () => setState(() => _selected = departure),
          ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            key: ArrivalReportSheet.errorKey,
            style: TextStyle(color: AppTheme.errorOf(context, Colors.red)),
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: ArrivalReportSheet.confirmKey,
            onPressed: _selected == null || _sending ? null : _send,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            child: _sending
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    tr('Ha arribat ara'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, ArrivalReportResult result) {
    final selected = _selected;
    final published = result.status == ArrivalReportStatus.published;
    final pending = result.status == ArrivalReportStatus.pending;
    final statusColor = published
        ? departureLiveColorOf(context)
        : departureScheduledColorOf(context);

    return Column(
      key: const ValueKey('result'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(tr('Quin vehicle acaba d’arribar?')),
        const SizedBox(height: 4),
        _subtitle(widget.subtitle),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: departureLiveColorOf(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                result.summary(
                  fallbackDestination: selected?.destination,
                  fallbackLine: selected?.line,
                ),
                key: ArrivalReportSheet.resultKey,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
            ),
          ],
        ),
        if (published || pending) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  published ? Icons.public : Icons.hourglass_top_rounded,
                  size: 18,
                  color: statusColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    published
                        ? tr('Publicat. Gràcies per ajudar!')
                        : tr(
                            'Pendent: es publicarà quan altres usuaris '
                            'ho confirmin.',
                          ),
                    key: ArrivalReportSheet.statusKey,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (result.isAmbiguous) ...[
          const SizedBox(height: 10),
          Text(
            tr('Pot ser que fos un altre vehicle de la mateixa línia.'),
            key: ArrivalReportSheet.ambiguousKey,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: ArrivalReportSheet.closeKey,
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            child: Text(
              tr('Tancar'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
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
