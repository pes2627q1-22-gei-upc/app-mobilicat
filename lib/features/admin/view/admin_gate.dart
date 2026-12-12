import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/view/admin_panel.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_access_viewmodel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:flutter/material.dart';

/// Entrada del panell d'administració, a la ruta `/admin` (#287).
///
/// Només mostra el panell si el backend diu que el compte és administrador;
/// si no, demana iniciar sessió o explica que no hi té accés.
class AdminGate extends StatefulWidget {
  const AdminGate({this.api, this.session, super.key});

  /// Per als tests; per defecte, els de l'app.
  final AdminApiService? api;
  final SessionService? session;

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  late final AdminApiService _api =
      widget.api ?? AdminApiService(session: widget.session);
  late final AdminAccessViewModel _access = AdminAccessViewModel(
    api: _api,
    session: widget.session,
  );

  @override
  void dispose() {
    _access.dispose();
    if (widget.api == null) _api.dispose();
    super.dispose();
  }

  /// Torna a l'app: a la pantalla d'abans o, si s'ha entrat escrivint
  /// l'adreça, a la principal.
  void _exit() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed<void, void>('/');
    }
  }

  Future<void> _signIn() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
    );
  }

  /// Tanca la sessió d'un compte sense accés per entrar amb un altre.
  Future<void> _switchAccount() async {
    await (widget.session ?? SessionService.instance).signOut();
    if (mounted) await _signIn();
  }

  @override
  Widget build(BuildContext context) {
    return Title(
      title: tr('Administració de MobiliCat'),
      color: AppTheme.primaryDark,
      child: ListenableBuilder(
        listenable: _access,
        builder: (context, _) {
          if (_access.access == AdminAccess.granted) {
            return AdminPanel(
              api: _api,
              userName: _access.userName,
              onExit: _exit,
            );
          }
          return Scaffold(
            backgroundColor: AppTheme.screenOf(context),
            body: SafeArea(child: _message()),
          );
        },
      ),
    );
  }

  Widget _message() {
    final exit = TextButton(onPressed: _exit, child: Text(tr('Torna a l’app')));
    switch (_access.access) {
      case AdminAccess.checking || AdminAccess.granted:
        return const Center(child: CircularProgressIndicator());
      case AdminAccess.signedOut:
        return AdminMessage(
          icon: Icons.admin_panel_settings_outlined,
          title: tr('Panell d’administració'),
          text: tr('Inicia sessió amb un compte d’administrador.'),
          actions: [
            FilledButton(
              onPressed: () => unawaited(_signIn()),
              child: Text(tr('Inicia sessió')),
            ),
            exit,
          ],
        );
      case AdminAccess.denied:
        return AdminMessage(
          icon: Icons.lock_outline_rounded,
          title: tr('No hi tens accés'),
          text: tr('El compte de {0} no és d’administrador.', [
            _access.userName,
          ]),
          actions: [
            FilledButton(onPressed: _exit, child: Text(tr('Torna a l’app'))),
            TextButton(
              onPressed: () => unawaited(_switchAccount()),
              child: Text(tr('Entra amb un altre compte')),
            ),
          ],
        );
      case AdminAccess.failed:
        return AdminMessage(
          icon: Icons.cloud_off_rounded,
          text: _access.errorMessage ?? '',
          actions: [
            FilledButton(
              onPressed: () => unawaited(_access.check()),
              child: Text(tr('Torna-ho a provar')),
            ),
            exit,
          ],
        );
    }
  }
}
