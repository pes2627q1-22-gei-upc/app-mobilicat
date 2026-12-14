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

/// Botó del xat per a la capçalera de la fitxa d'una línia. Els xats són de
/// línia: la fitxa d'una parada no en té.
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
