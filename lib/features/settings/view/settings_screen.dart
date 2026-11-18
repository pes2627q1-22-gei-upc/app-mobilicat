import 'package:app_mobilicat/core/theme/app_theme.dart';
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
      widget.viewModel ?? SettingsViewModel();

  @override
  void dispose() {
    if (widget.viewModel == null) _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.primaryDark),
        title: const Text(
          'Configuració i accessibilitat',
          style: TextStyle(
            color: AppTheme.primaryDark,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          if (_viewModel.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final settings = _viewModel.settings;

          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Preferències generals',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),

              // Notificacions
              SwitchListTile(
                title: const Text('Notificacions push'),
                subtitle: const Text('Rep avisos de línies i incidències'),
                secondary: const Icon(
                  Icons.notifications_outlined,
                  color: AppTheme.primaryDark,
                ),
                value: settings.notificationsEnabled,
                onChanged: (value) =>
                    _viewModel.updateNotifications(value: true),
              ),
              const Divider(),

              // Tema fosc / clar
              SwitchListTile(
                title: const Text('Mode fosc'),
                subtitle: const Text('Canvia l’aparença visual de l’aplicació'),
                secondary: const Icon(
                  Icons.dark_mode_outlined,
                  color: AppTheme.primaryDark,
                ),
                value: settings.isDarkMode,
                onChanged: (value) => _viewModel.updateDarkMode(value: true),
              ),
              const Divider(),

              const SizedBox(height: 24),
              const Text(
                'Idioma / Language',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),

              // Selector d'idioma
              ListTile(
                leading: const Icon(
                  Icons.language_rounded,
                  color: AppTheme.primaryDark,
                ),
                title: const Text('Idioma de l’aplicació'),
                subtitle: Text(
                  settings.languageCode == 'ca' ? 'Català' : 'Castellano',
                ),
                trailing: DropdownButton<String>(
                  value: settings.languageCode,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'ca', child: Text('Català')),
                    DropdownMenuItem(value: 'es', child: Text('Castellano')),
                  ],
                  onChanged: (code) async {
                    if (code != null) {
                      await _viewModel.updateLanguage(code);
                    }
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
