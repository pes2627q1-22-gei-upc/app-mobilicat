import 'dart:async';

import 'package:app_mobilicat/core/l10n/app_strings.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/auth/view/register_screen.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/viewmodel/profile_viewmodel.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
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

  Future<void> _editProfile(UserProfile profile, String lang) async {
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
        .showSnackBar(SnackBar(content: Text(AppStrings.get(lang, 'updated'))));
  }

  Future<void> _confirmLogout(String lang) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.get(lang, 'logout_title')),
        content: Text(AppStrings.get(lang, 'logout_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(AppStrings.get(lang, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: Text(AppStrings.get(lang, 'logout')),
          ),
        ],
      ),
    );
    if (confirmed == true) await _viewModel.logout();
  }

  @override
  Widget build(BuildContext context) {
    // Escoltem tant el ViewModel del perfil com el de configuració (per canvis d'idioma/tema globals)
    return ListenableBuilder(
      listenable: Listenable.merge([_viewModel, SettingsViewModel.instance]),
      builder: (context, _) {
        final lang = SettingsViewModel.instance.settings.languageCode;
        final isDarkMode = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            title: Text(
              AppStrings.get(lang, 'profile'),
              style: TextStyle(
                color: isDarkMode ? Colors.white : AppTheme.primaryDark,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
            centerTitle: false,
          ),
          body: Builder(
            builder: (context) {
              switch (_viewModel.status) {
                case ProfileStatus.loading:
                  return const Center(child: CircularProgressIndicator());
                case ProfileStatus.loggedOut:
                  return _LoggedOutView(
                    lang: lang,
                    isDarkMode: isDarkMode,
                    onLogin: () => _openAuthScreen(const LoginScreen()),
                    onRegister: () => _openAuthScreen(const RegisterScreen()),
                  );
                case ProfileStatus.error:
                  return _ErrorView(
                    lang: lang,
                    message:
                        _viewModel.errorMessage ??
                        AppStrings.get(lang, 'error_load'),
                    onRetry: _viewModel.load,
                    onLogout: () => _confirmLogout(lang),
                  );
                case ProfileStatus.loggedIn:
                  final profile = _viewModel.profile!;
                  return _LoggedInView(
                    profile: profile,
                    lang: lang,
                    isLoggingOut: _viewModel.isLoggingOut,
                    onEdit: () => _editProfile(profile, lang),
                    onLogout: () => _confirmLogout(lang),
                  );
              }
            },
          ),
        );
      },
    );
  }
}

/// Perfil de l'usuari identificat.
class _LoggedInView extends StatelessWidget {
  const _LoggedInView({
    required this.profile,
    required this.lang,
    required this.isLoggingOut,
    required this.onEdit,
    required this.onLogout,
  });

  final UserProfile profile;
  final String lang;
  final bool isLoggingOut;
  final VoidCallback onEdit;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final bio = profile.bio;
    final birthday = profile.birthday;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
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
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : AppTheme.primaryDark,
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

        _InfoCard(
          children: [
            _InfoRow(
              icon: Icons.notes_rounded,
              label: AppStrings.get(lang, 'bio'),
              value: bio == null || bio.isEmpty ? null : bio,
              placeholder: AppStrings.get(lang, 'no_bio'),
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.cake_outlined,
              label: AppStrings.get(lang, 'birthday'),
              value: birthday == null ? null : formatBirthday(birthday),
              placeholder: AppStrings.get(lang, 'no_birthday'),
            ),
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.mail_outline,
              label: AppStrings.get(lang, 'email'),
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
              AppStrings.get(lang, 'edit_profile'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isDarkMode ? Colors.white : AppTheme.primaryDark,
              side: BorderSide(
                color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
                width: 2,
              ),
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
                Icons.tune_rounded,
                color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
              ),
              title: Text(
                AppStrings.get(lang, 'preferences'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => const SettingsScreen(),
                  ),
                );
              },
            ),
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
              AppStrings.get(lang, 'logout'),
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
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: isDarkMode ? const Color(0xFF1E1E1E) : AppTheme.backgroundLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDarkMode ? Colors.white24 : AppTheme.borderLight,
        ),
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
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 22,
            color: isDarkMode ? Colors.white70 : AppTheme.primaryMedium,
          ),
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
                        : (isDarkMode ? Colors.white : AppTheme.textPrimary),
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
    required this.lang,
    required this.message,
    required this.onRetry,
    required this.onLogout,
  });

  final String lang;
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
            FilledButton(
              onPressed: onRetry,
              child: Text(AppStrings.get(lang, 'retry')),
            ),
            TextButton(
              onPressed: onLogout,
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              child: Text(AppStrings.get(lang, 'logout')),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoggedOutView extends StatelessWidget {
  const _LoggedOutView({
    required this.lang,
    required this.isDarkMode,
    required this.onLogin,
    required this.onRegister,
  });

  final String lang;
  final bool isDarkMode;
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
              color: (isDarkMode ? Colors.white : AppTheme.primaryDark)
                  .withAlpha(100),
            ),
            const SizedBox(height: 16),
            Text(
              AppStrings.get(lang, 'logged_out_title'),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: (isDarkMode ? Colors.white : AppTheme.primaryDark)
                    .withAlpha(150),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.get(lang, 'logged_out_sub'),
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondary.withAlpha(180),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDarkMode
                      ? Colors.grey.shade800
                      : AppTheme.primaryDark,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onLogin,
                child: Text(
                  AppStrings.get(lang, 'login'),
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
                    color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
                    width: 2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                onPressed: onRegister,
                child: Text(
                  AppStrings.get(lang, 'register'),
                  style: TextStyle(
                    color: isDarkMode ? Colors.white : AppTheme.primaryDark,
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
