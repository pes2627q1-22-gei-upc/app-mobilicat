import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:flutter/material.dart';

/// Demana a l'usuari que iniciï sessió per fer una acció.
///
/// Mostra un diàleg amb [title] i, si accepta, obre la pantalla d'inici de
/// sessió. Retorna si l'usuari hi ha anat; qui crida ha de comprovar després
/// si la sessió s'ha iniciat de debò.
Future<bool> askToSignIn(BuildContext context, {required String title}) async {
  final wantsSignIn = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Cancel·la')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Inicia sessió')),
        ),
      ],
    ),
  );
  if (wantsSignIn != true || !context.mounted) return false;

  await Navigator.push<bool>(
    context,
    MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
  );
  return true;
}
