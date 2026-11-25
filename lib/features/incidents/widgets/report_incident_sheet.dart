import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/incidents/model/incident_report.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class ReportIncidentSheet extends StatefulWidget {
  const ReportIncidentSheet({
    required this.initialLocation,
    required this.onSubmit,
    super.key,
    this.targetKind = IncidentTargetKind.general,
    this.stopId,
    this.stopName,
    this.routeId,
    this.routeName,
    this.initialLineOrStreet,
  });

  final LatLng initialLocation;
  final IncidentTargetKind targetKind;
  final String? stopId;
  final String? stopName;
  final String? routeId;
  final String? routeName;
  final String? initialLineOrStreet;
  final Future<void> Function(IncidentReport report) onSubmit;

  @override
  State<ReportIncidentSheet> createState() => _ReportIncidentSheetState();
}

class _ReportIncidentSheetState extends State<ReportIncidentSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _targetController = TextEditingController(
    text: _resolveInitialTarget(),
  );
  final TextEditingController _descriptionController = TextEditingController();

  late IncidentType _selectedType = _resolveInitialType();
  IncidentSeverity _selectedSeverity = IncidentSeverity.medium;
  bool _isSubmitting = false;

  String _resolveInitialTarget() {
    if (widget.initialLineOrStreet != null &&
        widget.initialLineOrStreet!.trim().isNotEmpty) {
      return widget.initialLineOrStreet!.trim();
    }
    if (widget.targetKind == IncidentTargetKind.stop &&
        widget.stopName != null &&
        widget.stopName!.trim().isNotEmpty) {
      return widget.stopName!.trim();
    }
    if (widget.targetKind == IncidentTargetKind.line &&
        widget.routeName != null &&
        widget.routeName!.trim().isNotEmpty) {
      return widget.routeName!.trim();
    }
    return '';
  }

  IncidentType _resolveInitialType() {
    if (widget.targetKind == IncidentTargetKind.line) {
      return IncidentType.transportDelay;
    }
    return IncidentType.trafficCut;
  }

  String _sheetTitle() {
    switch (widget.targetKind) {
      case IncidentTargetKind.stop:
        return tr('Informar incidència de parada');
      case IncidentTargetKind.line:
        return tr('Informar incidència de línia');
      case IncidentTargetKind.general:
        return tr('Informar d’una incidència');
    }
  }

  String _targetFieldLabel() {
    switch (widget.targetKind) {
      case IncidentTargetKind.stop:
        return tr('Parada afectada');
      case IncidentTargetKind.line:
        return tr('Línia afectada');
      case IncidentTargetKind.general:
        return tr('Línia, parada o carrer (opcional)');
    }
  }

  @override
  void dispose() {
    _targetController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      final targetText = _targetController.text.trim();
      final report = IncidentReport(
        targetKind: widget.targetKind,
        stopId: widget.stopId,
        stopName: widget.targetKind == IncidentTargetKind.stop
            ? (widget.stopName ?? (targetText.isEmpty ? null : targetText))
            : widget.stopName,
        routeId: widget.routeId,
        routeName: widget.targetKind == IncidentTargetKind.line
            ? (widget.routeName ?? (targetText.isEmpty ? null : targetText))
            : widget.routeName,
        type: _selectedType,
        severity: _selectedSeverity,
        location: widget.initialLocation,
        lineOrStreet: targetText.isEmpty ? null : targetText,
        description: _descriptionController.text.trim(),
        createdAt: DateTime.now(),
      );
      await widget.onSubmit(report);
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('Error en enviar la incidència. Torna-ho a provar.'),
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
    final hasFixedTarget =
        widget.targetKind != IncidentTargetKind.general &&
        _targetController.text.trim().isNotEmpty;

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
              const SizedBox(height: 20),
              Text(
                tr('Gravetat'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDarkMode ? Colors.white70 : AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: IncidentSeverity.values.map((sev) {
                  final selected = _selectedSeverity == sev;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _selectedSeverity = sev),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selected
                              ? sev.color.withAlpha(40)
                              : null,
                          side: BorderSide(
                            color: selected
                                ? sev.color
                                : (isDarkMode
                                      ? Colors.white24
                                      : Colors.grey.shade300),
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          sev.label,
                          style: TextStyle(
                            color: selected
                                ? sev.color
                                : (isDarkMode
                                      ? Colors.white70
                                      : AppTheme.textPrimary),
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _targetController,
                readOnly: hasFixedTarget,
                decoration: InputDecoration(
                  labelText: _targetFieldLabel(),
                  hintText: tr('Ex: Línia L3, Diagonal, B-23...'),
                  prefixIcon: Icon(
                    widget.targetKind == IncidentTargetKind.stop
                        ? Icons.directions_bus_rounded
                        : Icons.alt_route_rounded,
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 2,
                maxLength: 200,
                decoration: InputDecoration(
                  labelText: tr('Detalls addicionals (opcional)'),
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
