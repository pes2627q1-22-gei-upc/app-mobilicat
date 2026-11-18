import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.viewModel});

  final SettingsViewModel? viewModel;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsViewModel _viewModel =
      widget.viewModel ?? SettingsViewModel.instance;

  @override
  void dispose() {
    // Només fem dispose si és un ViewModel injectat per a un test,
    // mai de la instància global de l'app.
    if (widget.viewModel != null) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  /// Diccionari ràpid d'i18n per a la pantalla de configuració
  String _tr(String lang, String key) {
    const texts = {
      'ca': {
        'title': 'Configuració i accessibilitat',
        'general': 'Preferències generals',
        'notif_title': 'Notificacions push',
        'notif_sub': 'Rep avisos de línies i incidències',
        'notif_on': 'Notificacions activades',
        'notif_off': 'Notificacions desactivades',
        'dark_title': 'Mode fosc',
        'dark_sub': 'Canvia l’aparença visual de l’aplicació',
        'lang_section': 'Idioma / Language',
        'lang_title': 'Idioma de l’aplicació',
      },
      'es': {
        'title': 'Configuración y accesibilidad',
        'general': 'Preferencias generales',
        'notif_title': 'Notificaciones push',
        'notif_sub': 'Recibe avisos de líneas e incidencias',
        'notif_on': 'Notificaciones activadas',
        'notif_off': 'Notificaciones desactivadas',
        'dark_title': 'Modo oscuro',
        'dark_sub': 'Cambia la apariencia visual de la aplicación',
        'lang_section': 'Idioma / Language',
        'lang_title': 'Idioma de la aplicación',
      },
      'en': {
        'title': 'Settings & Accessibility',
        'general': 'General preferences',
        'notif_title': 'Push notifications',
        'notif_sub': 'Receive line alerts and service disruptions',
        'notif_on': 'Notifications enabled',
        'notif_off': 'Notifications disabled',
        'dark_title': 'Dark mode',
        'dark_sub': 'Switch the visual appearance of the app',
        'lang_section': 'Language',
        'lang_title': 'App language',
      },
    };
    return texts[lang]?[key] ?? texts['ca']![key]!;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final settings = _viewModel.settings;
        final lang = settings.languageCode;
        final colorScheme = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            title: Text(
              _tr(lang, 'title'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ),
          body: _viewModel.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      _tr(lang, 'general'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Interruptor de Notificacions
                    SwitchListTile(
                      title: Text(_tr(lang, 'notif_title')),
                      subtitle: Text(_tr(lang, 'notif_sub')),
                      secondary: Icon(
                        settings.notificationsEnabled
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        color: colorScheme.primary,
                      ),
                      value: settings.notificationsEnabled,
                      onChanged: (value) async {
                        await _viewModel.updateNotifications(
                          notificationsEnabled: value,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              duration: const Duration(seconds: 1),
                              content: Text(
                                value
                                    ? _tr(lang, 'notif_on')
                                    : _tr(lang, 'notif_off'),
                              ),
                            ),
                          );
                      },
                    ),
                    const Divider(),

                    // Interruptor de Mode Fosc / Clar
                    SwitchListTile(
                      title: Text(_tr(lang, 'dark_title')),
                      subtitle: Text(_tr(lang, 'dark_sub')),
                      secondary: Icon(
                        settings.isDarkMode
                            ? Icons.dark_mode
                            : Icons.light_mode_outlined,
                        color: colorScheme.primary,
                      ),
                      value: settings.isDarkMode,
                      onChanged: (value) async {
                        await _viewModel.updateDarkMode(isDarkMode: value);
                      },
                    ),
                    const Divider(),

                    const SizedBox(height: 24),
                    Text(
                      _tr(lang, 'lang_section'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Selector d'idioma (Català, Castellano, English)
                    ListTile(
                      leading: Icon(
                        Icons.language_rounded,
                        color: colorScheme.primary,
                      ),
                      title: Text(_tr(lang, 'lang_title')),
                      trailing: DropdownButton<String>(
                        value: settings.languageCode,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(value: 'ca', child: Text('Català')),
                          DropdownMenuItem(
                            value: 'es',
                            child: Text('Castellano'),
                          ),
                          DropdownMenuItem(value: 'en', child: Text('English')),
                        ],
                        onChanged: (code) async {
                          if (code != null) {
                            await _viewModel.updateLanguage(code);
                          }
                        },
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
