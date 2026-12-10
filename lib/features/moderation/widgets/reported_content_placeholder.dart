import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Ocupa el lloc d'un contingut que l'usuari ha denunciat: no el veu, però
/// el pot tornar a mostrar.
class ReportedContentPlaceholder extends StatelessWidget {
  const ReportedContentPlaceholder({required this.onShow, super.key});

  static const showKey = Key('reported-content-show');

  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.textSecondaryOf(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: secondary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flag_outlined, size: 16, color: secondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              tr('Has denunciat aquest contingut'),
              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: secondary,
              ),
            ),
          ),
          TextButton(
            key: showKey,
            onPressed: onShow,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(tr('Mostra')),
          ),
        ],
      ),
    );
  }
}
