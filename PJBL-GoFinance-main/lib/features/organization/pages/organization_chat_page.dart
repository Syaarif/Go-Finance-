import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/pages/expense_detail_page.dart';
import 'package:go_finance/features/organization/pages/rab_editor_page.dart';
import 'package:go_finance/features/organization/pages/request_expense_page.dart';
import 'package:go_finance/features/organization/pages/treasury_history_page.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

/// Chat grup organisasi: diskusi anggota + kartu aktivitas kas & RAB otomatis.
class OrganizationChatPage extends StatefulWidget {
  final String orgId;
  final OrganizationModel? initial;

  /// Interval polling pesan baru (dapat diperpendek di pengujian).
  final Duration pollInterval;

  const OrganizationChatPage({
    super.key,
    required this.orgId,
    this.initial,
    this.pollInterval = const Duration(seconds: 3),
  });

  @override
  State<OrganizationChatPage> createState() => _OrganizationChatPageState();
}

class _OrganizationChatPageState extends State<OrganizationChatPage>
    with WidgetsBindingObserver {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  bool _loading = true;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ctrl.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialLoad());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  OrganizationProvider get _p => context.read<OrganizationProvider>();

  Future<void> _initialLoad() async {
    final p = _p;
    if (p.detailOf(widget.orgId) == null) {
      unawaited(p.loadDetail(widget.orgId));
    }
    await p.loadChat(widget.orgId);
    if (!mounted) return;
    setState(() => _loading = false);
    _jumpToBottom();
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(widget.pollInterval, (_) => _refresh());
  }

  Future<void> _refresh() async {
    if (_polling || _loading || !mounted) return;
    _polling = true;
    final stick = _isNearBottom;
    try {
      final hasNew = await _p.loadChat(widget.orgId, incremental: true);
      if (hasNew && stick) _animateToBottom();
    } finally {
      _polling = false;
    }
  }

  bool get _isNearBottom {
    if (!_scroll.hasClients) return true;
    return _scroll.position.pixels >= _scroll.position.maxScrollExtent - 120;
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _animateToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    _animateToBottom();
    final p = _p;
    final ok = await p.sendChat(orgId: widget.orgId, message: text);
    if (!mounted) return;
    if (!ok) {
      showGfSnack(context, p.error ?? 'Pesan gagal terkirim.', error: true);
    }
    _animateToBottom();
  }

  Future<void> _onFailedTap(OrgChatMessage m) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.refresh_rounded,
                  color: ctx.colors.primaryText),
              title: const Text('Kirim ulang'),
              onTap: () => Navigator.of(ctx).pop('retry'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded,
                  color: ctx.colors.negative),
              title: Text('Hapus pesan',
                  style: TextStyle(color: ctx.colors.negative)),
              onTap: () => Navigator.of(ctx).pop('discard'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final p = _p;
    if (action == 'discard') {
      p.discardFailedChat(widget.orgId, m.id);
      return;
    }
    final ok = await p.sendChat(
        orgId: widget.orgId, message: m.message, retryLocalId: m.id);
    if (!mounted) return;
    if (!ok) {
      showGfSnack(context, p.error ?? 'Pesan gagal terkirim.', error: true);
    }
  }

  void _openActivity(OrgChatMessage m) {
    if (m.expenseId != null) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            ExpenseDetailPage(orgId: widget.orgId, expenseId: m.expenseId!),
      ));
    } else if (m.rabId != null) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => RabEditorPage(orgId: widget.orgId, rabId: m.rabId!),
      ));
    } else if (m.kind == 'deposit') {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TreasuryHistoryPage(orgId: widget.orgId),
      ));
    }
  }

  Future<void> _openActions(OrganizationModel org) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ActionTile(
                icon: Icons.receipt_long_rounded,
                title: 'Ajukan Pengeluaran',
                subtitle: 'Kirim pengajuan kas dengan foto struk',
                onTap: () => Navigator.of(ctx).pop('expense'),
              ),
              _ActionTile(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Riwayat Kas',
                subtitle: 'Lihat semua mutasi celengan bersama',
                onTap: () => Navigator.of(ctx).pop('history'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'expense') {
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => RequestExpensePage(
            orgId: org.id, currentBalance: org.treasuryBalance),
      ));
      if (ok == true && mounted) {
        await _refresh();
        _animateToBottom();
      }
    } else {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TreasuryHistoryPage(orgId: org.id),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<OrganizationProvider>();
    final org = p.detailOf(widget.orgId)?.organization ??
        p.organizations.where((o) => o.id == widget.orgId).firstOrNull ??
        widget.initial ??
        OrganizationModel(id: widget.orgId, name: 'Grup');
    final role = p.roleIn(widget.orgId);
    final canChat = OrgPermissions.canChat(role) && org.isActive;
    final messages = p.chatOf(widget.orgId);
    final memberCount =
        p.detailOf(widget.orgId)?.members.length ?? org.memberCount;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded,
              color: context.colors.textPrimary),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2E7D32), Color(0xFF1B5E20)],
                ),
              ),
              alignment: Alignment.center,
              child: Text(org.initials,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13)),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(org.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary, fontSize: 15)),
                  Text(
                    memberCount > 0
                        ? '$memberCount anggota • Chat Grup'
                        : 'Chat Grup',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: Icon(Icons.refresh_rounded,
                color: context.colors.mutedText, size: 20),
            onPressed: _loading
                ? null
                : () async {
                    await p.loadChat(widget.orgId);
                    _animateToBottom();
                  },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: context.colors.border),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading && messages.isEmpty
                ? Center(
                    child: CircularProgressIndicator(
                        color: context.colors.primary))
                : messages.isEmpty
                    ? _EmptyChat(
                        orgName: org.name,
                        error: p.error,
                        onRetry: () => p.loadChat(widget.orgId),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md, AppSpacing.md, AppSpacing.md,
                            AppSpacing.sm),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = messages[i];
                          final prev = i > 0 ? messages[i - 1] : null;
                          final next =
                              i < messages.length - 1 ? messages[i + 1] : null;
                          final newDay =
                              prev == null || !_sameDay(prev.createdAt, m.createdAt);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (newDay) _DateDivider(date: m.createdAt),
                              if (m.isSystem)
                                _ActivityCard(
                                  message: m,
                                  onTap: (m.expenseId != null ||
                                          m.rabId != null ||
                                          m.kind == 'deposit')
                                      ? () => _openActivity(m)
                                      : null,
                                )
                              else
                                _Bubble(
                                  message: m,
                                  firstInGroup: newDay || !_sameSender(prev, m),
                                  lastInGroup: next == null ||
                                      !_sameSender(m, next) ||
                                      !_sameDay(m.createdAt, next.createdAt),
                                  onFailedTap: () => _onFailedTap(m),
                                ),
                            ],
                          );
                        },
                      ),
          ),
          if (canChat)
            _Composer(
              controller: _ctrl,
              onSend: _send,
              onPlus: () => _openActions(org),
            )
          else
            _ReadOnlyBar(
              text: OrgPermissions.isOversight(role)
                  ? 'Mode pengawasan System Admin — chat hanya dapat dibaca.'
                  : 'Chat aktif setelah grup disetujui System Admin.',
            ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _sameSender(OrgChatMessage? a, OrgChatMessage b) {
    if (a == null || a.isSystem || b.isSystem) return false;
    if (a.isMine != b.isMine) return false;
    if (!a.isMine && a.senderUserId != b.senderUserId) return false;
    return b.createdAt.difference(a.createdAt).inMinutes.abs() < 5;
  }
}

class _DateDivider extends StatelessWidget {
  final DateTime date;
  const _DateDivider({required this.date});

  String _label() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Hari ini';
    if (diff == 1) return 'Kemarin';
    return DateFormat('d MMMM yyyy', 'id_ID').format(date);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.colors.border),
          ),
          child: Text(_label(),
              style: AppTextStyles.footnote.copyWith(
                  color: context.colors.mutedText,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final OrgChatMessage message;
  final bool firstInGroup;
  final bool lastInGroup;
  final VoidCallback onFailedTap;

  const _Bubble({
    required this.message,
    required this.firstInGroup,
    required this.lastInGroup,
    required this.onFailedTap,
  });

  @override
  Widget build(BuildContext context) {
    final m = message;
    final mine = m.isMine;
    final maxW = MediaQuery.of(context).size.width * 0.72;
    const r = Radius.circular(16);
    const tail = Radius.circular(4);
    final radius = BorderRadius.only(
      topLeft: !mine && firstInGroup ? tail : r,
      topRight: mine && firstInGroup ? tail : r,
      bottomLeft: r,
      bottomRight: r,
    );
    final time = DateFormat('HH:mm').format(m.createdAt);

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxW),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: m.isFailed
            ? context.colors.negative.withValues(alpha: 0.12)
            : mine
                ? context.colors.primary
                : context.colors.surface,
        borderRadius: radius,
        border: mine && !m.isFailed
            ? null
            : Border.all(
                color: m.isFailed
                    ? context.colors.negative.withValues(alpha: 0.5)
                    : context.colors.border,
                width: AppSpacing.borderThin),
        boxShadow: [
          BoxShadow(
              color: context.colors.cardShadow,
              blurRadius: 3,
              offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!mine && firstInGroup)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      m.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (m.isFromGroupAdmin) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: context.colors.softSurface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('Admin',
                          style: TextStyle(
                              color: context.colors.primaryText,
                              fontSize: 9,
                              fontWeight: FontWeight.w800)),
                    ),
                  ],
                ],
              ),
            ),
          Text(
            m.message,
            style: TextStyle(
              color: mine && !m.isFailed
                  ? Colors.white
                  : context.colors.textPrimary,
              fontSize: 14,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  m.isFailed ? 'Gagal terkirim • ketuk' : time,
                  style: TextStyle(
                    color: m.isFailed
                        ? context.colors.negative
                        : mine
                            ? Colors.white.withValues(alpha: 0.7)
                            : context.colors.mutedText,
                    fontSize: 10,
                  ),
                ),
                if (mine && !m.isFailed) ...[
                  const SizedBox(width: 3),
                  Icon(
                    m.isPending
                        ? Icons.schedule_rounded
                        : Icons.done_all_rounded,
                    size: 12,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ],
                if (m.isFailed) ...[
                  const SizedBox(width: 3),
                  Icon(Icons.error_outline_rounded,
                      size: 12, color: context.colors.negative),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final avatarSlot = SizedBox(
      width: 30,
      child: !mine && lastInGroup
          ? GfAvatar(initials: m.initials, size: 28)
          : null,
    );

    return Padding(
      padding: EdgeInsets.only(
          top: firstInGroup ? AppSpacing.sm : 2, bottom: lastInGroup ? 2 : 0),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[avatarSlot, const SizedBox(width: 6)],
          Flexible(
            child: m.isFailed
                ? GestureDetector(onTap: onFailedTap, child: bubble)
                : bubble,
          ),
        ],
      ),
    );
  }
}

/// Kartu aktivitas otomatis grup (pengajuan, setoran, RAB, anggota).
class _ActivityCard extends StatelessWidget {
  final OrgChatMessage message;
  final VoidCallback? onTap;
  const _ActivityCard({required this.message, this.onTap});

  (IconData, Color) _style(BuildContext context) {
    final k = message.kind;
    if (k == 'deposit' || k == 'undo_approved') {
      return (Icons.savings_rounded, context.colors.primaryText);
    }
    if (k.startsWith('expense_rejected') || k == 'undo_rejected') {
      return (Icons.cancel_outlined, context.colors.negative);
    }
    if (k.startsWith('expense') || k.startsWith('undo')) {
      return (Icons.receipt_long_rounded, context.colors.warningText);
    }
    if (k.startsWith('rab')) {
      return (Icons.table_chart_outlined, context.colors.info);
    }
    if (k == 'member_added') {
      return (Icons.person_add_alt_1_rounded, context.colors.primaryText);
    }
    return (Icons.campaign_outlined, context.colors.primaryText);
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _style(context);
    final time = DateFormat('HH:mm').format(message.createdAt);
    return Padding(
      padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.sm, horizontal: AppSpacing.lg),
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.message,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.footnote.copyWith(
                            color: context.colors.textPrimary,
                            fontSize: 12,
                            height: 1.35),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        onTap != null ? '$time • Ketuk untuk detail' : time,
                        style: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right_rounded,
                      size: 18, color: context.colors.mutedText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onPlus;

  const _Composer({
    required this.controller,
    required this.onSend,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final canSend = controller.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm, AppSpacing.sm, AppSpacing.md, AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(
              top: BorderSide(
                  color: context.colors.border,
                  width: AppSpacing.borderThin)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Aksi grup',
              onPressed: onPlus,
              icon: Icon(Icons.add_circle_outline_rounded,
                  color: context.colors.primaryText, size: 26),
            ),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(maxHeight: 120),
                decoration: BoxDecoration(
                  color: context.colors.canvas,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                      color: context.colors.border,
                      width: AppSpacing.borderThin),
                ),
                child: TextField(
                  controller: controller,
                  maxLines: null,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppTextStyles.inputText
                      .copyWith(color: context.colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Tulis pesan ke grup…',
                    counterText: '',
                    hintStyle: AppTextStyles.inputText
                        .copyWith(color: context.colors.mutedText),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md, vertical: 10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: canSend
                    ? context.colors.primary
                    : context.colors.primary.withValues(alpha: 0.35),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                tooltip: 'Kirim',
                onPressed: canSend ? onSend : null,
                icon: const Icon(Icons.send_rounded,
                    color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyBar extends StatelessWidget {
  final String text;
  const _ReadOnlyBar({required this.text});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.border)),
        ),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined,
                size: 18, color: context.colors.mutedText),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(text,
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.mutedText, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  final String orgName;
  final String? error;
  final VoidCallback onRetry;
  const _EmptyChat(
      {required this.orgName, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return GfEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Chat gagal dimuat',
        subtitle: error,
        action: SizedBox(
          width: 160,
          child: GfButton(label: 'Coba Lagi', onPressed: onRetry),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: context.colors.softSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.forum_outlined,
                  size: 34, color: context.colors.primaryText),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Belum ada percakapan',
                style: AppTextStyles.billName.copyWith(
                    color: context.colors.textPrimary, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Sapa anggota $orgName dan diskusikan kegiatan, kas, serta RAB di sini 👋',
              textAlign: TextAlign.center,
              style: AppTextStyles.footnote
                  .copyWith(color: context.colors.mutedText, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: context.colors.softSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: Icon(icon, color: context.colors.primaryText, size: 20),
      ),
      title: Text(title,
          style: AppTextStyles.billName
              .copyWith(color: context.colors.textPrimary, fontSize: 14)),
      subtitle: Text(subtitle,
          style: AppTextStyles.footnote
              .copyWith(color: context.colors.mutedText, fontSize: 11.5)),
    );
  }
}
