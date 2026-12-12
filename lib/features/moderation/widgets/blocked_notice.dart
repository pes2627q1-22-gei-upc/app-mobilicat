import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/block_appeal_sheet.dart';
import 'package:flutter/material.dart';

/// Avís de compte bloquejat (#282).
///
/// El bloqueig només afecta la part social (xat, incidències, vots i
/// denúncies): el mapa i les rutes es poden fer servir igual.
///
/// [BlockedNotice] va a sota del xat, en lloc del camp per escriure;
/// [showBlockedDialog], quan s'intenta fer una acció social.
class BlockedNotice extends StatelessWidget {
  const BlockedNotice({this.store, super.key});

  static const appealKey = Key('blocked-appeal');

  final ModerationStore? store;

  @override
  Widget build(BuildContext context) {
    final moderation = store ?? ModerationStore.instance;
    final error = Theme.of(context).colorScheme.error;

    return ListenableBuilder(
      listenable: moderation,
      builder: (context, _) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.08),
          border: Border(top: BorderSide(color: error.withValues(alpha: 0.3))),
        ),
        child: SafeArea(
          top: false,
          child: _BlockedDetails(store: moderation, compact: true),
        ),
      ),
    );
  }
}

/// Targeta de compte bloquejat per al perfil. No ocupa res si el compte no
/// està bloquejat.
class BlockedCard extends StatelessWidget {
  const BlockedCard({this.store, super.key});

  final ModerationStore? store;

  @override
  Widget build(BuildContext context) {
    final moderation = store ?? ModerationStore.instance;
    final error = Theme.of(context).colorScheme.error;

    return ListenableBuilder(
      listenable: moderation,
      builder: (context, _) {
        if (!moderation.isBlocked) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: error.withValues(alpha: 0.3)),
            ),
            child: _BlockedDetails(store: moderation, compact: true),
          ),
        );
      },
    );
  }
}

/// Diàleg de compte bloquejat. Mentre es mostra, torna a demanar l'estat:
/// potser un administrador ja l'ha desbloquejat, o ja hi ha un recurs enviat.
Future<void> showBlockedDialog(BuildContext context, {ModerationStore? store}) {
  final moderation = store ?? ModerationStore.instance;
  unawaited(moderation.refresh());
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => ListenableBuilder(
      listenable: moderation,
      builder: (context, _) {
        final blocked = moderation.isBlocked;
        return AlertDialog(
          icon: Icon(
            blocked ? Icons.block_rounded : Icons.check_circle_outline,
            color: blocked ? Theme.of(context).colorScheme.error : null,
          ),
          title: Text(
            blocked
                ? tr('El teu compte està bloquejat')
                : tr('El teu compte ja no està bloquejat'),
          ),
          content: blocked
              ? _BlockedDetails(store: moderation, compact: false)
              : Text(tr('Ja pots tornar a participar a la comunitat.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('D’acord')),
            ),
          ],
        );
      },
    ),
  );
}

class _BlockedDetails extends StatelessWidget {
  const _BlockedDetails({required this.store, required this.compact});

  final ModerationStore store;

  /// Banner (amb títol) o contingut del diàleg (el títol ja hi és).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final restriction = store.restriction ?? const AccountRestriction();
    final appeal = store.blockAppeal;
    final secondary = AppTheme.textSecondaryOf(context);
    final until = restriction.blockedUntil;
    final reason = restriction.reason;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact)
          Row(
            children: [
              Icon(
                Icons.block_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('El teu compte està bloquejat'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        if (compact) const SizedBox(height: 4),
        Text(
          tr(
            'No pots escriure al xat, publicar ni valorar incidències ni '
            'denunciar. El mapa i les rutes funcionen igual.',
          ),
          style: TextStyle(fontSize: 13, color: secondary),
        ),
        if (reason != null) ...[
          const SizedBox(height: 6),
          Text(
            tr('Motiu: {0}', [reason]),
            style: const TextStyle(fontSize: 13),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          until == null
              ? tr('Fins que un administrador el revisi.')
              : tr('Fins al {0}.', [formatModerationDate(until)]),
          style: TextStyle(fontSize: 13, color: secondary),
        ),
        const SizedBox(height: 8),
        if (appeal == null || appeal.status == AppealStatus.rejected) ...[
          if (appeal?.status == AppealStatus.rejected)
            _AppealState(appeal: appeal!),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: BlockedNotice.appealKey,
              onPressed: () =>
                  unawaited(showBlockAppealSheet(context, store: store)),
              icon: const Icon(Icons.gavel_rounded, size: 18),
              label: Text(tr('Recórrer el bloqueig')),
            ),
          ),
        ] else
          _AppealState(appeal: appeal),
      ],
    );
  }
}

/// Estat de la sol·licitud per treure el bloqueig.
class _AppealState extends StatelessWidget {
  const _AppealState({required this.appeal});

  final BlockAppeal appeal;

  @override
  Widget build(BuildContext context) {
    final resolution = appeal.resolution;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                switch (appeal.status) {
                  AppealStatus.pending => Icons.hourglass_top_rounded,
                  AppealStatus.accepted => Icons.check_circle_outline,
                  AppealStatus.rejected => Icons.cancel_outlined,
                },
                size: 18,
                color: AppTheme.textSecondaryOf(context),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr('Sol·licitud de revisió: {0}', [appeal.status.label]),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (resolution != null)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 2),
              child: Text(
                resolution,
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondaryOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// «dd/mm/aaaa hh:mm» en hora local.
String formatModerationDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} '
      '${two(date.hour)}:${two(date.minute)}';
}
