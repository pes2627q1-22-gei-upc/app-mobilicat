import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/chat/view/chat_screen.dart';
import 'package:flutter/material.dart';

/// Una línia amb xat: el seu routeId de l'API, el nom curt i el color.
@immutable
class ChatLine {
  const ChatLine({
    required this.routeId,
    required this.name,
    required this.color,
  });

  final String routeId;
  final String name;
  final Color color;
}

/// La pantalla que s'obre per a una línia. Els tests la poden substituir
/// perquè no es connecti al servidor.
@visibleForTesting
Widget Function(ChatLine line) chatScreenBuilder = (line) => ChatScreen(
  routeId: line.routeId,
  lineName: line.name,
  lineColor: line.color,
);

/// Obre el xat de la línia (#268).
Future<void> openLineChat(BuildContext context, ChatLine line) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (context) => chatScreenBuilder(line)),
  );
}

/// Obre el xat des d'una parada (#268). El backend té un xat per línia, no
/// per parada: si hi passa una sola línia, s'obre el seu; si n'hi passen
/// més, primer es tria la línia.
Future<void> openStopChat(BuildContext context, List<ChatLine> lines) async {
  if (lines.isEmpty) return;
  if (lines.length == 1) {
    await openLineChat(context, lines.single);
    return;
  }

  final chosen = await showModalBottomSheet<ChatLine>(
    context: context,
    showDragHandle: true,
    builder: (context) => ChatLinePicker(lines: lines),
  );
  if (chosen != null && context.mounted) {
    await openLineChat(context, chosen);
  }
}

/// Llista per triar el xat de quina línia s'obre.
class ChatLinePicker extends StatelessWidget {
  const ChatLinePicker({required this.lines, super.key});

  final List<ChatLine> lines;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              tr('Xat de quina línia?'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimaryOf(context),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              tr('Cada línia té el seu xat, on els usuaris expliquen com va.'),
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final line in lines)
                  ListTile(
                    leading: Container(
                      constraints: const BoxConstraints(minWidth: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: line.color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        line.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(tr('Xat de la línia {0}', [line.name])),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(context, line),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Botó del xat per a les capçaleres de les fitxes.
class ChatButton extends StatelessWidget {
  const ChatButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr('Xat de la línia'),
      icon: Icon(
        Icons.forum_outlined,
        color: AppTheme.navyOf(context, const Color(0xFF2B3A67)),
        size: 26,
      ),
      onPressed: onPressed,
    );
  }
}
