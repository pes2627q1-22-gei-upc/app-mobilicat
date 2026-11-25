import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/widgets/google_web_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    required this.onPressed,
    required this.isLoading,
    this.label,
    super.key,
  });

  /// Només al mòbil. A la web hi surt el botó de Google, amb el seu text, i
  /// el compte arriba per `GoogleAuth.webAccounts`.
  final VoidCallback? onPressed;
  final bool isLoading;

  /// Per defecte, «Continua amb Google» a l'idioma de l'app.
  final String? label;

  @override
  Widget build(BuildContext context) {
    // A la web, només el botó de Google dona l'ID token que demana l'API.
    // Mentre carrega, el botó propi desactivat (el de Google no es desactiva).
    if (kIsWeb && !isLoading) {
      return const GoogleWebButton();
    }

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppTheme.primaryDark,
          side: BorderSide(color: Colors.grey.shade300, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        onPressed: isLoading ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/images/google-logo.jpg', height: 22, width: 22),
            const SizedBox(width: 12),
            Text(
              label ?? tr('Continua amb Google'),
              style: const TextStyle(
                color: AppTheme.primaryDark,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
