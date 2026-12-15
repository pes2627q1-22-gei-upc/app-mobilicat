import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Foto de perfil rodona, o les inicials si l'usuari no n'ha triat cap.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.initials,
    super.key,
    this.picture,
    this.size = 96,
    this.onTap,
    this.busy = false,
  });

  /// Clau del progrés que es mostra amb [busy].
  static const Key progressKey = Key('profile-avatar-progress');

  final String initials;
  final Uint8List? picture;
  final double size;

  /// Si no és null, es mostra una icona de càmera per canviar la foto.
  final VoidCallback? onTap;

  /// Mostra una rodona de progrés sobre la foto (p. ex. mentre es desa) i
  /// ignora els tocs.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final image = picture;

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.primaryDark,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: AppTheme.softShadow,
        image: image == null
            ? null
            : DecorationImage(image: MemoryImage(image), fit: BoxFit.cover),
      ),
      alignment: Alignment.center,
      child: image == null
          ? Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.36,
                fontWeight: FontWeight.bold,
              ),
            )
          : null,
    );

    // El progrés va sobre un vel fosc perquè es vegi amb qualsevol foto.
    final shown = busy
        ? Stack(
            alignment: Alignment.center,
            children: [
              avatar,
              Container(
                key: progressKey,
                width: size,
                height: size,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black45,
                ),
                alignment: Alignment.center,
                child: SizedBox(
                  width: size * 0.36,
                  height: size * 0.36,
                  child: const CircularProgressIndicator(
                    strokeWidth: 3,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          )
        : avatar;

    if (onTap == null) return shown;

    return Semantics(
      button: true,
      label: tr('Canviar la foto de perfil'),
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            shown,
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppTheme.navBarAmber,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  size: 18,
                  color: AppTheme.navBarContent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
