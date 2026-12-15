import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/model/incident_vote.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:flutter/material.dart';

/// Botons «Útil / No útil» d'una incidència d'un altre usuari (#293, #296).
///
/// - Cal haver iniciat sessió; si no, es demana.
/// - Les incidències pròpies no es poden valorar: només se'n veu el recompte.
/// - Les oficials (dels operadors) no es valoren: no surten botons.
/// - Tornar a tocar el mateix botó treu el vot.
/// - El canvi es veu a l'instant i es desfà si el backend falla.
class IncidentVoteButtons extends StatefulWidget {
  const IncidentVoteButtons({
    required this.incident,
    super.key,
    this.service,
    this.session,
  });

  static const usefulKey = Key('incident-vote-useful');
  static const notUsefulKey = Key('incident-vote-not-useful');

  final IncidentReport incident;
  final IncidentsService? service;
  final SessionService? session;

  @override
  State<IncidentVoteButtons> createState() => _IncidentVoteButtonsState();
}

class _IncidentVoteButtonsState extends State<IncidentVoteButtons> {
  late IncidentVotes _votes = widget.incident.votes;
  bool _sending = false;

  IncidentsService get _service => widget.service ?? IncidentsService.instance;

  SessionService get _session => widget.session ?? SessionService.instance;

  @override
  void didUpdateWidget(IncidentVoteButtons oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Dades noves del backend (p. ex. en recarregar la llista).
    if (oldWidget.incident.votes != widget.incident.votes && !_sending) {
      _votes = widget.incident.votes;
    }
  }

  Future<void> _vote(IncidentVote vote) async {
    final id = widget.incident.id;
    if (id == null || _sending) return;

    if (!_session.isSignedIn) {
      final wentToSignIn = await askToSignIn(
        context,
        title: tr('Inicia sessió per valorar incidències'),
      );
      if (!wentToSignIn || !mounted || !_session.isSignedIn) return;
    }

    final previous = _votes;
    final next = previous.myVote == vote ? null : vote;
    // Un compte bloquejat no pot votar, però sí treure un vot que ja tenia.
    if (next != null && ModerationStore.instance.isBlocked) {
      await showBlockedDialog(context);
      return;
    }
    setState(() {
      _votes = previous.withMyVote(next);
      _sending = true;
    });

    try {
      final fromServer = await _service.vote(id, next);
      if (mounted && fromServer != null) setState(() => _votes = fromServer);
    } on IncidentsException catch (error) {
      if (!mounted) return;
      setState(() => _votes = previous);
      if (error.kind == IncidentsErrorKind.accountBlocked) {
        await showBlockedDialog(context);
        return;
      }
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final incident = widget.incident;
    // Les oficials no es valoren; les pròpies es veuen però no es voten.
    if (incident.id == null || incident.source != IncidentSource.community) {
      return const SizedBox.shrink();
    }

    final own = incident.isMine;

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _VoteChip(
          key: IncidentVoteButtons.usefulKey,
          label: tr('Útil'),
          count: _votes.useful,
          icon: Icons.thumb_up_alt_outlined,
          selectedIcon: Icons.thumb_up_alt,
          color: const Color(0xFF1B7F45),
          selected: _votes.myVote == IncidentVote.useful,
          onTap: own ? null : () => unawaited(_vote(IncidentVote.useful)),
        ),
        _VoteChip(
          key: IncidentVoteButtons.notUsefulKey,
          label: tr('No útil'),
          count: _votes.notUseful,
          icon: Icons.thumb_down_alt_outlined,
          selectedIcon: Icons.thumb_down_alt,
          color: const Color(0xFFC62828),
          selected: _votes.myVote == IncidentVote.notUseful,
          onTap: own ? null : () => unawaited(_vote(IncidentVote.notUseful)),
        ),
        if (own)
          Text(
            tr('La teva incidència'),
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: AppTheme.textSecondaryOf(context),
            ),
          ),
      ],
    );
  }
}

class _VoteChip extends StatelessWidget {
  const _VoteChip({
    required this.label,
    required this.count,
    required this.icon,
    required this.selectedIcon,
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final int count;
  final IconData icon;
  final IconData selectedIcon;
  final Color color;
  final bool selected;

  /// Null si no es pot votar (incidència pròpia): es veu, però apagat.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = AppTheme.readableOf(context, this.color);
    final foreground = selected
        ? color
        : AppTheme.textSecondaryOf(context)
              .withValues(alpha: enabled ? 1 : 0.6);

    return Semantics(
      button: enabled,
      selected: selected,
      label: '$label, $count',
      excludeSemantics: true,
      child: Material(
        color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? color
                : AppTheme.textSecondaryOf(context).withValues(alpha: 0.35),
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: 16,
                  color: foreground,
                ),
                const SizedBox(width: 4),
                Text(
                  '$label · $count',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: foreground,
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
