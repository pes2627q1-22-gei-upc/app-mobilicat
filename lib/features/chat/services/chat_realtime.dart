import 'dart:async';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// Estat de la connexió en temps real amb el xat.
enum ChatConnectionStatus { connecting, connected, disconnected }

/// Missatges en temps real del xat d'una línia.
abstract interface class ChatRealtime {
  /// Missatges nous dels altres usuaris (els propis arriben a [send]).
  Stream<ChatMessage> get newMessages;

  /// Ids dels missatges esborrats.
  Stream<String> get deletedMessageIds;

  ValueListenable<ChatConnectionStatus> get status;

  /// Entra a la sala de la línia [routeId] i hi torna en cada reconnexió.
  Future<void> join(String routeId);

  /// Envia un missatge a la línia i retorna el missatge desat.
  Future<ChatMessage> send(String routeId, String content);

  Future<void> dispose();
}

/// [ChatRealtime] amb socket.io, al namespace `/chat` de l'API.
///
/// - Sense sessió el socket només llegeix; amb sessió hi va el token.
/// - Si el token ha caducat, `message:send` respon 401: es renova el token,
///   es reconnecta, es torna a entrar a la sala i es reenvia una sola vegada.
class SocketIoChatRealtime implements ChatRealtime {
  SocketIoChatRealtime({
    AuthTokenProvider? tokens,
    String? baseUrl,
    this.ackTimeout = const Duration(seconds: 10),
  }) : _tokens = tokens ?? SessionService.instance,
       _baseUrl = baseUrl ?? Env.apiUrl;

  final AuthTokenProvider _tokens;
  final String _baseUrl;

  /// Temps màxim d'espera de la resposta (ack) de cada event.
  final Duration ackTimeout;

  final _messages = StreamController<ChatMessage>.broadcast();
  final _deleted = StreamController<String>.broadcast();
  final ValueNotifier<ChatConnectionStatus> _status = ValueNotifier(
    ChatConnectionStatus.connecting,
  );

  io.Socket? _socket;
  String? _routeId;
  bool _joined = false;
  bool _disposed = false;

  @override
  Stream<ChatMessage> get newMessages => _messages.stream;

  @override
  Stream<String> get deletedMessageIds => _deleted.stream;

  @override
  ValueListenable<ChatConnectionStatus> get status => _status;

  String get _url {
    final base = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    return '$base/chat';
  }

  Future<io.Socket> _ensureSocket() async {
    final existing = _socket;
    if (existing != null) return existing;

    final token = await _tokens.accessToken;
    final socket =
        io.io(
            _url,
            io.OptionBuilder()
                .setTransports(['websocket'])
                .disableAutoConnect()
                .enableForceNew()
                .setAuth({'token': ?token})
                .build(),
          )
          ..onConnect((_) {
            _setStatus(ChatConnectionStatus.connected);
            // Després d'una reconnexió, el socket ja no és a la sala.
            final routeId = _routeId;
            if (_joined && routeId != null) {
              unawaited(
                _emit('room:join', {
                  'routeId': routeId,
                }).catchError((Object _) => const <String, Object?>{}),
              );
            }
          })
          ..onDisconnect((_) => _setStatus(ChatConnectionStatus.disconnected))
          ..onConnectError((_) => _setStatus(ChatConnectionStatus.disconnected))
          ..onReconnectAttempt(
            (_) => _setStatus(ChatConnectionStatus.connecting),
          )
          ..on('message:new', (data) {
            final message = ChatMessage.fromJson(data);
            if (message != null && !_messages.isClosed) _messages.add(message);
          })
          ..on('message:deleted', (data) {
            final id = data is Map ? data['messageId'] : null;
            if (id is String && !_deleted.isClosed) _deleted.add(id);
          })
          ..connect();
    _socket = socket;
    return socket;
  }

  void _setStatus(ChatConnectionStatus status) {
    if (!_disposed) _status.value = status;
  }

  /// Espera que el socket estigui connectat (com a molt [ackTimeout]).
  Future<void> _waitConnected(io.Socket socket) async {
    if (socket.connected) return;
    final connected = Completer<void>();
    void listener() {
      if (_status.value == ChatConnectionStatus.connected &&
          !connected.isCompleted) {
        connected.complete();
      }
    }

    _status.addListener(listener);
    try {
      await connected.future.timeout(ackTimeout);
    } on TimeoutException {
      throw ChatException.offline();
    } finally {
      _status.removeListener(listener);
    }
  }

  /// Envia un event i n'espera l'ack: `{ ok: true, ... }` o un error.
  Future<Map<Object?, Object?>> _emit(String event, Object data) async {
    final socket = await _ensureSocket();
    await _waitConnected(socket);
    final response = Completer<Object?>();
    socket.emitWithAck(
      event,
      data,
      ack: ([Object? payload]) {
        if (!response.isCompleted) response.complete(payload);
      },
    );
    final Object? payload;
    try {
      payload = await response.future.timeout(ackTimeout);
    } on TimeoutException {
      throw ChatException.offline();
    }
    if (payload is Map && payload['ok'] == true) return payload;
    throw ChatException.fromAckError(payload is Map ? payload['error'] : null);
  }

  @override
  Future<void> join(String routeId) async {
    _routeId = routeId;
    await _emit('room:join', {'routeId': routeId});
    _joined = true;
  }

  @override
  Future<ChatMessage> send(String routeId, String content) async {
    try {
      return await _sendOnce(routeId, content);
    } on ChatException catch (error) {
      if (!error.needsSignIn) rethrow;
      // Token caducat: es renova i es torna a provar una vegada.
      final token = await _tokens.refreshAccessToken();
      if (token == null) rethrow;
      await _reconnect(token);
      return await _sendOnce(routeId, content);
    }
  }

  Future<ChatMessage> _sendOnce(String routeId, String content) async {
    final ack = await _emit('message:send', {
      'routeId': routeId,
      'content': content,
    });
    final message = ChatMessage.fromJson(ack['message']);
    if (message == null) throw ChatException.offline();
    return message;
  }

  Future<void> _reconnect(String token) async {
    final socket = await _ensureSocket();
    socket
      ..auth = {'token': token}
      ..disconnect()
      ..connect();
    await _waitConnected(socket);
    final routeId = _routeId;
    if (routeId != null) await _emit('room:join', {'routeId': routeId});
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final socket = _socket;
    final routeId = _routeId;
    if (socket != null && socket.connected && routeId != null) {
      socket.emit('room:leave', {'routeId': routeId});
    }
    socket?.dispose();
    await _messages.close();
    await _deleted.close();
    _status.dispose();
  }
}
