import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Botó per fer el trajecte al revés. Sense [onPressed] surt desactivat.
class SwapEndsButton extends StatelessWidget {
  const SwapEndsButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr('Intercanvia origen i destí'),
      onPressed: onPressed,
      color: AppTheme.primaryOf(context),
      icon: const Icon(Icons.swap_vert),
    );
  }
}
