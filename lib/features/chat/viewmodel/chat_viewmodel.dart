import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_api_service.dart';
import 'package:app_mobilicat/features/chat/services/chat_exception.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:flutter/foundation.dart';

/// Estat de la càrrega inicial del xat.
enum ChatStatus { loading, ready, failed }

/// Estat del xat públic d'una línia (US #153): l'historial, els missatges
/// nous en temps real i l'enviament.
class ChatViewModel extends ChangeNotifier {
  ChatViewModel({
    required this.routeId,
    ChatApiService? api,
    ChatRealtime? realtime,
    SessionService? session,
  }) : _api = api ?? ChatApiService(),
       _ownsApi = api == null,
       _realtime = realtime ?? SocketIoChatRealtime(),
       _session = session ?? SessionService.instance {
    _session.addListener(_notify);
    _realtime.status.addListener(_notify);
  }

  /// La línia del xat.
  final String routeId;

  final ChatApiService _api;
  final bool _ownsApi;
  final ChatRealtime _realtime;
  final SessionService _session;

  final List<StreamSubscription<Object>> _subscriptions = [];
  bool _disposed = false;

  /// Del més nou al més antic (el primer és el de baix de tot).
  List<ChatMessage> _messages = [];
  ChatStatus _status = ChatStatus.loading;
  String? _errorMessage;
  bool _sending = false;
  String? _sendError;

  /// Per demanar la pàgina anterior; null si ja no n'hi ha més (#267).
  String? _nextCursor;
  bool _loadingOlder = false;
  String? _olderError;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  ChatStatus get status => _status;

  /// Si hi ha missatges més antics per carregar.
  bool get hasOlder => _nextCursor != null;

  /// S'estan carregant els missatges anteriors.
  bool get isLoadingOlder => _loadingOlder;

  /// Per què no s'han pogut carregar els missatges anteriors.
  String? get olderError => _olderError;

  /// Per què no s'ha pogut carregar el xat.
  String? get errorMessage => _errorMessage;

  bool get isSending => _sending;

  /// Per què no s'ha pogut enviar l'últim missatge.
  String? get sendError => _sendError;

  ChatConnectionStatus get connection => _realtime.status.value;

  /// Només qui ha iniciat sessió pot escriure; tothom pot llegir.
  bool get canWrite => _session.isSignedIn;

  /// Per distingir els missatges propis.
  String? get myUserId => _session.userId;

  /// Carrega l'historial i escolta els missatges nous.
  Future<void> start() async {
    _subscriptions
      ..add(_realtime.newMessages.listen(_add))
      ..add(_realtime.deletedMessageIds.listen(_remove));
    // A la sala s'hi entra alhora que es demana l'historial; un error del
    // socket no impedeix llegir el xat.
    unawaited(
      _realtime.join(routeId).catchError((Object error) {
        debugPrint('No s’ha pogut entrar al xat: $error');
      }),
    );
    await reload();
  }

  /// Torna a demanar l'historial (p. ex. després d'un error).
  Future<void> reload() async {
    _status = ChatStatus.loading;
    _errorMessage = null;
    _notify();
    try {
      final page = await _api.fetchPage(routeId);
      if (_disposed) return;
      // Els que hagin arribat pel socket mentrestant es conserven.
      final live = _messages;
      _messages = [];
      page.messages.forEach(_insert);
      live.forEach(_insert);
      _nextCursor = page.nextCursor;
      _olderError = null;
      _status = ChatStatus.ready;
    } on ChatException catch (error) {
      if (_disposed) return;
      _errorMessage = error.message;
      _status = ChatStatus.failed;
    }
    _notify();
  }

  /// Carrega la pàgina de missatges anterior als que ja es veuen, en fer
  /// scroll cap amunt (#267). Si ja s'està carregant o no n'hi ha més, no
  /// fa res.
  Future<void> loadOlder() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingOlder || _status != ChatStatus.ready) {
      return;
    }
    _loadingOlder = true;
    _olderError = null;
    _notify();
    try {
      final page = await _api.fetchPage(routeId, before: cursor);
      if (_disposed) return;
      page.messages.forEach(_insert);
      _nextCursor = page.nextCursor;
    } on ChatException catch (error) {
      if (_disposed) return;
      _olderError = error.message;
    } finally {
      _loadingOlder = false;
    }
    _notify();
  }

  /// Envia [text]. Retorna si s'ha enviat (i, per tant, es pot buidar el
  /// camp de text).
  Future<bool> send(String text) async {
    final content = text.trim();
    if (content.isEmpty || _sending) return false;
    _sending = true;
    _sendError = null;
    _notify();
    try {
      final message = await _realtime.send(routeId, content);
      _add(message);
      return true;
    } on ChatException catch (error) {
      if (error.accountBlocked) {
        // L'avís de bloqueig substitueix el camp per escriure.
        ModerationStore.instance.markBlocked(error.restriction);
      } else {
        _sendError = error.message;
      }
      return false;
    } finally {
      _sending = false;
      _notify();
    }
  }

  /// Esborra un missatge propi. Retorna el missatge d'error, o null si ha
  /// anat bé.
  Future<String?> delete(ChatMessage message) async {
    try {
      await _api.delete(message.messageId);
      _remove(message.messageId);
      return null;
    } on ChatException catch (error) {
      if (error.accountBlocked) {
        ModerationStore.instance.markBlocked(error.restriction);
      }
      return error.message;
    }
  }

  void _add(ChatMessage message) {
    if (message.routeId != routeId) return;
    _insert(message);
    _notify();
  }

  /// Afegeix un missatge al seu lloc (per hora), sense repetir-lo.
  void _insert(ChatMessage message) {
    if (_messages.any((m) => m.messageId == message.messageId)) return;
    final index = _messages.indexWhere(
      (m) => m.createdAt.isBefore(message.createdAt),
    );
    _messages = [..._messages]
      ..insert(index < 0 ? _messages.length : index, message);
  }

  void _remove(String messageId) {
    final before = _messages.length;
    _messages = [
      for (final message in _messages)
        if (message.messageId != messageId) message,
    ];
    if (_messages.length != before) _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _session.removeListener(_notify);
    _realtime.status.removeListener(_notify);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_realtime.dispose());
    if (_ownsApi) _api.dispose();
    super.dispose();
  }
}
