import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/profile/model/public_user_profile.dart';
import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:app_mobilicat/features/profile/services/public_profile_api_service.dart';
import 'package:app_mobilicat/features/profile/view/edit_profile_screen.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
import 'package:app_mobilicat/features/profile/widgets/reputation_levels_sheet.dart';
import 'package:flutter/material.dart';

/// Perfil d'un altre usuari: foto, nom, nom d'usuari, nivell de reputació,
/// bio i data de naixement. Només es mira: no hi ha cap opció.
class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({
    required this.userId,
    super.key,
    this.name,
    this.api,
  });

  final String userId;

  /// El nom que ja se sap (p. ex. del xat), per al títol mentre carrega.
  final String? name;
  final PublicProfileApiService? api;

  /// Obre el perfil de [userId].
  static Future<void> open(
    BuildContext context, {
    required String userId,
    String? name,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicProfileScreen(userId: userId, name: name),
      ),
    );
  }

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  late final PublicProfileApiService _api =
      widget.api ?? PublicProfileApiService();
  PublicUserProfile? _profile;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    if (widget.api == null) _api.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final profile = await _api.fetch(widget.userId);
      if (mounted) setState(() => _profile = profile);
    } on PublicProfileException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final error = _error;
    return Scaffold(
      backgroundColor: AppTheme.backgroundOf(context),
      appBar: AppBar(title: Text(profile?.name ?? widget.name ?? '')),
      body: SafeArea(
        child: profile != null
            ? _ProfileView(profile: profile)
            : error != null
            ? _ErrorView(message: error, onRetry: _load)
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView({required this.profile});

  final PublicUserProfile profile;

  @override
  Widget build(BuildContext context) {
    final reputation = profile.reputation;
    final birthday = profile.birthday;
    final secondary = AppTheme.textSecondaryOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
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
            color: AppTheme.primaryOf(context),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '@${profile.nickname}',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: secondary),
        ),
        const SizedBox(height: 20),
        if (reputation != null) ...[
          _LevelCard(reputation: reputation),
          const SizedBox(height: 16),
        ],
        Material(
          color: AppTheme.backgroundOf(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.borderOf(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _InfoRow(
                icon: Icons.notes_rounded,
                label: tr('Bio'),
                value: profile.bio,
              ),
              const Divider(height: 1),
              _InfoRow(
                icon: Icons.cake_outlined,
                label: tr('Data de naixement'),
                value: birthday == null ? null : formatBirthday(birthday),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Nivell de col·laborador i punts.
class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.reputation});

  final UserReputation reputation;

  @override
  Widget build(BuildContext context) {
    final level = reputation.level;
    final secondary = AppTheme.textSecondaryOf(context);
    return Card(
      key: const Key('public_profile_level'),
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: AppTheme.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: secondary.withValues(alpha: 0.2)),
      ),
      child: InkWell(
        onTap: () => showReputationLevels(context, reputation, own: false),
        child: Semantics(
          button: true,
          hint: tr('Veure els nivells de reputació'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: level.color.withValues(alpha: 0.15),
                  child: Icon(level.icon, color: level.colorOf(context)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Reputació'),
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                      Text(
                        level.label,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: level.colorOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  tr('{0} punts', [reputation.points]),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryOf(context),
                  ),
                ),
                Icon(Icons.chevron_right, color: secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, this.value});

  final IconData icon;
  final String label;
  final String? value;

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
                  text ?? tr('Sense indicar'),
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
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: Text(tr('Torna-ho a provar')),
            ),
          ],
        ),
      ),
    );
  }
}
