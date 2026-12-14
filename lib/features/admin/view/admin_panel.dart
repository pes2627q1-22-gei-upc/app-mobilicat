import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/view/admin_appeals_page.dart';
import 'package:app_mobilicat/features/admin/view/admin_incidents_page.dart';
import 'package:app_mobilicat/features/admin/view/admin_reports_page.dart';
import 'package:app_mobilicat/features/admin/view/admin_users_page.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_shell.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:flutter/material.dart';

/// Les seccions del panell, en l'ordre del menú.
enum _Section { summary, reports, users, appeals, incidents }

/// El panell, un cop comprovat l'accés (#287): el menú amb les seccions i
/// quantes coses hi ha pendents a cada una.
class AdminPanel extends StatefulWidget {
  const AdminPanel({
    required this.api,
    required this.userName,
    required this.onExit,
    super.key,
  });

  final AdminApiService api;
  final String userName;
  final VoidCallback onExit;

  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> {
  _Section _section = _Section.summary;
  AdminSummary? _summary;

  /// Des del resum, la secció d'usuaris s'obre només amb els bloquejats.
  bool _onlyBlocked = false;
  String? _summaryError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSummary());
  }

  Future<void> _loadSummary() async {
    try {
      final summary = await widget.api.fetchSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _summaryError = null;
      });
    } on AdminException catch (error) {
      if (!mounted) return;
      setState(() => _summaryError = error.message);
    }
  }

  void _refreshSummary() => unawaited(_loadSummary());

  void _open(_Section section, {bool onlyBlocked = false}) {
    setState(() {
      _section = section;
      _onlyBlocked = onlyBlocked;
    });
    _refreshSummary();
  }

  AdminDestination _destination(_Section section) => switch (section) {
    _Section.summary => AdminDestination(
      label: tr('Resum'),
      icon: Icons.dashboard_outlined,
      page: _SummaryPage(
        summary: _summary,
        error: _summaryError,
        onRefresh: _refreshSummary,
        onOpen: _open,
        onOpenBlocked: () => _open(_Section.users, onlyBlocked: true),
      ),
    ),
    _Section.reports => AdminDestination(
      label: tr('Denúncies'),
      icon: Icons.flag_outlined,
      pending: _summary?.pendingReports ?? 0,
      page: AdminReportsPage(api: widget.api, onChanged: _refreshSummary),
    ),
    _Section.users => AdminDestination(
      label: tr('Usuaris'),
      icon: Icons.people_outline_rounded,
      page: AdminUsersPage(
        api: widget.api,
        onChanged: _refreshSummary,
        onlyBlocked: _onlyBlocked,
      ),
    ),
    _Section.appeals => AdminDestination(
      label: tr('Sol·licituds'),
      icon: Icons.mark_email_unread_outlined,
      pending: _summary?.pendingAppeals ?? 0,
      page: AdminAppealsPage(api: widget.api, onChanged: _refreshSummary),
    ),
    _Section.incidents => AdminDestination(
      label: tr('Incidències'),
      icon: Icons.warning_amber_rounded,
      page: AdminIncidentsPage(api: widget.api, onChanged: _refreshSummary),
    ),
  };

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      userName: widget.userName,
      onExit: widget.onExit,
      selectedIndex: _section.index,
      onSelected: (index) => _open(_Section.values[index]),
      destinations: [
        for (final section in _Section.values) _destination(section),
      ],
    );
  }
}

/// Primera pantalla: què hi ha pendent. Cada xifra obre la seva secció.
class _SummaryPage extends StatelessWidget {
  const _SummaryPage({
    required this.summary,
    required this.error,
    required this.onRefresh,
    required this.onOpen,
    required this.onOpenBlocked,
  });

  final AdminSummary? summary;
  final String? error;
  final VoidCallback onRefresh;
  final ValueChanged<_Section> onOpen;
  final VoidCallback onOpenBlocked;

  @override
  Widget build(BuildContext context) {
    final data = summary;
    final Widget content;
    if (error != null) {
      content = AdminMessage(
        icon: Icons.cloud_off_rounded,
        text: error!,
        actions: [
          FilledButton(
            onPressed: onRefresh,
            child: Text(tr('Torna-ho a provar')),
          ),
        ],
      );
    } else if (data == null) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      content = GridView(
        padding: const EdgeInsets.only(bottom: 20),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 340,
          // Hi cap el nom en dues línies, també amb la lletra gran.
          mainAxisExtent: 44 + MediaQuery.textScalerOf(context).scale(76),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        children: [
          AdminStatCard(
            icon: Icons.flag_outlined,
            label: tr('Denúncies pendents'),
            value: data.pendingReports,
            needsAttention: data.pendingReports > 0,
            onTap: () => onOpen(_Section.reports),
          ),
          AdminStatCard(
            icon: Icons.mark_email_unread_outlined,
            label: tr('Sol·licituds pendents'),
            value: data.pendingAppeals,
            needsAttention: data.pendingAppeals > 0,
            onTap: () => onOpen(_Section.appeals),
          ),
          AdminStatCard(
            icon: Icons.block_rounded,
            label: tr('Comptes bloquejats'),
            value: data.blockedUsers,
            onTap: onOpenBlocked,
          ),
          AdminStatCard(
            icon: Icons.warning_amber_rounded,
            label: tr('Incidències actives'),
            value: data.activeIncidents,
            onTap: () => onOpen(_Section.incidents),
          ),
        ],
      );
    }
    return AdminPageLayout(
      title: tr('Resum'),
      onRefresh: onRefresh,
      child: content,
    );
  }
}
