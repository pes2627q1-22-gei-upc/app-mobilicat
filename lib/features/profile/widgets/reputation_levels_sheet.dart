import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:flutter/material.dart';

/// Obre el full amb tots els nivells de reputació i el progrés de
/// [reputation]. Amb [own] els textos parlen a l'usuari («Has arribat…»);
/// sense, parlen d'un altre usuari («Ha arribat…»).
Future<void> showReputationLevels(
  BuildContext context,
  UserReputation reputation, {
  bool own = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => ReputationLevelsSheet(reputation: reputation, own: own),
  );
}

/// Tots els nivells en una línia horitzontal, amb un punt per nivell i la
/// línia pintada fins on ha arribat l'usuari.
class ReputationLevelsSheet extends StatelessWidget {
  const ReputationLevelsSheet({
    required this.reputation,
    super.key,
    this.own = true,
  });

  final UserReputation reputation;
  final bool own;

  static const Key progressKey = Key('reputation_levels_progress');

  /// Part de la línia pintada (0..1): un tram per nivell assolit més el
  /// que porta del tram actual.
  static double progressOf(UserReputation reputation) {
    const levels = ReputationLevel.values;
    final level = reputation.level;
    if (level.next == null) return 1;
    final done = level.index + reputation.progressToNextLevel;
    return (done / (levels.length - 1)).clamp(0, 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final level = reputation.level;
    final next = level.next;
    final missing = reputation.pointsToNextLevel;
    final secondary = AppTheme.textSecondaryOf(context);

    final String status;
    if (next == null || missing == null) {
      status = own
          ? tr('Has arribat al nivell màxim!')
          : tr('Ha arribat al nivell màxim.');
    } else {
      status = own
          ? tr('{0} punts per arribar a {1}', [missing, next.label])
          : tr('Li falten {0} punts per arribar a {1}', [missing, next.label]);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Nivells de reputació'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              tr('{0} punts', [reputation.points]),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryOf(context),
              ),
            ),
            const SizedBox(height: 20),
            _Timeline(
              current: level,
              progress: progressOf(reputation),
              secondary: secondary,
            ),
            const SizedBox(height: 16),
            Text(status, style: TextStyle(fontSize: 13, color: secondary)),
          ],
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.current,
    required this.progress,
    required this.secondary,
  });

  final ReputationLevel current;
  final double progress;
  final Color secondary;

  static const double _dot = 36;

  @override
  Widget build(BuildContext context) {
    const levels = ReputationLevel.values;
    final track = secondary.withValues(alpha: 0.2);

    return Stack(
      children: [
        // La línia va del centre del primer punt al de l'últim.
        Positioned(
          top: _dot / 2 - 2,
          left: 0,
          right: 0,
          child: FractionallySizedBox(
            widthFactor: 1 - 1 / levels.length,
            child: Stack(
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: track,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                FractionallySizedBox(
                  key: ReputationLevelsSheet.progressKey,
                  alignment: Alignment.centerLeft,
                  widthFactor: progress,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: current.colorOf(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final level in levels)
              Expanded(
                child: _LevelDot(
                  level: level,
                  reached: level.index <= current.index,
                  isCurrent: level == current,
                  secondary: secondary,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _LevelDot extends StatelessWidget {
  const _LevelDot({
    required this.level,
    required this.reached,
    required this.isCurrent,
    required this.secondary,
  });

  final ReputationLevel level;
  final bool reached;
  final bool isCurrent;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    final color = reached ? level.color : secondary.withValues(alpha: 0.5);
    return Column(
      key: Key('reputation_level_${level.name}'),
      children: [
        Container(
          width: _Timeline._dot,
          height: _Timeline._dot,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: reached ? level.color : AppTheme.surfaceOf(context),
            border: Border.all(color: color, width: isCurrent ? 3 : 2),
          ),
          child: Icon(
            level.icon,
            size: 18,
            color: reached ? Colors.white : color,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          level.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
            color: reached ? level.colorOf(context) : secondary,
          ),
        ),
        Text(
          tr('{0} punts', [level.minPoints]),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: secondary),
        ),
      ],
    );
  }
}
