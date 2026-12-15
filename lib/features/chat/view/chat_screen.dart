import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/auth/view/login_screen.dart';
import 'package:app_mobilicat/features/chat/model/chat_message.dart';
import 'package:app_mobilicat/features/chat/services/chat_realtime.dart';
import 'package:app_mobilicat/features/chat/viewmodel/chat_viewmodel.dart';
import 'package:app_mobilicat/features/moderation/model/moderation.dart';
import 'package:app_mobilicat/features/moderation/viewmodel/moderation_store.dart';
import 'package:app_mobilicat/features/moderation/widgets/blocked_notice.dart';
import 'package:app_mobilicat/features/moderation/widgets/report_content_sheet.dart';
import 'package:app_mobilicat/features/moderation/widgets/reported_content_placeholder.dart';
import 'package:app_mobilicat/features/profile/view/public_profile_screen.dart';
import 'package:flutter/material.dart';

/// Llargada màxima d'un missatge (la del backend).
const int chatMessageMaxLength = 500;

/// Fons dels missatges propis, amb text blanc a sobre.
///
/// En mode clar és el blau marí de l'app. En mode fosc, el blau del logotip
/// (el de la barra inferior): el blau clar d'accent del mode fosc amb text
/// blanc no tenia prou contrast.
Color ownBubbleColor(BuildContext context) =>
    AppTheme.isDark(context) ? AppTheme.navBarBlue : AppTheme.primaryDark;

/// Xat públic d'una línia (US #153): els usuaris comparteixen com va la
/// línia en temps real.
///
/// - A dalt, la línia i l'estat de la connexió.
/// - Al mig, els missatges: els propis a la dreta i els dels altres a
///   l'esquerra, amb el nom de qui els ha escrit. Els més nous, a baix.
/// - A baix, el camp per escriure (cal haver iniciat sessió per escriure;
///   per llegir, no).
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.routeId,
    required this.lineName,
    required this.lineColor,
    this.viewModel,
    super.key,
  });

  final String routeId;

  /// Nom curt de la línia (p. ex. «L3»).
  final String lineName;
  final Color lineColor;

  /// Per als tests; per defecte se'n crea un per a la línia.
  final ChatViewModel? viewModel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatViewModel _viewModel =
      widget.viewModel ?? ChatViewModel(routeId: widget.routeId);
  final TextEditingController _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_viewModel.start());
    unawaited(ModerationStore.instance.refresh());
  }

  @override
  void dispose() {
    if (widget.viewModel == null) _viewModel.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = await _viewModel.send(_input.text);
    if (sent && mounted) _input.clear();
  }

  Future<void> _openLogin() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (context) => const LoginScreen()),
    );
  }

  Future<void> _report(ChatMessage message) => startContentReport(
    context,
    type: ReportTargetType.chatMessage,
    targetId: message.messageId,
    preview: message.content,
  );

  Future<void> _confirmDelete(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Vols esborrar aquest missatge?')),
        content: Text(message.content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel·la')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Esborra')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final error = await _viewModel.delete(message);
    if (error != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.screenOf(context),
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceOf(context),
        titleSpacing: 0,
        title: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) => _Header(
            lineName: widget.lineName,
            lineColor: widget.lineColor,
            connection: _viewModel.connection,
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_viewModel, ModerationStore.instance]),
        builder: (context, _) => Column(
          children: [
            const _PublicNotice(),
            Expanded(child: _body()),
            if (_viewModel.canWrite && ModerationStore.instance.isBlocked)
              const BlockedNotice()
            else if (_viewModel.canWrite)
              _Composer(
                controller: _input,
                sending: _viewModel.isSending,
                error: _viewModel.sendError,
                onSend: () => unawaited(_send()),
              )
            else
              _SignInPrompt(onSignIn: () => unawaited(_openLogin())),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (_viewModel.status) {
      case ChatStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case ChatStatus.failed:
        return _CenteredMessage(
          icon: Icons.cloud_off_rounded,
          text: _viewModel.errorMessage ?? '',
          action: TextButton(
            onPressed: () => unawaited(_viewModel.reload()),
            child: Text(tr('Torna-ho a provar')),
          ),
        );
      case ChatStatus.ready:
        if (_viewModel.messages.isEmpty) {
          return _CenteredMessage(
            icon: Icons.forum_outlined,
            text: tr(
              'Encara no hi ha missatges. Explica com va la línia {0}!',
              [widget.lineName],
            ),
          );
        }
        return _MessageList(
          messages: _viewModel.messages,
          myUserId: _viewModel.myUserId,
          lineColor: widget.lineColor,
          hasOlder: _viewModel.hasOlder,
          loadingOlder: _viewModel.isLoadingOlder,
          olderError: _viewModel.olderError,
          onLoadOlder: () => unawaited(_viewModel.loadOlder()),
          onDelete: (message) => unawaited(_confirmDelete(message)),
          onReport: (message) => unawaited(_report(message)),
        );
    }
  }
}

/// Insígnia de la línia i estat de la connexió.
class _Header extends StatelessWidget {
  const _Header({
    required this.lineName,
    required this.lineColor,
    required this.connection,
  });

  final String lineName;
  final Color lineColor;
  final ChatConnectionStatus connection;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (connection) {
      ChatConnectionStatus.connected => (
        tr('En directe'),
        AppTheme.successOf(context, Colors.green.shade600),
      ),
      ChatConnectionStatus.connecting => (
        tr('Connectant…'),
        AppTheme.textMutedOf(context),
      ),
      ChatConnectionStatus.disconnected => (
        tr('Sense connexió'),
        AppTheme.errorOf(context, Colors.red.shade400),
      ),
    };

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: lineColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            lineName,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('Xat de la línia'),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimaryOf(context),
                ),
              ),
              Row(
                children: [
                  Icon(Icons.circle, size: 8, color: color),
                  const SizedBox(width: 4),
                  Text(label, style: TextStyle(fontSize: 12, color: color)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Recorda que el xat és públic.
class _PublicNotice extends StatelessWidget {
  const _PublicNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppTheme.backgroundOf(context),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.public_rounded,
            size: 16,
            color: AppTheme.textSecondaryOf(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr(
                'Xat públic: qualsevol persona pot llegir aquests missatges. '
                'Comparteix l’estat de la línia amb respecte.',
              ),
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Els missatges, amb els més nous a baix i un separador per dia.
///
/// En fer scroll cap amunt, prop dels missatges més antics, es demanen els
/// anteriors (#267). A dalt de tot es veu si s'estan carregant, si han
/// fallat o si ja s'ha arribat a l'inici del xat.
class _MessageList extends StatefulWidget {
  const _MessageList({
    required this.messages,
    required this.myUserId,
    required this.lineColor,
    required this.hasOlder,
    required this.loadingOlder,
    required this.olderError,
    required this.onLoadOlder,
    required this.onDelete,
    required this.onReport,
  });

  /// Del més nou al més antic.
  final List<ChatMessage> messages;
  final String? myUserId;
  final Color lineColor;
  final bool hasOlder;
  final bool loadingOlder;
  final String? olderError;
  final VoidCallback onLoadOlder;
  final ValueChanged<ChatMessage> onDelete;

  /// Denunciar un missatge d'una altra persona.
  final ValueChanged<ChatMessage> onReport;

  /// A quina distància de dalt es comencen a demanar els anteriors.
  static const double loadThreshold = 300;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadOlder);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fillScreen());
  }

  @override
  void didUpdateWidget(_MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fillScreen());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _canLoad =>
      widget.hasOlder && !widget.loadingOlder && widget.olderError == null;

  /// La llista va al revés: dalt de tot és el final del scroll.
  void _maybeLoadOlder() {
    if (!_canLoad || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >=
        position.maxScrollExtent - _MessageList.loadThreshold) {
      widget.onLoadOlder();
    }
  }

  /// Si els missatges no omplen la pantalla no es pot fer scroll: es demanen
  /// els anteriors directament.
  void _fillScreen() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.maxScrollExtent <= 0) {
      if (_canLoad) widget.onLoadOlder();
    } else {
      _maybeLoadOlder();
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      // L'element de més amunt és l'estat de l'historial.
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == messages.length) return _historyTop(context);
        final message = messages[index];
        final older = index + 1 < messages.length ? messages[index + 1] : null;
        final mine = message.isFrom(widget.myUserId);
        final moderation = ModerationStore.instance;
        final hidden =
            !mine &&
            moderation.isHidden(
              ReportTargetType.chatMessage,
              message.messageId,
            );
        return Column(
          children: [
            if (older == null || !_sameDay(older.createdAt, message.createdAt))
              _DaySeparator(day: message.createdAt),
            if (hidden)
              Align(
                alignment: Alignment.centerLeft,
                child: ReportedContentPlaceholder(
                  onShow: () => moderation.reveal(
                    ReportTargetType.chatMessage,
                    message.messageId,
                  ),
                ),
              )
            else
              _MessageBubble(
                message: message,
                mine: mine,
                lineColor: widget.lineColor,
                onLongPress: mine
                    ? () => widget.onDelete(message)
                    : message.author == null
                    ? null
                    : () => widget.onReport(message),
              ),
          ],
        );
      },
    );
  }

  Widget _historyTop(BuildContext context) {
    final style = TextStyle(fontSize: 12, color: AppTheme.textMutedOf(context));
    if (widget.loadingOlder) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final error = widget.olderError;
    if (error != null) {
      return Column(
        children: [
          Text(error, style: style, textAlign: TextAlign.center),
          TextButton(
            onPressed: widget.onLoadOlder,
            child: Text(tr('Torna-ho a provar')),
          ),
        ],
      );
    }
    if (widget.hasOlder) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(child: Text(tr('Inici del xat'), style: style)),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.day});

  final DateTime day;

  String _label() {
    final now = DateTime.now();
    if (_sameDay(day, now)) return tr('Avui');
    if (_sameDay(day, now.subtract(const Duration(days: 1)))) {
      return tr('Ahir');
    }
    return '${day.day.toString().padLeft(2, '0')}/'
        '${day.month.toString().padLeft(2, '0')}/${day.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        _label(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppTheme.textMutedOf(context),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    required this.lineColor,
    this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;
  final Color lineColor;

  /// Només als missatges propis: esborrar-los.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final time =
        '${message.createdAt.hour.toString().padLeft(2, '0')}:'
        '${message.createdAt.minute.toString().padLeft(2, '0')}';
    final background = mine
        ? ownBubbleColor(context)
        : AppTheme.surfaceOf(context);
    final foreground = mine ? Colors.white : AppTheme.textPrimaryOf(context);
    // L'hora dels propis, una mica més opaca que white70 perquè es llegeixi
    // bé sobre el blau del mode fosc.
    final secondary = mine
        ? Colors.white.withValues(alpha: 0.85)
        : AppTheme.textSecondaryOf(context);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
              border: mine
                  ? null
                  : Border.all(color: AppTheme.borderOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!mine) _AuthorName(message: message, lineColor: lineColor),
                Text(
                  message.content,
                  style: TextStyle(fontSize: 15, color: foreground),
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    time,
                    style: TextStyle(fontSize: 11, color: secondary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Camp per escriure i botó d'enviar.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.error,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final String? error;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceOf(context),
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, left: 4),
                  child: Text(
                    error!,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.errorOf(context, Colors.red.shade400),
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('chat-input'),
                      controller: controller,
                      enabled: !sending,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: chatMessageMaxLength,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSend(),
                      decoration: InputDecoration(
                        hintText: tr('Escriu com va la línia…'),
                        counterText: '',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => IconButton.filled(
                      tooltip: tr('Envia'),
                      onPressed: sending || controller.text.trim().isEmpty
                          ? null
                          : onSend,
                      icon: sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sense sessió es pot llegir però no escriure.
class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceOf(context),
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('Inicia sessió per escriure al xat.'),
                  style: TextStyle(color: AppTheme.textSecondaryOf(context)),
                ),
              ),
              FilledButton(
                onPressed: onSignIn,
                child: Text(tr('Inicia sessió')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppTheme.textMutedOf(context)),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondaryOf(context)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Nom de qui ha escrit el missatge. Tocant-lo s'obre el seu perfil.
class _AuthorName extends StatelessWidget {
  const _AuthorName({required this.message, required this.lineColor});

  final ChatMessage message;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    final author = message.author;
    final hasName = author != null && author.name.isNotEmpty;
    final name = Text(
      hasName ? author.name : tr('Usuari eliminat'),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: AppTheme.navyOf(context, lineColor),
      ),
    );
    if (!hasName) {
      return Padding(padding: const EdgeInsets.only(bottom: 2), child: name);
    }
    return Semantics(
      button: true,
      label: tr('Veure el perfil de {0}', [author.name]),
      excludeSemantics: true,
      child: InkWell(
        key: Key('chat_author_${message.messageId}'),
        borderRadius: BorderRadius.circular(4),
        onTap: () => PublicProfileScreen.open(
          context,
          userId: author.userId,
          name: author.name,
        ),
        child: Padding(padding: const EdgeInsets.only(bottom: 2), child: name),
      ),
    );
  }
}
