import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_list_viewmodel.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_widgets.dart';
import 'package:flutter/material.dart';

/// Llista d'una secció del panell: càrrega, error, buida, elements i
/// paginació.
class AdminListView<T> extends StatelessWidget {
  const AdminListView({
    required this.viewModel,
    required this.itemBuilder,
    required this.emptyIcon,
    required this.emptyText,
    super.key,
  });

  final AdminListViewModel<T> viewModel;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final IconData emptyIcon;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final error = viewModel.errorMessage;
        if (error != null) {
          return AdminMessage(
            icon: Icons.cloud_off_rounded,
            text: error,
            actions: [
              FilledButton(
                onPressed: () => unawaited(viewModel.refresh()),
                child: Text(tr('Torna-ho a provar')),
              ),
            ],
          );
        }
        if (viewModel.items.isEmpty) {
          return viewModel.isLoading
              ? const Center(child: CircularProgressIndicator())
              : AdminMessage(icon: emptyIcon, text: emptyText);
        }
        return Column(
          children: [
            // Es torna a carregar amb la llista a la vista.
            SizedBox(
              height: 3,
              child: viewModel.isLoading
                  ? const LinearProgressIndicator()
                  : null,
            ),
            Expanded(
              child: ListView.builder(
                key: ValueKey(viewModel.page),
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                itemCount: viewModel.items.length,
                itemBuilder: (context, index) =>
                    itemBuilder(context, viewModel.items[index]),
              ),
            ),
            AdminPager(
              page: viewModel.page,
              pageCount: viewModel.pageCount,
              onChanged: (page) => unawaited(viewModel.goTo(page)),
            ),
          ],
        );
      },
    );
  }
}

/// Filtre d'una sola opció: l'estat de les denúncies, de les incidències...
class AdminFilter<T extends Object> extends StatelessWidget {
  const AdminFilter({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final MapEntry(key: value, value: label) in options.entries)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            onSelected: (_) => onChanged(value),
          ),
      ],
    );
  }
}

/// Cerca que espera que es deixi d'escriure abans de demanar res.
class AdminSearchField extends StatefulWidget {
  const AdminSearchField({
    required this.hint,
    required this.onChanged,
    super.key,
  });

  final String hint;
  final ValueChanged<String> onChanged;

  static const Duration delay = Duration(milliseconds: 350);

  @override
  State<AdminSearchField> createState() => _AdminSearchFieldState();
}

class _AdminSearchFieldState extends State<AdminSearchField> {
  final TextEditingController _controller = TextEditingController();
  Timer? _timer;
  String _sent = '';

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _schedule([Duration delay = AdminSearchField.delay]) {
    setState(() {}); // El botó d'esborrar.
    _timer?.cancel();
    _timer = Timer(delay, () {
      final text = _controller.text.trim();
      if (text == _sent) return;
      _sent = text;
      widget.onChanged(text);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: TextField(
        controller: _controller,
        maxLength: 100,
        onChanged: (_) => _schedule(),
        onSubmitted: (_) => _schedule(Duration.zero),
        decoration: InputDecoration(
          hintText: widget.hint,
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: AppTheme.surfaceOf(context),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: tr('Esborra la cerca'),
                  onPressed: () {
                    _controller.clear();
                    _schedule(Duration.zero);
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// Fa una acció del panell i avisa de com ha anat. Retorna si la llista
/// s'ha de tornar a carregar: també si un altre administrador s'hi ha
/// avançat, perquè el que es veu ja no és cert.
Future<bool> runAdminAction(
  BuildContext context,
  Future<void> Function() action, {
  required String done,
}) async {
  try {
    await action();
    if (context.mounted) showAdminNotice(context, done);
    return true;
  } on AdminException catch (error) {
    if (context.mounted) showAdminNotice(context, error.message);
    return error.kind == AdminErrorKind.alreadyDone;
  }
}
