import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Peces del disseny del panell d'administració (#286), comunes a totes les
/// seves pantalles.

/// Amplada màxima del contingut: en un monitor gran, les línies de text no
/// es fan massa llargues.
const double adminContentMaxWidth = 1040;

/// To d'una etiqueta o d'una acció. Cada to té un color per a cada mode, amb
/// prou contrast sobre les targetes.
enum AdminTone {
  neutral(AppTheme.primaryMedium, AppTheme.darkAccent),
  danger(Color(0xFFB3261E), Color(0xFFF2B8B5)),
  warning(Color(0xFF8A5300), Color(0xFFF5C26B)),
  success(Color(0xFF1B6E3C), Color(0xFF8FD6A8));

  AdminTone(this._light, this._dark);

  final Color _light;
  final Color _dark;

  Color of(BuildContext context) => AppTheme.isDark(context) ? _dark : _light;
}

/// Data i hora curtes: `12/12/2026 10:35`.
String formatAdminDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} '
      '${two(date.hour)}:${two(date.minute)}';
}

/// Etiqueta petita amb icona: un estat, un rol, un motiu.
class AdminChip extends StatelessWidget {
  const AdminChip({
    required this.label,
    this.icon,
    this.tone = AdminTone.neutral,
    super.key,
  });

  final String label;
  final IconData? icon;
  final AdminTone tone;

  @override
  Widget build(BuildContext context) {
    final color = tone.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Targeta d'un element d'una llista del panell.
class AdminCard extends StatelessWidget {
  const AdminCard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: child,
    );
  }
}

/// Xifra del resum. Es ressalta si hi ha feina pendent, i en tocar-la s'obre
/// la seva secció.
class AdminStatCard extends StatelessWidget {
  const AdminStatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.needsAttention = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final int value;
  final VoidCallback? onTap;

  /// Hi ha alguna cosa per decidir.
  final bool needsAttention;

  @override
  Widget build(BuildContext context) {
    final accent = needsAttention
        ? AdminTone.warning.of(context)
        : AppTheme.primaryOf(context);
    return Material(
      color: AppTheme.surfaceOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: needsAttention ? accent : AppTheme.borderOf(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, size: 28, color: accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$value',
                      style: TextStyle(
                        fontSize: 28,
                        height: 1.1,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Missatge centrat: llista buida, sense accés, error...
class AdminMessage extends StatelessWidget {
  const AdminMessage({
    required this.icon,
    required this.text,
    this.title,
    this.actions = const [],
    super.key,
  });

  final IconData icon;
  final String? title;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppTheme.textMutedOf(context)),
              const SizedBox(height: 14),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondaryOf(context)),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Estructura d'una pantalla del panell: títol, filtres i contingut.
class AdminPageLayout extends StatelessWidget {
  const AdminPageLayout({
    required this.title,
    required this.child,
    this.filters,
    this.onRefresh,
    super.key,
  });

  final String title;
  final Widget? filters;
  final VoidCallback? onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: adminContentMaxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimaryOf(context),
                      ),
                    ),
                  ),
                  if (onRefresh != null)
                    IconButton(
                      tooltip: tr('Actualitza'),
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
              if (filters != null) ...[const SizedBox(height: 12), filters!],
              const SizedBox(height: 16),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Canvi de pàgina d'una llista. No ocupa res si tot cap en una.
class AdminPager extends StatelessWidget {
  const AdminPager({
    required this.page,
    required this.pageCount,
    required this.onChanged,
    super.key,
  });

  final int page;
  final int pageCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    if (pageCount <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: tr('Pàgina anterior'),
            onPressed: page > 1 ? () => onChanged(page - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text(
            tr('Pàgina {0} de {1}', [page, pageCount]),
            style: TextStyle(color: AppTheme.textSecondaryOf(context)),
          ),
          IconButton(
            tooltip: tr('Pàgina següent'),
            onPressed: page < pageCount ? () => onChanged(page + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Demana confirmació abans d'una acció que no es pot desfer.
Future<bool> confirmAdminAction(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Cancel·la')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Avís curt a baix de la pantalla.
void showAdminNotice(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
