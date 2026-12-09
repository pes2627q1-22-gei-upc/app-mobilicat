import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter/material.dart';

/// Targeta de reputació del perfil (#297): nivell, punts, progrés fins al
/// nivell següent i d'on surten els punts.
class ReputationCard extends StatelessWidget {
  const ReputationCard({required this.reputation, super.key});

  /// Null mentre el backend no la retorni.
  final UserReputation? reputation;

  @override
  Widget build(BuildContext context) {
    final reputation = this.reputation;
    final secondary = AppTheme.textSecondaryOf(context);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppTheme.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: secondary.withValues(alpha: 0.2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: reputation == null
            ? _Unavailable(color: secondary)
            : _Details(reputation: reputation, secondary: secondary),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.emoji_events_outlined, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Reputació'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                tr('La reputació encara no està disponible.'),
                style: TextStyle(fontSize: 13, color: color),
              ),
            ],
          ),
        ),
      ],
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
              child: Icon(level.icon, color: level.color),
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
                      color: level.color,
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
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: reputation.progressToNextLevel,
            minHeight: 8,
            color: level.color,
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
      ],
    );
  }
}
