import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/admin_route.dart';
import 'package:app_mobilicat/features/auth/view/change_password_screen.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/view/register_screen.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_picture_chooser.dart';
import 'package:app_mobilicat/features/profile/widgets/reputation_card.dart';
import 'package:app_mobilicat/features/routes/view/favourites_screen.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.viewModel,
    this.visible = true,
    this.pickPicture = pickProfilePicture,
  });

  final ProfileViewModel? viewModel;

  /// Es pot substituir als tests per no obrir la galeria.
  final Future<Uint8List?> Function() pickPicture;

  /// Si és la pestanya oberta. En tornar-hi, les dades s'actualitzen: la
  /// pantalla no es destrueix en canviar de pestanya.
  final bool visible;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileViewModel _viewModel =
      widget.viewModel ?? ProfileViewModel();

  /// S'està triant la foto (full obert o galeria): no se n'obre cap altre.
  bool _choosingPicture = false;

  /// La foto nova es desa: es mostra el progrés sobre la foto.
  bool _savingPicture = false;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_showNotice);
    unawaited(_viewModel.load());
    unawaited(ModerationStore.instance.refresh());
  }

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) unawaited(_refresh());
  }

  Future<void> _refresh() =>
      Future.wait([_viewModel.refresh(), ModerationStore.instance.refresh()]);

  @override
  void dispose() {
    _viewModel.removeListener(_showNotice);
    if (widget.viewModel == null) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  void _showNotice() {
    final notice = _viewModel.takeNotice();
    if (notice == null || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
  }

  Future<void> _handleExportData() async {
    // Sense await: showDialog no acaba fins que es tanca el diàleg, i la
    // petició no s'arribaria a fer mai.
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ),
    );

    try {
      final data = await _viewModel.exportData();

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pop();

      if (data == null) return;

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Dades exportades')),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Text(
                const JsonEncoder.withIndent('  ').convert(data),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Tancar')),
            ),
          ],
        ),
      );
    } on Object catch (e) {
      {
        if (!mounted) return;

        Navigator.of(context, rootNavigator: true).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Error en exportar les dades: {0}', [e]))),
        );
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Eliminar compte')),
        content: Text(
          tr(
            'Aquesta acció és irreversible. Totes les teves dades, perfil i '
            'historial s’esborraran permanentment.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Cancel·lar')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              tr('Sí, eliminar'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _viewModel.deleteAccount();
    }
  }

  Future<void> _openAuthScreen(Widget screen) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => screen),
    );

    if (result == true && mounted) {
      await _viewModel.load();
    }
  }

  Future<void> _editProfile(UserProfile profile) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (context) =>
            EditProfileScreen(profile: profile, onSave: _viewModel.saveProfile),
      ),
    );

    if (saved != true || !mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('Perfil actualitzat.'))));
  }

  /// Tocar la foto: tria una foto nova (o l'elimina) i la desa a l'acte.
  Future<void> _changePicture() async {
    if (_choosingPicture || _savingPicture || _viewModel.isSaving) return;
    _choosingPicture = true;
    final PictureChoice? choice;
    try {
      choice = await choosePicture(
        context,
        hasPicture: _viewModel.profile?.picture != null,
        pickPicture: widget.pickPicture,
      );
    } finally {
      _choosingPicture = false;
    }
    // El perfil d'ara, no el d'abans de triar: pot haver canviat.
    final current = _viewModel.profile;
    if (choice == null || !mounted || current == null) return;

    setState(() => _savingPicture = true);
    final error = await _viewModel.saveProfile(
      current.copyWith(picture: choice.picture, clearPicture: choice.remove),
    );
    if (!mounted) return;
    setState(() => _savingPicture = false);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error?.message ?? tr('Foto de perfil actualitzada.')),
        ),
      );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Tancar sessió')),
        content: Text(tr('Segur que vols tancar la sessió?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('Cancel·lar')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.errorOf(context),
            ),
            child: Text(tr('Tancar sessió')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _viewModel.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.screenOf(context),
        elevation: 0,
        title: Text(
          tr('Perfil'),
          style: TextStyle(
            color: AppTheme.primaryOf(context),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        centerTitle: false,
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          switch (_viewModel.status) {
            case ProfileStatus.loading:
              return const Center(child: CircularProgressIndicator());

            case ProfileStatus.loggedOut:
              return _LoggedOutView(
                onLogin: () => _openAuthScreen(const LoginScreen()),
                onRegister: () => _openAuthScreen(const RegisterScreen()),
              );

            case ProfileStatus.error:
              return _ErrorView(
                message:
                    _viewModel.errorMessage ??
                    tr('No s’han pogut carregar les dades del perfil.'),
                onRetry: _viewModel.load,
                onLogout: _confirmLogout,
              );

            case ProfileStatus.loggedIn:
              final profile = _viewModel.profile!;

              return RefreshIndicator(
                onRefresh: _refresh,
                child: _LoggedInView(
                  profile: profile,
                  isLoggingOut: _viewModel.isLoggingOut,
                  savingPicture: _savingPicture,
                  onChangePicture: _changePicture,
                  onEdit: () => _editProfile(profile),
                  onLogout: _confirmLogout,
                  onExportData: _handleExportData,
                  onDeleteAccount: _confirmDeleteAccount,
                ),
              );
          }
        },
      ),
    );
  }
}

class _LoggedInView extends StatelessWidget {
  const _LoggedInView({
    required this.profile,
    required this.isLoggingOut,
    required this.savingPicture,
    required this.onChangePicture,
    required this.onEdit,
    required this.onLogout,
    required this.onExportData,
    required this.onDeleteAccount,
  });

  final UserProfile profile;
  final bool isLoggingOut;
  final bool savingPicture;
  final VoidCallback onChangePicture;
  final VoidCallback onEdit;
  final VoidCallback onLogout;
  final VoidCallback onExportData;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final bio = profile.bio;
    final birthday = profile.birthday;
    final reputation = profile.reputation;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        Center(
          child: ProfileAvatar(
            initials: profile.initials,
            picture: profile.picture,
            busy: savingPicture,
            onTap: onChangePicture,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          profile.name,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryOf(context),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '@${profile.nickname}',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            color: AppTheme.textSecondaryOf(context),
          ),
        ),
        const SizedBox(height: 20),
        const BlockedCard(),
        if (reputation != null) ...[
          ReputationCard(reputation: reputation),
          const SizedBox(height: 16),
        ],

        _InfoCard(
          children: [
            _InfoRow(
              icon: Icons.notes_rounded,
              label: tr('Bio'),
              value: bio == null || bio.isEmpty ? null : bio,
              placeholder: tr('Encara no has escrit res sobre tu.'),
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.cake_outlined,
              label: tr('Data de naixement'),
              value: birthday == null ? null : formatBirthday(birthday),
              placeholder: tr('Sense indicar'),
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.mail_outline,
              label: tr('Correu electrònic'),
              value: profile.email,
            ),
          ],
        ),
        const SizedBox(height: 16),

        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
            label: Text(
              tr('Editar perfil'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primaryOf(context),
              side: BorderSide(color: AppTheme.primaryOf(context), width: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),

        _InfoCard(
          children: [
            ListTile(
              leading: Icon(
                Icons.bookmark_rounded,
                color: AppTheme.primaryOf(context),
              ),
              title: Text(
                tr('Parades i línies desades'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const FavouritesScreen(),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.tune_rounded,
                color: AppTheme.primaryOf(context),
              ),
              title: Text(
                tr('Preferències'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right),
              // Mode fosc, notificacions i idioma.
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const SettingsScreen(),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.lock_outline_rounded,
                color: AppTheme.primaryOf(context),
              ),
              title: Text(
                tr('Canviar la contrasenya'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (context) =>
                      ChangePasswordScreen(email: profile.email),
                ),
              ),
            ),
            if (profile.isAdmin && adminPanelAvailable) ...[
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.admin_panel_settings_outlined,
                  color: AppTheme.primaryOf(context),
                ),
                title: Text(
                  tr('Panell d’administració'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed<void>(context, adminPath),
              ),
            ],
          ],
        ),
        const SizedBox(height: 32),

        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: isLoggingOut ? null : onLogout,
            icon: isLoggingOut
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.logout_rounded),
            label: Text(
              tr('Tancar sessió'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        _InfoCard(
          children: [
            ListTile(
              leading: Icon(
                Icons.download_rounded,
                color: AppTheme.primaryOf(context),
              ),
              title: Text(
                tr('Descarregar les meves dades'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(tr('Obtingues una còpia del teu perfil en JSON')),
              trailing: const Icon(Icons.chevron_right),
              onTap: onExportData,
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.delete_forever_rounded,
                color: AppTheme.errorOf(context),
              ),
              title: Text(
                tr('Eliminar compte'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.errorOf(context),
                ),
              ),
              subtitle: Text(tr('Esborra permanentment el teu compte')),
              trailing: Icon(
                Icons.chevron_right,
                color: AppTheme.errorOf(context),
              ),
              onTap: onDeleteAccount,
            ),
          ],
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.backgroundOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    this.value,
    this.placeholder = '',
  });

  final IconData icon;
  final String label;
  final String? value;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final text = value;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 22,
            color: AppTheme.navyOf(context, AppTheme.primaryMedium),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text ?? placeholder,
                  style: TextStyle(
                    fontSize: 15,
                    color: text == null
                        ? AppTheme.textMutedOf(context)
                        : AppTheme.textPrimaryOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.onRetry,
    required this.onLogout,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: AppTheme.textMutedOf(context),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondaryOf(context)),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: Text(tr('Tornar-hi'))),
            TextButton(
              onPressed: onLogout,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.errorOf(context),
              ),
              child: Text(tr('Tancar sessió')),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoggedOutView extends StatelessWidget {
  const _LoggedOutView({required this.onLogin, required this.onRegister});

  final VoidCallback onLogin;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_circle_outlined,
              size: 64,
              color: AppTheme.primaryOf(context).withAlpha(100),
            ),
            const SizedBox(height: 16),
            Text(
              tr('Perfil de MobiliCat'),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryOf(context).withAlpha(150),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Inicia sessió o crea un compte per accedir a totes les '
                'funcionalitats.',
              ),
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondaryOf(context).withAlpha(180),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onLogin,
                child: Text(
                  tr('Iniciar sessió'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: AppTheme.primaryOf(context),
                    width: 2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onRegister,
                child: Text(
                  tr('Crear un compte'),
                  style: TextStyle(
                    color: AppTheme.primaryOf(context),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
