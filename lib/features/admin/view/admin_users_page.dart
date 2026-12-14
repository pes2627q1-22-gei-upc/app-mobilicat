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

/// Gestió d'usuaris (#289): cercar comptes, bloquejar-los i desbloquejar-los.
class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({
    required this.api,
    required this.onChanged,
    this.onlyBlocked = false,
    super.key,
  });

  final AdminApiService api;

  /// S'ha canviat alguna cosa: cal actualitzar el resum.
  final VoidCallback onChanged;

  /// Si s'obre amb el filtre de bloquejats posat.
  final bool onlyBlocked;

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  late bool _onlyBlocked = widget.onlyBlocked;
  String _search = '';
  late final _list = AdminListViewModel<AdminUser>(_loader());

  AdminPageLoader<AdminUser> _loader() {
    final (search, onlyBlocked) = (_search, _onlyBlocked);
    return (page) => widget.api.fetchUsers(
      search: search,
      onlyBlocked: onlyBlocked,
      page: page,
    );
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

  void _filter({String? search, bool? onlyBlocked}) {
    setState(() {
      _search = search ?? _search;
      _onlyBlocked = onlyBlocked ?? _onlyBlocked;
    });
    unawaited(_list.reset(_loader()));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final changed = await runAdminAction(context, action, done: done);
    if (!changed || !mounted) return;
    widget.onChanged();
    await _list.refresh();
  }

  Future<void> _block(AdminUser user) async {
    final block = await showBlockUserDialog(context, name: '@${user.nickname}');
    if (block == null) return;
    await _run(
      () => widget.api.blockUser(
        user.userId,
        reason: block.reason,
        until: block.until,
      ),
      tr('Compte bloquejat.'),
    );
  }

  Future<void> _unblock(AdminUser user) => _run(
    () => widget.api.unblockUser(user.userId),
    tr('Compte desbloquejat.'),
  );

  @override
  Widget build(BuildContext context) {
    return AdminPageLayout(
      title: tr('Usuaris'),
      onRefresh: () => unawaited(_list.refresh()),
      filters: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AdminSearchField(
            hint: tr('Cerca per nom, usuari o correu'),
            onChanged: (search) => _filter(search: search),
          ),
          FilterChip(
            label: Text(tr('Només bloquejats')),
            selected: _onlyBlocked,
            onSelected: (selected) => _filter(onlyBlocked: selected),
          ),
        ],
      ),
      child: AdminListView<AdminUser>(
        viewModel: _list,
        emptyIcon: Icons.person_search_outlined,
        emptyText: tr('No hi ha cap compte amb aquests filtres.'),
        itemBuilder: (context, user) => _UserCard(
          user: user,
          onBlock: () => unawaited(_block(user)),
          onUnblock: () => unawaited(_unblock(user)),
        ),
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.onBlock,
    required this.onUnblock,
  });

  final AdminUser user;
  final VoidCallback onBlock;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final restriction = user.restriction;
    final secondary = TextStyle(
      fontSize: 13,
      color: AppTheme.textSecondaryOf(context),
    );
    return AdminCard(
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      user.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                    if (user.isAdmin)
                      AdminChip(
                        label: tr('Administrador'),
                        icon: Icons.admin_panel_settings_outlined,
                      ),
                    if (user.isBlocked)
                      AdminChip(
                        label: tr('Bloquejat'),
                        icon: Icons.block_rounded,
                        tone: AdminTone.danger,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('@${user.nickname} · ${user.email}', style: secondary),
                if (restriction != null) ...[
                  const SizedBox(height: 4),
                  Text(describeRestriction(restriction), style: secondary),
                ],
                if (user.removedContents > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    tr('Denúncies acceptades contra el compte: {0}', [
                      user.removedContents,
                    ]),
                    style: secondary,
                  ),
                ],
              ],
            ),
          ),
          if (user.isBlocked)
            OutlinedButton.icon(
              onPressed: onUnblock,
              icon: const Icon(Icons.lock_open_rounded, size: 18),
              label: Text(tr('Desbloqueja')),
            )
          // Un administrador no es pot bloquejar.
          else if (!user.isAdmin)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AdminTone.danger.of(context),
              ),
              onPressed: onBlock,
              icon: const Icon(Icons.block_rounded, size: 18),
              label: Text(tr('Bloqueja')),
            ),
        ],
      ),
    );
  }
}

/// Fins quan dura un bloqueig i per què.
String describeRestriction(AccountRestriction restriction) {
  final until = restriction.blockedUntil;
  return [
    if (until == null)
      tr('Bloquejat sense data de fi')
    else
      tr('Bloquejat fins al {0}', [formatAdminDate(until)]),
    if (restriction.reason case final reason?) tr('Motiu: {0}', [reason]),
  ].join(' · ');
}
