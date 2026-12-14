import 'package:app_mobilicat/core/l10n/l10n.dart';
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final settings = _viewModel.settings;
        final colorScheme = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            title: Text(
              tr('Configuració i accessibilitat'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ),
          body: _viewModel.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      tr('Preferències generals'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Interruptor de Notificacions
                    SwitchListTile(
                      title: Text(tr('Notificacions push')),
                      subtitle: Text(tr('Rep avisos de línies i incidències')),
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
                                    ? tr('Notificacions activades')
                                    : tr('Notificacions desactivades'),
                              ),
                            ),
                          );
                      },
                    ),
                    const Divider(),

                    // Interruptor de Recomanacions de trajectes
                    SwitchListTile(
                      title: Text(tr('Recomanacions de trajectes')),
                      subtitle: Text(
                        tr(
                          'Suggeriments a la pantalla principal segons els '
                          'trajectes que fas sovint.',
                        ),
                      ),
                      secondary: Icon(
                        Icons.lightbulb_outline,
                        color: colorScheme.primary,
                      ),
                      value: settings.recommendationsEnabled,
                      onChanged: (value) async {
                        await _viewModel.updateRecommendations(
                          recommendationsEnabled: value,
                        );
                      },
                    ),
                    const Divider(),

                    // Interruptor de Mode Fosc / Clar
                    SwitchListTile(
                      title: Text(tr('Mode fosc')),
                      subtitle: Text(
                        tr('Canvia l’aparença visual de l’aplicació'),
                      ),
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
                      tr('Idioma / Language'),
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
                      title: Text(tr('Idioma de l’aplicació')),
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
