import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

/// Backend de l'historial amb pàgines, com `GET /chat/messages`: [all] va
/// del més nou al més antic i `before` és l'últim missatge de la pàgina
/// anterior. Registra les peticions a [requests]; si [failing] és cert,
/// respon 500 a les pàgines amb `before`.
class FakeChatHistory {
  FakeChatHistory(this.all, {this.pageSize = 30});

  final List<ChatMessage> all;
  final int pageSize;
  final List<Uri> requests = [];
  bool failing = false;

  late final MockClient client = MockClient((request) async {
    requests.add(request.url);
    final before = request.url.queryParameters['before'];
    if (before != null && failing) return http.Response('error', 500);
    final start = before == null
        ? 0
        : all.indexWhere((m) => m.messageId == before) + 1;
    final page = all.skip(start).take(pageSize).toList();
    final more = start + page.length < all.length;
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'messages': [for (final m in page) chatMessageJson(m)],
          'nextCursor': more ? page.last.messageId : null,
        }),
      ),
      200,
    );
  });

  /// Peticions de pàgines anteriors (amb `before`).
  int get olderRequests =>
      requests.where((u) => u.queryParameters.containsKey('before')).length;
}

/// Un missatge com el retorna l'API.
Map<String, Object?> chatMessageJson(ChatMessage message) => {
  'messageId': message.messageId,
  'routeId': message.routeId,
  'content': message.content,
  'createdAt': message.createdAt.toUtc().toIso8601String(),
  'author': message.author == null
      ? null
      : {
          'userId': message.author!.userId,
          'preferredName': message.author!.name,
        },
};

/// [count] missatges de la línia `r1`, un per minut, del més nou (`m<count>`)
/// al més antic (`m1`).
List<ChatMessage> chatHistory(int count, {required DateTime newest}) => [
  for (var i = count; i >= 1; i--)
    chatMessage(
      'm$i',
      at: newest.subtract(Duration(minutes: count - i)),
      content: 'Missatge $i',
    ),
];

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
