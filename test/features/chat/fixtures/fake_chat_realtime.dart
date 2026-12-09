import 'dart:async';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:flutter/foundation.dart';

/// [ChatRealtime] en memòria: els tests hi empenyen missatges i decideixen
/// què respon l'enviament.
class FakeChatRealtime implements ChatRealtime {
  final _messages = StreamController<ChatMessage>.broadcast();
  final _deleted = StreamController<String>.broadcast();
  final ValueNotifier<ChatConnectionStatus> _status = ValueNotifier(
    ChatConnectionStatus.connected,
  );

  final List<String> joined = [];
  final List<String> sent = [];
  bool disposed = false;

  /// Si no és null, el proper enviament falla amb aquest error.
  ChatException? sendError;

  /// Autor dels missatges que s'envien.
  ChatAuthor author = const ChatAuthor(userId: 'u1', name: 'Jo');

  int _counter = 0;

  /// Un missatge d'un altre usuari arriba pel socket.
  void receive(ChatMessage message) => _messages.add(message);

  void delete(String messageId) => _deleted.add(messageId);

  ChatConnectionStatus get connection => _status.value;
  set connection(ChatConnectionStatus status) => _status.value = status;

  @override
  Stream<ChatMessage> get newMessages => _messages.stream;

  @override
  Stream<String> get deletedMessageIds => _deleted.stream;

  @override
  ValueListenable<ChatConnectionStatus> get status => _status;

  @override
  Future<void> join(String routeId) async => joined.add(routeId);

  @override
  Future<ChatMessage> send(String routeId, String content) async {
    final error = sendError;
    if (error != null) {
      sendError = null;
      throw error;
    }
    sent.add(content);
    return ChatMessage(
      messageId: 'sent-${_counter++}',
      routeId: routeId,
      content: content,
      createdAt: DateTime.now(),
      author: author,
    );
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _messages.close();
    await _deleted.close();
  }
}

/// Un missatge de prova de la línia `r1`.
ChatMessage chatMessage(
  String id, {
  required DateTime at,
  String content = 'Hola',
  String userId = 'u2',
  String name = 'Anna',
  String routeId = 'r1',
}) => ChatMessage(
  messageId: id,
  routeId: routeId,
  content: content,
  createdAt: at,
  author: ChatAuthor(userId: userId, name: name),
);
