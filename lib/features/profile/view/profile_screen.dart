import 'dart:async';

import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/view/register_screen.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.viewModel});

  /// Es pot injectar als tests; si no, la pantalla en crea un.
  final ProfileViewModel? viewModel;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileViewModel _viewModel =
      widget.viewModel ?? ProfileViewModel();

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_showNotice);
    unawaited(_viewModel.load());
  }

  @override
  void dispose() {
    _viewModel.removeListener(_showNotice);
    if (widget.viewModel == null) _viewModel.dispose();
    super.dispose();
  }

  void _showNotice() {
    final notice = _viewModel.takeNotice();
    if (notice == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
  }

  /// Obre la pantalla d'inici de sessió o de registre i recarrega el perfil.
  Future<void> _openAuthScreen(Widget screen) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => screen),
    );
    if (result == true && mounted) await _viewModel.load();
  }

  Future<void> _editProfile(UserProfile profile) async {
    final updated = await Navigator.push<UserProfile>(
      context,
      MaterialPageRoute<UserProfile>(
        builder: (context) => EditProfileScreen(profile: profile),
      ),
    );
    if (updated == null || !mounted) return;

    await _viewModel.saveProfile(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Perfil actualitzat.')));
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tancar sessió'),
        content: const Text('Segur que vols tancar la sessió?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel·lar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: const Text('Tancar sessió'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _viewModel.logout();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Perfil',
          style: TextStyle(
            color: AppTheme.primaryDark,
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
                    'No s’han pogut carregar les dades del perfil.',
                onRetry: _viewModel.load,
                onLogout: _confirmLogout,
              );
            case ProfileStatus.loggedIn:
              final profile = _viewModel.profile!;
              return _LoggedInView(
                profile: profile,
                isLoggingOut: _viewModel.isLoggingOut,
                onEdit: () => _editProfile(profile),
                onLogout: _confirmLogout,
              );
          }
        },
      ),
    );
  }
}

/// Perfil de l'usuari identificat.
class _LoggedInView extends StatelessWidget {
  const _LoggedInView({
    required this.profile,
    required this.isLoggingOut,
    required this.onEdit,
    required this.onLogout,
  });

  final UserProfile profile;
  final bool isLoggingOut;
  final VoidCallback onEdit;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final bio = profile.bio;
    final birthday = profile.birthday;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        // Capçalera: foto, nom i compte.
        Center(
          child: ProfileAvatar(
            initials: profile.initials,
            picture: profile.picture,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          profile.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryDark,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '@${profile.nickname}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 20),

        // Bio i data de naixement.
        _InfoCard(
          children: [
            _InfoRow(
              icon: Icons.notes_rounded,
              label: 'Bio',
              value: bio == null || bio.isEmpty ? null : bio,
              placeholder: 'Encara no has escrit res sobre tu.',
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.cake_outlined,
              label: 'Data de naixement',
              value: birthday == null ? null : formatBirthday(birthday),
              placeholder: 'Sense indicar',
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.mail_outline,
              label: 'Correu electrònic',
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
            label: const Text(
              'Editar perfil',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primaryDark,
              side: const BorderSide(color: AppTheme.primaryDark, width: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),

        // Configuració.
        _InfoCard(
          children: [
            ListTile(
              leading: const Icon(
                Icons.tune_rounded,
                color: AppTheme.primaryDark,
              ),
              title: const Text(
                'Preferències',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right),
              // Encara no hi ha pantalla de preferències.
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Les preferències arribaran aviat.'),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 32),

        // Tancar sessió.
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
            label: const Text(
              'Tancar sessió',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Material (i no un Container amb color) perquè l'efecte de tocar de les
    // files (ListTile) es vegi.
    return Material(
      color: AppTheme.backgroundLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.borderLight),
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
          Icon(icon, size: 22, color: AppTheme.primaryMedium),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text ?? placeholder,
                  style: TextStyle(
                    fontSize: 15,
                    color: text == null
                        ? AppTheme.textMuted
                        : AppTheme.textPrimary,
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

/// Hi ha sessió però el perfil no s'ha pogut carregar (p. ex. sense xarxa).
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
            const Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: AppTheme.textMuted,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Tornar-hi')),
            TextButton(
              onPressed: onLogout,
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              child: const Text('Tancar sessió'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Usuari no identificat: botons per iniciar sessió o crear un compte.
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
              color: AppTheme.primaryDark.withAlpha(100),
            ),
            const SizedBox(height: 16),
            Text(
              'Perfil de MobiliCat',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryDark.withAlpha(150),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Inicia sessió o crea un compte per accedir '
              'a totes les funcionalitats.',
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondary.withAlpha(180),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),

            // Botó d'iniciar sessió.
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryDark,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onLogin,
                child: const Text(
                  'Iniciar sessió',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Botó de registrar-se.
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppTheme.primaryDark, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onRegister,
                child: const Text(
                  'Crear un compte',
                  style: TextStyle(
                    color: AppTheme.primaryDark,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Divider(color: Colors.grey.shade300)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'o bé',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                    ),
                  ),
                  Expanded(child: Divider(color: Colors.grey.shade300)),
                ],
              ),
              const SizedBox(height: 16),
              GoogleSignInButton(
                isLoading: _isLoading,
                onPressed: _handleGoogleAuth,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
