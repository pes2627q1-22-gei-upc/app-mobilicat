import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Tria una foto de la galeria, reduïda perquè ocupi poc en desar-la.
Future<Uint8List?> pickProfilePicture() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 80,
  );
  if (file == null) return null;
  return await file.readAsBytes();
}

/// El que l'usuari ha triat per a la foto de perfil: una foto nova o
/// eliminar l'actual.
@immutable
class PictureChoice {
  const PictureChoice.picked(Uint8List this.picture) : remove = false;
  const PictureChoice.remove() : picture = null, remove = true;

  /// La foto nova; null si es vol eliminar.
  final Uint8List? picture;
  final bool remove;
}

/// Deixa triar «Triar de la galeria» o «Eliminar la foto» i, si cal, obre la
/// galeria. Retorna null si l'usuari ho deixa estar o la galeria no dona cap
/// foto. [pickPicture] es pot substituir als tests.
Future<PictureChoice?> choosePicture(
  BuildContext context, {
  required bool hasPicture,
  Future<Uint8List?> Function() pickPicture = pickProfilePicture,
}) async {
  final messenger = ScaffoldMessenger.of(context);

  final remove = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppTheme.isDark(context) ? AppTheme.darkSurface : null,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('Triar de la galeria')),
            onTap: () => Navigator.pop(sheetContext, false),
          ),
          if (hasPicture)
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: AppTheme.errorOf(sheetContext),
              ),
              title: Text(
                tr('Eliminar la foto'),
                style: TextStyle(color: AppTheme.errorOf(sheetContext)),
              ),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
        ],
      ),
    ),
  );

  if (remove == null) return null;
  if (remove) return const PictureChoice.remove();

  try {
    final picture = await pickPicture();
    return picture == null ? null : PictureChoice.picked(picture);
  } on Exception catch (error) {
    debugPrint('No s’ha pogut obrir la galeria: $error');
    messenger.showSnackBar(
      SnackBar(content: Text(tr('No s’ha pogut obrir la galeria.'))),
    );
    return null;
  }
}
