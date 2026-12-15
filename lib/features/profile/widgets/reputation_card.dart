import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:app_mobilicat/features/profile/widgets/reputation_levels_sheet.dart';
import 'package:flutter/material.dart';

/// Targeta de reputació del perfil (#297): nivell, punts, progrés fins al
/// nivell següent i d'on surten els punts. Tocant-la s'obren tots els
/// nivells (vegeu [showReputationLevels]).
class ReputationCard extends StatelessWidget {
  const ReputationCard({required this.reputation, super.key});

  final UserReputation reputation;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.textSecondaryOf(context);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: AppTheme.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: secondary.withValues(alpha: 0.2)),
      ),
      child: InkWell(
        onTap: () => showReputationLevels(context, reputation),
        child: Semantics(
          button: true,
          hint: tr('Veure els nivells de reputació'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _Details(reputation: reputation, secondary: secondary),
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.reputation, required this.secondary});

  final UserReputation reputation;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    final level = reputation.level;
    final next = level.next;
    final missing = reputation.pointsToNextLevel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: level.color.withValues(alpha: 0.15),
              child: Icon(level.icon, color: level.colorOf(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Reputació'),
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                  Text(
                    level.label,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: level.colorOf(context),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              tr('{0} punts', [reputation.points]),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryOf(context),
              ),
            ),
            Icon(Icons.chevron_right, color: secondary),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: reputation.progressToNextLevel,
            minHeight: 8,
            color: level.colorOf(context),
            backgroundColor: level.color.withValues(alpha: 0.15),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          next == null || missing == null
              ? tr('Has arribat al nivell màxim!')
              : tr('{0} punts per arribar a {1}', [missing, next.label]),
          style: TextStyle(fontSize: 12, color: secondary),
        ),
        const SizedBox(height: 12),
        Text(
          tr('{0} incidències publicades · {1} valoracions útils rebudes', [
            reputation.incidentsPublished,
            reputation.usefulVotesReceived,
          ]),
          style: TextStyle(fontSize: 13, color: secondary),
        ),
        const SizedBox(height: 4),
        Text(switch (reputation.arrivalReportsValidated) {
          // Sense cap, s'explica com se'n valida un.
          0 => tr(
            'També guanyes punts quan algú altre confirma una arribada que '
            'has reportat.',
          ),
          1 => tr('1 report d’arribada validat'),
          final count => tr('{0} reports d’arribada validats', [count]),
        }, style: TextStyle(fontSize: 13, color: secondary)),
      ],
    );
  }
}
