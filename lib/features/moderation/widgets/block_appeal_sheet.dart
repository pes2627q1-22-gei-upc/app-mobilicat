import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/services/moderation_api_service.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter/material.dart';

/// Formulari per recórrer el bloqueig del compte (la «refutació»).
///
/// Només l'envia (`POST /me/block-appeal`): qui el revisa i decideix és un
/// administrador, des del panell d'administració (US #283).
Future<void> showBlockAppealSheet(
  BuildContext context, {
  ModerationStore? store,
}) async {
  final moderation = store ?? ModerationStore.instance;
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTheme.surfaceOf(context),
    builder: (_) => BlockAppealSheet(store: moderation),
  );
  if (sent != true || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(tr('Sol·licitud enviada. Un administrador la revisarà.')),
      ),
    );
}

class BlockAppealSheet extends StatefulWidget {
  const BlockAppealSheet({required this.store, super.key});

  static const messageKey = Key('block-appeal-message');
  static const sendKey = Key('block-appeal-send');

  final ModerationStore store;

  @override
  State<BlockAppealSheet> createState() => _BlockAppealSheetState();
}

class _BlockAppealSheetState extends State<BlockAppealSheet> {
  final _message = TextEditingController();
  bool _sending = false;
  String? _error;

  bool get _valid =>
      _message.text.trim().length >= BlockAppeal.minMessageLength;

  @override
  void initState() {
    super.initState();
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_valid || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await widget.store.appealBlock(_message.text);
      navigator.pop(true);
    } on ModerationException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _sending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppTheme.textSecondaryOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Recórrer el bloqueig'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryOf(context),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Explica per què creus que el bloqueig no és correcte. '
                  'Un administrador ho revisarà i decidirà.',
                ),
                style: TextStyle(fontSize: 14, color: secondary),
              ),
              const SizedBox(height: 14),
              TextField(
                key: BlockAppealSheet.messageKey,
                controller: _message,
                maxLines: 5,
                maxLength: BlockAppeal.maxMessageLength,
                decoration: InputDecoration(
                  labelText: tr('El teu missatge'),
                  helperText: tr('Com a mínim {0} caràcters.', [
                    BlockAppeal.minMessageLength,
                  ]),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  key: BlockAppealSheet.sendKey,
                  onPressed: !_valid || _sending
                      ? null
                      : () => unawaited(_send()),
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(tr('Envia la sol·licitud')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
