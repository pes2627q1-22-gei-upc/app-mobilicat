import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_list_viewmodel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_dialogs.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter/material.dart';

/// Gestió de denúncies (#288): cada contingut denunciat surt una vegada, amb
/// totes les seves denúncies, i es decideixen totes alhora.
class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({
    required this.api,
    required this.onChanged,
    super.key,
  });

  final AdminApiService api;

  /// S'ha canviat alguna cosa: cal actualitzar el resum.
  final VoidCallback onChanged;

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  AdminReportStatus _status = AdminReportStatus.pending;
  late final _list = AdminListViewModel<AdminReportedContent>(_loader());

  AdminPageLoader<AdminReportedContent> _loader() {
    final status = _status;
    return (page) => widget.api.fetchReports(status: status, page: page);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_list.refresh());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _filter(AdminReportStatus status) {
    setState(() => _status = status);
    unawaited(_list.reset(_loader()));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final changed = await runAdminAction(context, action, done: done);
    if (!changed || !mounted) return;
    widget.onChanged();
    await _list.refresh();
  }

  Future<void> _dismiss(AdminReportedContent content) => _run(
    () => widget.api.resolveReports(content, remove: false),
    tr('Denúncia descartada.'),
  );

  Future<void> _accept(AdminReportedContent content) async {
    if (content.exists) {
      final isIncident = content.type == ReportTargetType.incident;
      final confirmed = await confirmAdminAction(
        context,
        title: isIncident
            ? tr('Vols esborrar aquesta incidència?')
            : tr('Vols esborrar aquest missatge?'),
        text: tr('Ningú més el veurà a l’app. No es pot desfer.'),
        action: tr('Esborra'),
      );
      if (!confirmed) return;
    }
    await _run(
      () => widget.api.resolveReports(content, remove: true),
      content.exists ? tr('Contingut esborrat.') : tr('Denúncia acceptada.'),
    );
  }

  /// Confirmar-la descarta les denúncies d'informació falsa; marcar-la com a
  /// falsa les accepta totes.
  Future<void> _validate(
    AdminReportedContent content, {
    required bool isTrue,
  }) => _run(
    () => widget.api.validateIncident(content.targetId, isTrue: isTrue),
    isTrue
        ? tr('Incidència confirmada.')
        : tr('Marcada com a falsa: ja no surt a l’app.'),
  );

  Future<void> _blockAuthor(AdminUserRef author) async {
    final block = await showBlockUserDialog(
      context,
      name: '@${author.nickname}',
    );
    if (block == null) return;
    await _run(
      () => widget.api.blockUser(
        author.userId,
        reason: block.reason,
        until: block.until,
      ),
      tr('Compte bloquejat.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageLayout(
      title: tr('Denúncies'),
      onRefresh: () => unawaited(_list.refresh()),
      filters: AdminFilter<AdminReportStatus>(
        options: {
          AdminReportStatus.pending: tr('Pendents'),
          AdminReportStatus.resolved: tr('Acceptades'),
          AdminReportStatus.dismissed: tr('Descartades'),
        },
        selected: _status,
        onChanged: _filter,
      ),
      child: AdminListView<AdminReportedContent>(
        viewModel: _list,
        emptyIcon: Icons.check_circle_outline_rounded,
        emptyText: _status == AdminReportStatus.pending
            ? tr('No hi ha cap denúncia pendent.')
            : tr('No hi ha cap denúncia amb aquest estat.'),
        itemBuilder: (context, content) => _ReportedContentCard(
          content: content,
          actions: _status != AdminReportStatus.pending
              ? const []
              : [
                  if (content.type == ReportTargetType.incident &&
                      content.exists) ...[
                    OutlinedButton.icon(
                      onPressed: () =>
                          unawaited(_validate(content, isTrue: true)),
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: Text(tr('Confirma la incidència')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          unawaited(_validate(content, isTrue: false)),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: Text(tr('Marca-la com a falsa')),
                    ),
                  ],
                  OutlinedButton.icon(
                    onPressed: () => unawaited(_dismiss(content)),
                    icon: const Icon(Icons.done_rounded, size: 18),
                    label: Text(tr('Descarta la denúncia')),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AdminTone.danger.of(context),
                    ),
                    onPressed: () => unawaited(_accept(content)),
                    icon: Icon(
                      content.exists
                          ? Icons.delete_outline_rounded
                          : Icons.gavel_rounded,
                      size: 18,
                    ),
                    label: Text(
                      content.exists
                          ? tr('Esborra el contingut')
                          : tr('Accepta la denúncia'),
                    ),
                  ),
                  // Un administrador no es pot bloquejar.
                  if (content.author case final author?
                      when !author.isAdmin && !author.isBlocked)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AdminTone.danger.of(context),
                      ),
                      onPressed: () => unawaited(_blockAuthor(author)),
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: Text(tr('Bloqueja l’autor')),
                    ),
                ],
        ),
      ),
    );
  }
}

class _ReportedContentCard extends StatelessWidget {
  const _ReportedContentCard({required this.content, required this.actions});

  final AdminReportedContent content;

  /// Buit si ja s'ha decidit.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final author = content.author;
    final resolvedAt = content.resolvedAt;
    final secondary = TextStyle(
      fontSize: 13,
      color: AppTheme.textSecondaryOf(context),
    );
    final comments = [
      for (final report in content.reports)
        if (report.comment case final comment?)
          (
            reporter: switch (report.reporter) {
              null => tr('Usuari eliminat'),
              final nickname => '@$nickname',
            },
            text: comment,
          ),
    ];

    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              AdminChip(
                label: content.type.label,
                icon: content.type == ReportTargetType.incident
                    ? Icons.warning_amber_rounded
                    : Icons.chat_bubble_outline_rounded,
              ),
              if (content.line case final line?)
                AdminChip(
                  label: tr('Línia {0}', [line]),
                  icon: Icons.route_rounded,
                ),
              for (final MapEntry(key: reason, value: count) in content.reasons)
                AdminChip(
                  label: count == 1 ? reason.label : '${reason.label} · $count',
                  icon: reason.icon,
                  tone: AdminTone.warning,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SelectableText(
            content.content,
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                [
                  if (author == null)
                    tr('Usuari eliminat')
                  else
                    '${author.name} (@${author.nickname})',
                  if (content.reports.firstOrNull case final latest?)
                    tr('Denunciat el {0}', [formatAdminDate(latest.createdAt)]),
                ].join(' · '),
                style: secondary,
              ),
              if (author != null && author.isBlocked)
                AdminChip(
                  label: tr('Bloquejat'),
                  icon: Icons.block_rounded,
                  tone: AdminTone.danger,
                ),
            ],
          ),
          for (final comment in comments) ...[
            const SizedBox(height: 8),
            Text(
              '${comment.reporter}: «${comment.text}»',
              style: secondary.copyWith(fontStyle: FontStyle.italic),
            ),
          ],
          if (resolvedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              tr('Decidit per {0} el {1}', [
                if (content.resolvedBy case final admin?)
                  '@$admin'
                else
                  tr('Usuari eliminat'),
                formatAdminDate(resolvedAt),
              ]),
              style: secondary,
            ),
          ],
          if (actions.isNotEmpty) ...[
            if (!content.exists) ...[
              const SizedBox(height: 8),
              Text(
                tr('Ja no és a l’app: només queda decidir la denúncia.'),
                style: secondary,
              ),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
