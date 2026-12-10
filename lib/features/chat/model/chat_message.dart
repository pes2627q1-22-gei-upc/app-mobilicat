import 'package:flutter/foundation.dart';

/// Qui ha escrit un missatge, tal com el veu tothom: mai el nickname ni el
/// correu.
@immutable
class ChatAuthor {
  const ChatAuthor({required this.userId, required this.name});

  final String userId;

  /// Nom que es mostra a l'app (`preferredName`).
  final String name;
}

/// Un missatge del xat públic d'una línia (`ChatMessageResponseDto`).
@immutable
class ChatMessage {
  const ChatMessage({
    required this.messageId,
    required this.routeId,
    required this.content,
    required this.createdAt,
    this.author,
  });

  /// Llegeix un missatge de l'API o del socket. Retorna `null` si no és
  /// vàlid.
  static ChatMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    final messageId = json['messageId'];
    final routeId = json['routeId'];
    final content = json['content'];
    final createdAt = DateTime.tryParse(json['createdAt']?.toString() ?? '');
    if (messageId is! String ||
        routeId is! String ||
        content is! String ||
        createdAt == null) {
      return null;
    }
    final author = json['author'];
    return ChatMessage(
      messageId: messageId,
      routeId: routeId,
      content: content,
      createdAt: createdAt.toLocal(),
      author: author is Map && author['userId'] is String
          ? ChatAuthor(
              userId: author['userId'] as String,
              name: author['preferredName']?.toString() ?? '',
            )
          : null,
    );
  }

  final String messageId;

  /// La línia del xat.
  final String routeId;
  final String content;

  /// Hora local.
  final DateTime createdAt;

  /// Null si el compte de l'autor s'ha esborrat.
  final ChatAuthor? author;

  /// Si l'ha escrit l'usuari [userId] (el de la sessió).
  bool isFrom(String? userId) => userId != null && author?.userId == userId;
}

/// Una pàgina de l'historial: del missatge més nou al més antic.
@immutable
class ChatPage {
  const ChatPage({required this.messages, this.nextCursor});

  final List<ChatMessage> messages;

  /// Per demanar els missatges anteriors (`before`); null si no n'hi ha més.
  final String? nextCursor;
}
