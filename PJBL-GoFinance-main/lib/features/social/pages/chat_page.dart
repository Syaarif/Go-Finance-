import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';
import 'package:go_finance/features/social/pages/friends_page.dart';
import 'package:go_finance/features/social/pages/shared_savings_page.dart';
import 'package:go_finance/features/social/pages/peer_loans_page.dart';

/// Halaman chat persisten antara dua teman.
class ChatPage extends StatefulWidget {
  final AppUserProfile friend;
  const ChatPage({super.key, required this.friend});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _pollTimer;
  bool _isSending = false;
  bool _isLoading = true;
  bool _isPolling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadChat();
    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _loadChat(silent: true),
    );
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadChat(silent: true);
      _startPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopPolling();
    }
  }

  bool get _isNearBottom {
    if (!_scroll.hasClients) return true;
    return _scroll.position.pixels >=
        _scroll.position.maxScrollExtent - 100;
  }

  Future<void> _loadChat({bool silent = false}) async {
    if (_isPolling) return;
    _isPolling = true;
    final shouldScroll = !silent || _isNearBottom;
    if (!silent && mounted) setState(() => _isLoading = true);
    try {
      final hasNew = await context.read<SocialProvider>().loadChat(
            widget.friend.id,
            incremental: silent,
          );
      if (hasNew && shouldScroll) {
        _scrollToBottom();
      }
    } finally {
      _isPolling = false;
      if (!silent && mounted) {
        setState(() => _isLoading = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final msg = _ctrl.text.trim();
    if (msg.isEmpty || _isSending) return;
    _ctrl.clear();
    setState(() => _isSending = true);
    try {
      await context
          .read<SocialProvider>()
          .sendMessage(friendId: widget.friend.id, message: msg);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      _ctrl.text = msg;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: context.colors.negative,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  void dispose() {
    _stopPolling();
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages =
        context.watch<SocialProvider>().messagesFor(widget.friend.id);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded,
              color: context.colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            _MiniAvatar(initials: widget.friend.initials),
            const SizedBox(width: AppSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.friend.name,
                  style: AppTextStyles.billName.copyWith(
                      color: context.colors.textPrimary, fontSize: 15),
                ),
                Text('Teman',
                    style: AppTextStyles.footnote
                        .copyWith(color: context.colors.mutedText)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang chat',
            icon: Icon(Icons.refresh_rounded,
                color: context.colors.mutedText, size: 20),
            onPressed: _isLoading ? null : _loadChat,
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded,
                color: context.colors.mutedText),
            color: context.colors.surface,
            onSelected: (val) async {
              if (val == 'savings') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      CreateSharedSavingPage(friend: widget.friend),
                ));
              } else if (val == 'loan') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      CreatePeerLoanPage(friend: widget.friend),
                ));
              } else if (val == 'view_loans') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const PeerLoansPage(),
                ));
              } else if (val == 'unfriend') {
                final ok = await confirmAndUnfriend(context, widget.friend);
                if (ok && context.mounted) {
                  Navigator.of(context).pop();
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'savings',
                child: Row(children: [
                  Icon(Icons.savings_rounded,
                      color: context.colors.primaryText, size: 18),
                  const SizedBox(width: 8),
                  Text('Tabungan Bersama',
                      style: AppTextStyles.inputText.copyWith(
                          color: context.colors.textPrimary)),
                ]),
              ),
              PopupMenuItem(
                value: 'loan',
                child: Row(children: [
                  Icon(Icons.handshake_outlined,
                      color: context.colors.info, size: 18),
                  const SizedBox(width: 8),
                  Text('Pinjamkan Uang',
                      style: AppTextStyles.inputText.copyWith(
                          color: context.colors.textPrimary)),
                ]),
              ),
              PopupMenuItem(
                value: 'view_loans',
                child: Row(children: [
                  Icon(Icons.receipt_long_rounded,
                      color: context.colors.warning, size: 18),
                  const SizedBox(width: 8),
                  Text('Lihat Pinjaman',
                      style: AppTextStyles.inputText.copyWith(
                          color: context.colors.textPrimary)),
                ]),
              ),
              PopupMenuItem(
                value: 'unfriend',
                child: Row(children: [
                  Icon(Icons.person_remove_outlined,
                      color: context.colors.negative, size: 18),
                  const SizedBox(width: 8),
                  Text('Hapus Teman',
                      style: AppTextStyles.inputText.copyWith(
                          color: context.colors.negative)),
                ]),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
              height: 1, color: context.colors.border),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                        color: context.colors.primary))
                : messages.isEmpty
                    ? Center(
                        child: Text(
                          'Mulai percakapan dengan ${widget.friend.name} 👋',
                          style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.pageHorizontal,
                            AppSpacing.md,
                            AppSpacing.pageHorizontal,
                            AppSpacing.sm),
                        itemCount: messages.length,
                        itemBuilder: (ctx, i) {
                          final msg = messages[i];
                          return _ChatBubble(
                            msg: msg,
                            showDate: i == 0 ||
                                !_sameDay(messages[i - 1].createdAt,
                                    msg.createdAt),
                          );
                        },
                      ),
          ),
          _ChatInputBar(
            controller: _ctrl,
            isSending: _isSending,
            onSend: _send,
          ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _ChatBubble extends StatelessWidget {
  final ChatMessageModel msg;
  final bool showDate;
  const _ChatBubble({required this.msg, required this.showDate});

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('HH:mm').format(msg.createdAt);
    final dateStr = DateFormat('d MMM', 'id').format(msg.createdAt);

    return Column(
      children: [
        if (showDate)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(dateStr,
                style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText)),
          ),
        Align(
          alignment:
              msg.isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.72),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              color: msg.isMine
                  ? context.colors.primary
                  : context.colors.surface,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(msg.isMine ? 16 : 4),
                bottomRight: Radius.circular(msg.isMine ? 4 : 16),
              ),
              border: msg.isMine
                  ? null
                  : Border.all(
                      color: context.colors.border,
                      width: AppSpacing.borderThin),
              boxShadow: [
                BoxShadow(
                    color: context.colors.cardShadow,
                    blurRadius: 4,
                    offset: const Offset(0, 1)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (msg.type != ChatMessageType.text)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        msg.type == ChatMessageType.savingInvite
                            ? Icons.savings_rounded
                            : Icons.handshake_outlined,
                        size: 14,
                        color: msg.isMine
                            ? Colors.white.withValues(alpha: 0.8)
                            : context.colors.primaryText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        msg.type == ChatMessageType.savingInvite
                            ? 'Tabungan Bersama'
                            : 'Info Pinjaman',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: msg.isMine
                              ? Colors.white.withValues(alpha: 0.8)
                              : context.colors.primaryText,
                        ),
                      ),
                    ],
                  ),
                if (msg.type != ChatMessageType.text)
                  const SizedBox(height: 4),
                Text(
                  msg.message,
                  style: TextStyle(
                    color: msg.isMine
                        ? Colors.white
                        : context.colors.textPrimary,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeStr,
                  style: TextStyle(
                    color: msg.isMine
                        ? Colors.white.withValues(alpha: 0.65)
                        : context.colors.mutedText,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;
  const _ChatInputBar(
      {required this.controller,
      required this.isSending,
      required this.onSend});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(
              top: BorderSide(
                  color: context.colors.border,
                  width: AppSpacing.borderThin)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: context.colors.canvas,
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusCard),
                  border: Border.all(
                      color: context.colors.border,
                      width: AppSpacing.borderThin),
                ),
                child: TextField(
                  controller: controller,
                  maxLines: null,
                  textInputAction: TextInputAction.newline,
                  style: AppTextStyles.inputText.copyWith(
                      color: context.colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Ketik pesan…',
                    hintStyle: AppTextStyles.inputText.copyWith(
                        color: context.colors.mutedText),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            GestureDetector(
              onTap: isSending ? null : onSend,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded,
                        color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniAvatar extends StatelessWidget {
  final String initials;
  const _MiniAvatar({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: context.colors.brandBg,
        shape: BoxShape.circle,
        border: Border.all(
            color: context.colors.primary.withValues(alpha: 0.3),
            width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(initials,
          style: TextStyle(
              color: context.colors.primaryText,
              fontWeight: FontWeight.bold,
              fontSize: 13)),
    );
  }
}
