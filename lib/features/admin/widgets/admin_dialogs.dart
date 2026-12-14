import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/admin/widgets/admin_list.dart';
import 'package:flutter/material.dart';

/// El màxim de l'API per al motiu d'un bloqueig i per a la resposta d'una
/// sol·licitud.
const int adminTextMaxLength = 500;

/// Quant dura un bloqueig.
enum BlockDuration {
  day(1),
  week(7),
  month(30),

  /// Fins que un administrador el desbloquegi.
  indefinite(null);

  BlockDuration(this.days);

  final int? days;

  String get label => switch (this) {
    BlockDuration.day => tr('1 dia'),
    BlockDuration.week => tr('7 dies'),
    BlockDuration.month => tr('30 dies'),
    BlockDuration.indefinite => tr('Sense data de fi'),
  };

  DateTime? until(DateTime now) =>
      days == null ? null : now.add(Duration(days: days!));
}

/// Demana el motiu i la durada abans de bloquejar [name]. Null si es
/// cancel·la.
Future<({String reason, DateTime? until})?> showBlockUserDialog(
  BuildContext context, {
  required String name,
}) async {
  var duration = BlockDuration.week;
  final reason = await showDialog<String>(
    context: context,
    builder: (context) => _TextDialog(
      title: tr('Vols bloquejar {0}?', [name]),
      text: tr(
        'No podrà escriure al xat, informar d’incidències ni denunciar. La '
        'resta de l’app la podrà fer servir igual.',
      ),
      fieldLabel: tr('Motiu (opcional, el veurà l’usuari)'),
      action: tr('Bloqueja'),
      isDestructive: true,
      options: StatefulBuilder(
        builder: (context, setState) => AdminFilter<BlockDuration>(
          options: {
            for (final value in BlockDuration.values) value: value.label,
          },
          selected: duration,
          onChanged: (value) => setState(() => duration = value),
        ),
      ),
    ),
  );
  if (reason == null) return null;
  return (reason: reason, until: duration.until(DateTime.now()));
}

/// Demana la resposta, opcional, d'una sol·licitud de desbloqueig. Null si
/// es cancel·la.
Future<String?> showAppealDialog(
  BuildContext context, {
  required String name,
  required bool accept,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(
    title: accept
        ? tr('Vols desbloquejar {0}?', [name])
        : tr('Vols rebutjar la sol·licitud de {0}?', [name]),
    text: accept
        ? tr('Podrà tornar a participar ara mateix.')
        : tr('El compte continuarà bloquejat.'),
    fieldLabel: tr('Resposta (opcional, la veurà l’usuari)'),
    action: accept ? tr('Accepta i desbloqueja') : tr('Rebutja'),
    isDestructive: !accept,
  ),
);

/// Confirmació amb un text opcional, que és el que retorna.
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.text,
    required this.fieldLabel,
    required this.action,
    required this.isDestructive,
    this.options,
  });

  final String title;
  final String text;
  final String fieldLabel;
  final String action;
  final bool isDestructive;
  final Widget? options;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.text),
            if (widget.options != null) ...[
              const SizedBox(height: 16),
              widget.options!,
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              maxLength: adminTextMaxLength,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: widget.fieldLabel,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel·la')),
        ),
        FilledButton(
          style: widget.isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(widget.action),
        ),
      ],
    );
  }
}
