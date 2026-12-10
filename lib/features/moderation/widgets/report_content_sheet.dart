import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/widgets/sign_in_prompt.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:flutter/material.dart';

/// Com ha acabat la fitxa de denúncia.
enum _ReportOutcome { sent, alreadyReported, blocked }

/// Flux per denunciar un missatge del xat o una incidència (#277, #281).
///
/// 1. Cal haver iniciat sessió; si no, es demana.
/// 2. Amb el compte bloquejat no es pot denunciar: es mostra l'avís.
/// 3. Fitxa amb el motiu i un comentari opcional.
/// 4. En enviar-la, el contingut s'amaga per a aquest usuari i surt un avís.
///
/// Qui crida ha de comprovar abans que el contingut no és de l'usuari.
Future<void> startContentReport(
  BuildContext context, {
  required ReportTargetType type,
  required String targetId,
  String? preview,
  ModerationStore? store,
}) async {
  final moderation = store ?? ModerationStore.instance;

  if (!moderation.isSignedIn) {
    final wentToSignIn = await askToSignIn(
      context,
      title: tr('Inicia sessió per denunciar contingut'),
    );
    if (!wentToSignIn || !context.mounted || !moderation.isSignedIn) return;
  }

  if (moderation.isBlocked) {
    await showBlockedDialog(context, store: moderation);
    return;
  }

  if (!context.mounted) return;
  final outcome = await showModalBottomSheet<_ReportOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => ReportContentSheet(
      type: type,
      targetId: targetId,
      preview: preview,
      store: moderation,
    ),
  );
  if (outcome == null || !context.mounted) return;

  if (outcome == _ReportOutcome.blocked) {
    await showBlockedDialog(context, store: moderation);
    return;
  }

  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          outcome == _ReportOutcome.sent
              ? tr('Gràcies per la denúncia. La revisarem.')
              : tr('Ja havies denunciat aquest contingut.'),
        ),
      ),
    );
}

/// Fitxa «Denunciar»: motiu i comentari opcional.
class ReportContentSheet extends StatefulWidget {
  const ReportContentSheet({
    required this.type,
    required this.targetId,
    required this.store,
    this.preview,
    super.key,
  });

  static Key reasonKey(ReportReason reason) =>
      Key('report-reason-${reason.apiValue}');
  static const commentKey = Key('report-comment');
  static const sendKey = Key('report-send');

  final ReportTargetType type;
  final String targetId;
  final ModerationStore store;

  /// Text del contingut, per recordar què es denuncia.
  final String? preview;

  @override
  State<ReportContentSheet> createState() => _ReportContentSheetState();
}

class _ReportContentSheetState extends State<ReportContentSheet> {
  final _comment = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await widget.store.report(
        ContentReport(
          targetType: widget.type,
          targetId: widget.targetId,
          reason: reason,
          comment: _comment.text,
        ),
      );
      navigator.pop(_ReportOutcome.sent);
    } on ModerationException catch (error) {
      switch (error.kind) {
        case ModerationErrorKind.alreadyReported:
          navigator.pop(_ReportOutcome.alreadyReported);
        case ModerationErrorKind.accountBlocked:
          navigator.pop(_ReportOutcome.blocked);
        case ModerationErrorKind.sessionExpired ||
            ModerationErrorKind.ownContent ||
            ModerationErrorKind.alreadyAppealed ||
            ModerationErrorKind.notFound ||
            ModerationErrorKind.notAvailable ||
            ModerationErrorKind.invalidRequest ||
            ModerationErrorKind.server ||
            ModerationErrorKind.connection:
          if (mounted) {
            setState(() {
              _error = error.message;
              _sending = false;
            });
          }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.type) {
      ReportTargetType.chatMessage => tr('Denunciar missatge'),
      ReportTargetType.incident => tr('Denunciar incidència'),
    };
    final preview = widget.preview?.trim() ?? '';
    final secondary = AppTheme.textSecondaryOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryOf(context),
                ),
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: secondary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: secondary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                tr('Per què el denuncies?'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              RadioGroup<ReportReason>(
                groupValue: _reason,
                onChanged: (value) => setState(() => _reason = value),
                child: Column(
                  children: [
                    for (final reason in ReportReason.values)
                      RadioListTile<ReportReason>(
                        key: ReportContentSheet.reasonKey(reason),
                        value: reason,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        secondary: Icon(reason.icon),
                        title: Text(reason.label),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: ReportContentSheet.commentKey,
                controller: _comment,
                maxLines: 3,
                maxLength: ContentReport.maxCommentLength,
                decoration: InputDecoration(
                  labelText: tr('Comentari (opcional)'),
                  hintText: tr('Explica què passa, si cal.'),
                  border: const OutlineInputBorder(),
                ),
              ),
              Text(
                tr(
                  'Un administrador revisarà la denúncia. Mentrestant, aquest '
                  'contingut no et sortirà.',
                ),
                style: TextStyle(fontSize: 12, color: secondary),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  key: ReportContentSheet.sendKey,
                  onPressed: _reason == null || _sending
                      ? null
                      : () => unawaited(_send()),
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.flag_outlined),
                  label: Text(tr('Envia la denúncia')),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
