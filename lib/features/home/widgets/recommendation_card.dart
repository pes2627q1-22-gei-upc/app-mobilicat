import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/mobility_recommendation.dart';
import 'package:flutter/material.dart';

/// Targeta de recomanació proactiva («Cap a la feina?», Taiga #30 / #334).
///
/// Germana de la targeta «Surt en X min» de la pantalla d'inici: mateixa
/// forma, colors i xip de línia. Mostra quan cal sortir per fer un trajecte
/// habitual, per què es proposa i què es pot fer: programar-lo, descartar-lo
/// ara o no tornar-lo a suggerir.
///
/// Si la recomanació no té sortida per a ara (`suggestion == null`) es
/// pinta la variant compacta, només amb el patró.
///
/// Només fa servir els callbacks; no sap res de l'API ni de les pantalles.
class RecommendationCard extends StatefulWidget {
  const RecommendationCard({
    required this.recommendation,
    required this.onSchedule,
    required this.onDismiss,
    super.key,
    this.onNeverSuggest,
    this.onOpen,
    this.clock = DateTime.now,
  });

  final MobilityRecommendation recommendation;

  /// «Programa'l»: desar-la com a trajecte programat (#336).
  final VoidCallback onSchedule;

  /// «Ara no»: amagar-la per ara.
  final VoidCallback onDismiss;

  /// «No m'ho tornis a suggerir», al menú. Sense callback no hi ha menú.
  final VoidCallback? onNeverSuggest;

  /// Tocar la targeta per veure la ruta. Sense callback no es pot tocar.
  final VoidCallback? onOpen;

  /// Hora actual; es pot canviar als tests.
  final DateTime Function() clock;

  static const Key scheduleKey = Key('recommendation_schedule');
  static const Key dismissKey = Key('recommendation_dismiss');
  static const Key menuKey = Key('recommendation_menu');
  static const Key neverSuggestKey = Key('recommendation_never_suggest');
  static const Key headlineKey = Key('recommendation_headline');

  @override
  State<RecommendationCard> createState() => _RecommendationCardState();
}

class _RecommendationCardState extends State<RecommendationCard> {
  Timer? _ticker;

  RecommendationSuggestion? get _suggestion => widget.recommendation.suggestion;

  @override
  void initState() {
    super.initState();
    // El compte enrere és en minuts: n'hi ha prou de refrescar-lo cada poc.
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _suggestion != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recommendation = widget.recommendation;

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          const SizedBox(height: 6),
          if (_suggestion case final suggestion?)
            _buildSuggestion(context, suggestion)
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                recommendation.compactText,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
            ),
        ],
      ),
    );

    return Container(
      width: double.infinity,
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
          if (widget.onOpen == null)
            content
          else
            Semantics(
              onTapHint: tr('Veure ruta'),
              child: InkWell(
                key: const Key('recommendation_open'),
                onTap: widget.onOpen,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
                child: content,
              ),
            ),
          _buildActions(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final recommendation = widget.recommendation;
    return Row(
      children: [
        Icon(
          recommendation.destinationKind.icon,
          size: 20,
          color: AppTheme.textSecondaryOf(context),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            recommendation.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
        ),
        if (widget.onNeverSuggest != null)
          PopupMenuButton<void>(
            key: RecommendationCard.menuKey,
            tooltip: tr('Més opcions'),
            icon: Icon(
              Icons.more_vert_rounded,
              color: AppTheme.textSecondaryOf(context),
            ),
            itemBuilder: (context) => [
              PopupMenuItem<void>(
                key: RecommendationCard.neverSuggestKey,
                onTap: widget.onNeverSuggest,
                child: Text(tr('No m’ho tornis a suggerir')),
              ),
            ],
          )
        else
          const SizedBox(height: 48),
      ],
    );
  }

  /// Verd (blau marí) si queda temps i ambre si cal anar-se'n aviat, com a
  /// la targeta «Surt en X min».
  Color _statusColor(BuildContext context, int minutes) {
    if (minutes > 5) return Theme.of(context).colorScheme.primary;
    return AppTheme.isDark(context)
        ? Colors.amber.shade300
        : Colors.orange.shade800;
  }

  Widget _buildSuggestion(
    BuildContext context,
    RecommendationSuggestion suggestion,
  ) {
    final now = widget.clock();
    final color = _statusColor(context, suggestion.minutesUntilLeave(now));
    final lineName = suggestion.lineName;
    final stopName = suggestion.stopName;
    final departure = suggestion.vehicleDeparture;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          suggestion.headline(now),
          key: RecommendationCard.headlineKey,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: -0.4,
          ),
        ),
        if (lineName != null || stopName != null || departure != null) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                if (lineName != null) ...[
                  _LineBadge(
                    name: lineName,
                    color: suggestion.lineColor ?? color,
                    textColor: suggestion.lineTextColor,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (stopName != null)
                        Text(
                          tr('Parada: {0}', [stopName]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimaryOf(context),
                          ),
                        ),
                      if (departure != null)
                        Text(
                          tr('El vehicle surt a les {0}', [_clock(departure)]),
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
        ],
        const SizedBox(height: 10),
        _buildReason(context),
      ],
    );
  }

  /// Per què es proposa, en petit: «Ho fas habitualment: Feiners cap a les
  /// 08:30» i, si es coneix, quantes vegades s'ha vist.
  Widget _buildReason(BuildContext context) {
    final recommendation = widget.recommendation;
    final style = TextStyle(
      fontSize: 12.5,
      color: AppTheme.textSecondaryOf(context),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.history_rounded,
              size: 14,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              recommendation.timesSeen > 1
                  ? tr('{0} · {1} vegades', [
                      recommendation.explanation,
                      recommendation.timesSeen,
                    ])
                  : recommendation.explanation,
              key: const Key('recommendation_reason'),
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            key: RecommendationCard.scheduleKey,
            onPressed: widget.onSchedule,
            icon: const Icon(Icons.event_repeat_rounded, size: 18),
            label: Text(tr('Programa’l')),
          ),
          TextButton(
            key: RecommendationCard.dismissKey,
            onPressed: widget.onDismiss,
            child: Text(tr('Ara no')),
          ),
        ],
      ),
    );
  }

  static String _clock(DateTime time) {
    final local = time.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

/// Xip de la línia, igual que el de la targeta «Surt en X min».
class _LineBadge extends StatelessWidget {
  const _LineBadge({required this.name, required this.color, this.textColor});

  final String name;
  final Color color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final foreground =
        textColor ??
        (ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : Colors.black);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        name,
        style: TextStyle(fontWeight: FontWeight.w800, color: foreground),
      ),
    );
  }
}

/// Opció de Preferències per activar o desactivar les recomanacions (#337).
/// No desa res: només mostra [value] i avisa amb [onChanged].
class RecommendationsSettingTile extends StatelessWidget {
  const RecommendationsSettingTile({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;

  /// Null deixa l'opció desactivada (p. ex. mentre es desa).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(tr('Recomanacions de trajectes')),
      subtitle: Text(
        tr('Fem servir els trajectes que busques i fas per suggerir-te’n'),
      ),
      secondary: Icon(
        value ? Icons.lightbulb : Icons.lightbulb_outline,
        color: Theme.of(context).colorScheme.primary,
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}
