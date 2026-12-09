import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:app_mobilicat/features/incidents/services/incidents_service.dart';
import 'package:flutter/material.dart';

/// Formulari per publicar una incidència a una parada o a una línia
/// (`POST /incidents`). El backend en guarda el tipus, la descripció i la
/// parada o la línia; dura 2 h des d'ara.
class ReportIncidentSheet extends StatefulWidget {
  const ReportIncidentSheet({
    required this.targetKind,
    required this.onSubmit,
    super.key,
    this.stopId,
    this.routeId,
    this.targetLabel,
  });

  final IncidentTargetKind targetKind;

  /// stopId de la parada (fitxa de parada).
  final String? stopId;

  /// routeId de la línia (fitxa de línia).
  final String? routeId;

  /// Nom de la parada o la línia, només per mostrar-lo.
  final String? targetLabel;
  final Future<void> Function(IncidentReport report) onSubmit;

  static const int descriptionMaxLength = 500;
  static const descriptionKey = Key('report-incident-description');

  @override
  State<ReportIncidentSheet> createState() => _ReportIncidentSheetState();
}

class _ReportIncidentSheetState extends State<ReportIncidentSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descriptionController = TextEditingController();

  IncidentType _selectedType = IncidentType.delay;
  bool _isSubmitting = false;

  String _sheetTitle() => switch (widget.targetKind) {
    IncidentTargetKind.stop => tr('Informar incidència de parada'),
    IncidentTargetKind.line => tr('Informar incidència de línia'),
  };

  String _targetFieldLabel() => switch (widget.targetKind) {
    IncidentTargetKind.stop => tr('Parada afectada'),
    IncidentTargetKind.line => tr('Línia afectada'),
  };

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      final report = IncidentReport(
        type: _selectedType,
        description: _descriptionController.text.trim(),
        stopId: widget.targetKind == IncidentTargetKind.stop
            ? widget.stopId
            : null,
        routeId: widget.targetKind == IncidentTargetKind.line
            ? widget.routeId
            : null,
        isMine: true,
      );
      await widget.onSubmit(report);
      if (mounted) Navigator.pop(context, true);
    } on Exception catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is IncidentsException
                ? error.message
                : tr('Error en enviar la incidència. Torna-ho a provar.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final targetLabel = widget.targetLabel?.trim() ?? '';

    return Container(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + bottomInset),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : AppTheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDarkMode ? Colors.white38 : Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFEEA83B),
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _sheetTitle(),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : AppTheme.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                tr('Què està passant?'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDarkMode ? Colors.white70 : AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: IncidentType.values.map((type) {
                  final selected = _selectedType == type;
                  return ChoiceChip(
                    avatar: Icon(
                      type.icon,
                      size: 18,
                      color: selected
                          ? Colors.white
                          : (isDarkMode
                                ? Colors.white70
                                : AppTheme.primaryDark),
                    ),
                    label: Text(type.label),
                    selected: selected,
                    selectedColor: AppTheme.primaryDark,
                    labelStyle: TextStyle(
                      color: selected
                          ? Colors.white
                          : (isDarkMode ? Colors.white : AppTheme.textPrimary),
                      fontWeight: selected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    onSelected: (_) => setState(() => _selectedType = type),
                  );
                }).toList(),
              ),
              if (targetLabel.isNotEmpty) ...[
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: targetLabel,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: _targetFieldLabel(),
                    prefixIcon: Icon(
                      widget.targetKind == IncidentTargetKind.stop
                          ? Icons.directions_bus_rounded
                          : Icons.alt_route_rounded,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: ReportIncidentSheet.descriptionKey,
                controller: _descriptionController,
                maxLines: 3,
                maxLength: ReportIncidentSheet.descriptionMaxLength,
                validator: (value) => (value?.trim().isEmpty ?? true)
                    ? tr('Explica breument què passa.')
                    : null,
                decoration: InputDecoration(
                  labelText: tr('Descripció'),
                  hintText: tr('Ex: Carril tallat per obres, servei aturat...'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: _isSubmitting ? null : _handleSubmit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    tr('Enviar avís'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange.shade800,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
