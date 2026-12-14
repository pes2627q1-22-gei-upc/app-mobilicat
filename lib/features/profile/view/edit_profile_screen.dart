import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/validators/account_validators.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/widgets/profile_avatar.dart';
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

/// Data de naixement a l'idioma de l'app: "12 de març de 2003" (o "3
/// d'abril de 1999"), "12 de marzo de 2003" o "12 March 2003".
String formatBirthday(DateTime date) {
  const months = {
    'ca': [
      'gener',
      'febrer',
      'març',
      'abril',
      'maig',
      'juny',
      'juliol',
      'agost',
      'setembre',
      'octubre',
      'novembre',
      'desembre',
    ],
    'es': [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ],
    'en': [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ],
  };
  final language = AppLanguage.code;
  final month = (months[language] ?? months['ca']!)[date.month - 1];
  switch (language) {
    case 'es':
      return '${date.day} de $month de ${date.year}';
    case 'en':
      return '${date.day} $month ${date.year}';
    default:
      final startsWithVowel = 'aeiouàèéíòóú'.contains(month[0]);
      return '${date.day} ${startsWithVowel ? "d'" : 'de '}$month '
          'de ${date.year}';
  }
}

/// Desa el perfil editat: null si s'ha desat, o l'error per mostrar-lo.
typedef SaveProfile = Future<ProfileUpdateException?> Function(
  UserProfile updated,
);

/// Pantalla per editar el perfil: la foto, el nom, la bio, la data de
/// naixement, el nom d'usuari i el correu.
///
/// En desar crida [onSave] i, si va bé, es tanca amb `Navigator.pop(true)`.
/// Si falla, es queda oberta amb l'error al camp corresponent.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    required this.profile,
    required this.onSave,
    super.key,
    this.pickPicture = pickProfilePicture,
  });

  final UserProfile profile;
  final SaveProfile onSave;

  /// Es pot substituir als tests per no obrir la galeria.
  final Future<Uint8List?> Function() pickPicture;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const int maxNameLength = 50;
  static const int maxBioLength = 160;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController = TextEditingController(
    text: widget.profile.name,
  );
  late final TextEditingController _bioController = TextEditingController(
    text: widget.profile.bio ?? '',
  );
  late final TextEditingController _nicknameController = TextEditingController(
    text: widget.profile.nickname,
  );
  late final TextEditingController _emailController = TextEditingController(
    text: widget.profile.email,
  );
  late DateTime? _birthday = widget.profile.birthday;
  late Uint8List? _picture = widget.profile.picture;

  bool _saving = false;

  /// Errors del backend (p. ex. nickname en ús) fins que es torna a escriure.
  String? _nicknameError;
  String? _emailError;

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _nicknameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String get _initials =>
      widget.profile.copyWith(name: _nameController.text).initials;

  Future<void> _changePicture() async {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final remove = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : null,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Triar de la galeria')),
              onTap: () => Navigator.pop(sheetContext, false),
            ),
            if (_picture != null)
              ListTile(
                leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
                title: Text(
                  tr('Eliminar la foto'),
                  style: TextStyle(color: Colors.red.shade700),
                ),
                onTap: () => Navigator.pop(sheetContext, true),
              ),
          ],
        ),
      ),
    );

    if (remove == null || !mounted) return;
    if (remove) {
      setState(() => _picture = null);
      return;
    }

    try {
      final picture = await widget.pickPicture();
      if (picture != null && mounted) setState(() => _picture = picture);
    } on Exception catch (error) {
      debugPrint('No s’ha pogut obrir la galeria: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('No s’ha pogut obrir la galeria.'))),
      );
    }
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 20),
      firstDate: DateTime(1900),
      lastDate: now,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: tr('Data de naixement'),
      cancelText: tr('Cancel·lar'),
      confirmText: tr('Acceptar'),
    );
    if (picked != null && mounted) setState(() => _birthday = picked);
  }

  Future<void> _save() async {
    // Un error del backend en un camp es queda fins que s'hi torna a
    // escriure: amb el mateix valor, tornaria a fallar.
    if (_saving || !_formKey.currentState!.validate()) return;

    final bio = _bioController.text.trim();
    final updated = widget.profile.copyWith(
      nickname: _nicknameController.text.trim(),
      // El backend el desa en minúscules.
      email: _emailController.text.trim().toLowerCase(),
      name: _nameController.text.trim(),
      bio: bio,
      clearBio: bio.isEmpty,
      birthday: _birthday,
      clearBirthday: _birthday == null,
      picture: _picture,
      clearPicture: _picture == null,
    );

    setState(() => _saving = true);
    final error = await widget.onSave(updated);
    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      Navigator.pop(context, true);
      return;
    }

    switch (error.field) {
      case ProfileField.nickname:
        setState(() => _nicknameError = error.message);
      case ProfileField.email:
        setState(() => _emailError = error.message);
      case null:
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final birthday = _birthday;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(
          tr('Editar perfil'),
          style: TextStyle(
            color: isDarkMode ? Colors.white : AppTheme.primaryDark,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _save,
              child: Text(
                tr('Desar'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDarkMode ? Colors.white70 : AppTheme.primaryDark,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              Center(
                child: ProfileAvatar(
                  initials: _initials,
                  picture: _picture,
                  size: 104,
                  onTap: _changePicture,
                ),
              ),
              const SizedBox(height: 28),
              TextFormField(
                controller: _nameController,
                maxLength: maxNameLength,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: tr('Nom'),
                  prefixIcon: const Icon(Icons.person_outline),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? tr('El nom no pot estar buit.')
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _bioController,
                maxLength: maxBioLength,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tr('Bio'),
                  hintText: tr('Explica una mica sobre tu'),
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickBirthday,
                borderRadius: BorderRadius.circular(4),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: tr('Data de naixement'),
                    prefixIcon: const Icon(Icons.cake_outlined),
                    border: const OutlineInputBorder(),
                    suffixIcon: birthday == null
                        ? null
                        : IconButton(
                            tooltip: tr('Esborrar la data'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _birthday = null),
                          ),
                  ),
                  child: Text(
                    birthday == null
                        ? tr('Sense indicar')
                        : formatBirthday(birthday),
                    style: TextStyle(
                      fontSize: 16,
                      color: birthday == null
                          ? AppTheme.textMutedOf(context)
                          : (isDarkMode
                                ? Colors.white
                                : AppTheme.textPrimaryOf(context)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              TextFormField(
                controller: _nicknameController,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Nom d’usuari'),
                  helperText: tr(
                    'De 3 a 30 caràcters (lletres, números, punts o _)',
                  ),
                  prefixIcon: const Icon(Icons.alternate_email),
                  border: const OutlineInputBorder(),
                ),
                forceErrorText: _nicknameError,
                onChanged: (_) {
                  if (_nicknameError != null) {
                    setState(() => _nicknameError = null);
                  }
                },
                validator: validateNickname,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Correu electrònic'),
                  prefixIcon: const Icon(Icons.mail_outline),
                  border: const OutlineInputBorder(),
                ),
                forceErrorText: _emailError,
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
                validator: validateEmail,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
