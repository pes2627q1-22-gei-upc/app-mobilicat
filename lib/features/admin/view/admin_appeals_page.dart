import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/view/admin_users_page.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_list_viewmodel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_dialogs.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:flutter/material.dart';

/// Sol·licituds de desbloqueig (#289): el que escriu un usuari bloquejat per
/// recórrer el bloqueig. Acceptar-ne una desbloqueja el compte.
class AdminAppealsPage extends StatefulWidget {
  const AdminAppealsPage({
    required this.api,
    required this.onChanged,
    super.key,
  });

  final AdminApiService api;

  /// S'ha canviat alguna cosa: cal actualitzar el resum.
  final VoidCallback onChanged;

  @override
  State<AdminAppealsPage> createState() => _AdminAppealsPageState();
}

class _AdminAppealsPageState extends State<AdminAppealsPage> {
  AppealStatus _status = AppealStatus.pending;
  late final _list = AdminListViewModel<AdminAppeal>(_loader());

  AdminPageLoader<AdminAppeal> _loader() {
    final status = _status;
    return (page) => widget.api.fetchAppeals(status: status, page: page);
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

  void _filter(AppealStatus status) {
    setState(() => _status = status);
    unawaited(_list.reset(_loader()));
  }

  Future<void> _resolve(AdminAppeal appeal, {required bool accept}) async {
    final resolution = await showAppealDialog(
      context,
      name: '@${appeal.user.nickname}',
      accept: accept,
    );
    if (resolution == null || !mounted) return;
    final changed = await runAdminAction(
      context,
      () => widget.api.resolveAppeal(
        appeal.appealId,
        accept: accept,
        resolution: resolution,
      ),
      done: accept ? tr('Compte desbloquejat.') : tr('Sol·licitud rebutjada.'),
    );
    if (!changed || !mounted) return;
    widget.onChanged();
    await _list.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageLayout(
      title: tr('Sol·licituds de desbloqueig'),
      onRefresh: () => unawaited(_list.refresh()),
      filters: AdminFilter<AppealStatus>(
        options: {
          AppealStatus.pending: tr('Pendents'),
          AppealStatus.accepted: tr('Acceptades'),
          AppealStatus.rejected: tr('Rebutjades'),
        },
        selected: _status,
        onChanged: _filter,
      ),
      child: AdminListView<AdminAppeal>(
        viewModel: _list,
        emptyIcon: Icons.mark_email_read_outlined,
        emptyText: _status == AppealStatus.pending
            ? tr('No hi ha cap sol·licitud pendent.')
            : tr('No hi ha cap sol·licitud amb aquest estat.'),
        itemBuilder: (context, appeal) => _AppealCard(
          appeal: appeal,
          actions: appeal.status != AppealStatus.pending
              ? const []
              : [
                  FilledButton.icon(
                    onPressed: () => unawaited(_resolve(appeal, accept: true)),
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: Text(tr('Accepta')),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AdminTone.danger.of(context),
                    ),
                    onPressed: () => unawaited(_resolve(appeal, accept: false)),
                    child: Text(tr('Rebutja')),
                  ),
                ],
        ),
      ),
    );
  }
}

class _AppealCard extends StatelessWidget {
  const _AppealCard({required this.appeal, required this.actions});

  final AdminAppeal appeal;

  /// Buit si ja s'ha respost.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(
      fontSize: 13,
      color: AppTheme.textSecondaryOf(context),
    );
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${appeal.user.name} (@${appeal.user.nickname})',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            appeal.status == AppealStatus.pending
                ? describeRestriction(appeal.restriction)
                : tr('Motiu: {0}', [appeal.restriction.reason ?? '—']),
            style: secondary,
          ),
          const SizedBox(height: 10),
          SelectableText(
            appeal.message,
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Enviada el {0}', [formatAdminDate(appeal.createdAt)]),
            style: secondary,
          ),
          if (appeal.resolution case final resolution?) ...[
            const SizedBox(height: 6),
            Text(tr('Resposta: {0}', [resolution]), style: secondary),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
