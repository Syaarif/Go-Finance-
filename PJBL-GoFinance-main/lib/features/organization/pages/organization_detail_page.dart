import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/pages/expense_detail_page.dart';
import 'package:go_finance/features/organization/pages/organization_chat_page.dart';
import 'package:go_finance/features/organization/pages/rab_editor_page.dart';
import 'package:go_finance/features/organization/pages/request_expense_page.dart';
import 'package:go_finance/features/organization/pages/treasury_deposit_sheet.dart';
import 'package:go_finance/features/organization/pages/treasury_history_page.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';
import 'package:go_finance/features/organization/widgets/org_widgets.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';

/// Dashboard grup organisasi (desain A04): kartu Celengan Bersama,
/// tombol RBAC, dan tab Pengeluaran / RAB Kegiatan / Anggota.
class OrganizationDetailPage extends StatefulWidget {
  final String orgId;
  final OrganizationModel? initial;

  /// `true` bila dibuka System Admin untuk melihat isi grup (hanya-baca).
  final bool oversight;

  const OrganizationDetailPage({
    super.key,
    required this.orgId,
    this.initial,
    this.oversight = false,
  });

  @override
  State<OrganizationDetailPage> createState() => _OrganizationDetailPageState();
}

class _OrganizationDetailPageState extends State<OrganizationDetailPage> {
  int _tab = 0;
  bool _firstLoad = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    await context.read<OrganizationProvider>().loadAll(widget.orgId);
    if (mounted) setState(() => _firstLoad = false);
  }

  OrganizationModel _org(OrganizationProvider p) =>
      p.detailOf(widget.orgId)?.organization ??
      p.organizations.where((o) => o.id == widget.orgId).firstOrNull ??
      widget.initial ??
      OrganizationModel(id: widget.orgId, name: 'Organisasi');

  Future<void> _openDeposit(OrganizationModel org) async {
    final ok = await showTreasuryDepositSheet(
      context,
      orgId: org.id,
      orgName: org.name,
      currentBalance: org.treasuryBalance,
    );
    if (ok == true && mounted) {
      showGfSnack(context, 'Saldo kas berhasil ditambahkan.');
    }
  }

  Future<void> _openRequestExpense(OrganizationModel org) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => RequestExpensePage(
        orgId: org.id,
        currentBalance: org.treasuryBalance,
      ),
    ));
    if (ok == true && mounted) {
      setState(() => _tab = 0);
      showGfSnack(context, 'Pengajuan terkirim ke Admin Grup.');
    }
  }

  void _openChat(OrganizationModel org) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => OrganizationChatPage(orgId: org.id, initial: org),
    ));
  }

  void _openHistory() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TreasuryHistoryPage(orgId: widget.orgId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrganizationProvider>();
    final org = _org(provider);
    final detail = provider.detailOf(widget.orgId);
    final role =
        widget.oversight ? OrgRoles.systemAdmin : provider.roleIn(widget.orgId);
    final isAdmin = OrgPermissions.isAdmin(role);
    final isOversight = OrgPermissions.isOversight(role);
    final unread = provider.organizations
            .where((o) => o.id == widget.orgId)
            .firstOrNull
            ?.unreadChatCount ??
        0;
    final pendingCount = provider.pendingExpenseCount(widget.orgId);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: org.name,
        badge: GfStatusBadge(
          label: isOversight
              ? 'PENGAWASAN'
              : isAdmin
                  ? 'ADMIN'
                  : 'ANGGOTA',
          tone: isOversight
              ? GfTone.info
              : isAdmin
                  ? GfTone.success
                  : GfTone.neutral,
        ),
        actions: [
          if (org.isActive)
            _ChatIconButton(unread: unread, onTap: () => _openChat(org)),
          IconButton(
            tooltip: 'Muat ulang',
            icon: Icon(Icons.refresh_rounded, color: context.colors.primaryText),
            onPressed: _refresh,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: context.colors.primary,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
            children: [
              _TreasuryCard(
                org: org,
                totalIn: detail?.totalIn ?? org.totalDeposit,
                totalOut: detail?.totalOut ?? org.totalExpense,
                memberCount: detail?.members.length ?? org.memberCount,
                onHistory: _openHistory,
              ),
              const SizedBox(height: AppSpacing.md),
              if (isOversight) ...[
                const GfInfoBanner(
                  tone: GfTone.info,
                  icon: Icons.visibility_outlined,
                  text:
                      'Mode pengawasan System Admin: kamu melihat seluruh isi grup tanpa bisa mengubah data.',
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Row(
                children: [
                  if (OrgPermissions.canDeposit(role)) ...[
                    Expanded(
                      child: GfButton(
                        label: 'Isi Saldo',
                        icon: Icons.add_rounded,
                        height: 44,
                        onPressed: () => _openDeposit(org),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  if (OrgPermissions.canRequestExpense(role))
                    Expanded(
                      child: GfButton(
                        label: 'Ajukan Pengeluaran',
                        icon: Icons.remove_rounded,
                        height: 44,
                        style: isAdmin
                            ? GfButtonStyle.outlined
                            : GfButtonStyle.primary,
                        onPressed: () => _openRequestExpense(org),
                      ),
                    ),
                  if (!isAdmin) ...[
                    if (OrgPermissions.canRequestExpense(role))
                      const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: GfButton(
                        label: 'Riwayat Kas',
                        icon: Icons.receipt_long_outlined,
                        height: 44,
                        style: GfButtonStyle.outlined,
                        onPressed: _openHistory,
                      ),
                    ),
                  ],
                ],
              ),
              if (org.isActive) ...[
                const SizedBox(height: AppSpacing.md),
                _ChatEntryCard(
                  unread: unread,
                  memberCount: detail?.members.length ?? org.memberCount,
                  readOnly: isOversight,
                  onTap: () => _openChat(org),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              _PillTabs(
                index: _tab,
                labels: const ['Pengeluaran', 'RAB Kegiatan', 'Anggota'],
                badges: [pendingCount, 0, 0],
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_firstLoad && detail == null)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.section),
                  child: Center(
                    child: CircularProgressIndicator(
                        color: context.colors.primary),
                  ),
                )
              else
                switch (_tab) {
                  0 => _ExpensesTab(orgId: widget.orgId, role: role),
                  1 => _RabTab(orgId: widget.orgId, role: role),
                  _ => _MembersTab(
                      orgId: widget.orgId,
                      role: role,
                      members: detail?.members ?? const [],
                    ),
                },
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatIconButton extends StatelessWidget {
  final int unread;
  final VoidCallback onTap;
  const _ChatIconButton({required this.unread, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Chat Grup',
      onPressed: onTap,
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: context.colors.negative,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: Icon(Icons.forum_outlined, color: context.colors.primaryText),
      ),
    );
  }
}

/// Pintu masuk Chat Grup di dashboard organisasi.
class _ChatEntryCard extends StatelessWidget {
  final int unread;
  final int memberCount;
  final bool readOnly;
  final VoidCallback onTap;

  const _ChatEntryCard({
    required this.unread,
    required this.memberCount,
    required this.readOnly,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = readOnly
        ? 'Lihat percakapan anggota (hanya-baca)'
        : unread > 0
            ? '$unread pesan baru dari anggota'
            : 'Diskusi kegiatan, kas & RAB bersama $memberCount anggota';
    return GfCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: context.colors.softSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Icon(Icons.forum_rounded,
                color: context.colors.primaryText, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Chat Grup',
                    style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary, fontSize: 14)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                    color: unread > 0 && !readOnly
                        ? context.colors.primaryText
                        : context.colors.mutedText,
                    fontSize: 11.5,
                    fontWeight:
                        unread > 0 ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          if (unread > 0)
            Container(
              margin: const EdgeInsets.only(left: AppSpacing.sm),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: context.colors.negative,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(unread > 99 ? '99+' : '$unread',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
            ),
          Icon(Icons.chevron_right_rounded, color: context.colors.mutedText),
        ],
      ),
    );
  }
}

class _TreasuryCard extends StatelessWidget {
  final OrganizationModel org;
  final double totalIn;
  final double totalOut;
  final int memberCount;
  final VoidCallback onHistory;

  const _TreasuryCard({
    required this.org,
    required this.totalIn,
    required this.totalOut,
    required this.memberCount,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    const white70 = Color(0xB3FFFFFF);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.deepGreen,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2E7D32), Color(0xFF1B5E20)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'CELENGAN BERSAMA',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                    color: white70,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    fontSize: 10.5,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$memberCount Anggota',
                  style: AppTextStyles.footnote.copyWith(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: onHistory,
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.history_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupiah(org.treasuryBalance),
              style: AppTextStyles.pageTitle.copyWith(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            'Saldo Kas Organisasi',
            style: AppTextStyles.footnote.copyWith(color: white70, fontSize: 11),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _metric('Total Pemasukan',
                    formatRupiah(totalIn, signed: true), white70),
              ),
              Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withValues(alpha: 0.18)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _metric('Total Pengeluaran',
                    formatRupiah(totalOut, signed: true, positive: false),
                    white70),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, Color muted) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(color: muted, fontSize: 10)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: AppTextStyles.billAmount
                    .copyWith(color: Colors.white, fontSize: 13)),
          ),
        ],
      );
}

class _PillTabs extends StatelessWidget {
  final int index;
  final List<String> labels;
  final List<int> badges;
  final ValueChanged<int> onChanged;

  const _PillTabs({
    required this.index,
    required this.labels,
    required this.badges,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final selected = i == index;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? context.colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.footnote.copyWith(
                          color: selected
                              ? Colors.white
                              : context.colors.mutedText,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (badges[i] > 0) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white
                              : context.colors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${badges[i]}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? context.colors.primaryText
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ─────────────────────────── Tab Pengeluaran ───────────────────────────

class _ExpensesTab extends StatelessWidget {
  final String orgId;
  final String role;
  const _ExpensesTab({required this.orgId, required this.role});

  Future<void> _quickReview(
      BuildContext context, OrgExpense e, bool approve) async {
    final provider = context.read<OrganizationProvider>();
    String note = '';
    if (approve) {
      final ok = await showGfConfirmDialog(
        context,
        title: 'Setujui Pengeluaran?',
        message:
            '${formatRupiah(e.amount)} akan dipotong dari saldo kas untuk "${e.description}".',
        confirmLabel: 'Setujui',
      );
      if (!ok) return;
    } else {
      final reason = await showGfReasonDialog(
        context,
        title: 'Tolak Pengeluaran',
        hint: 'Tulis alasan penolakan untuk pemohon…',
        confirmLabel: 'Tolak',
        danger: true,
      );
      if (reason == null) return;
      note = reason;
    }
    final ok = await provider.respondExpense(
      orgId: orgId,
      expense: e,
      approve: approve,
      reviewNote: note,
    );
    if (!context.mounted) return;
    showGfSnack(
      context,
      ok
          ? (approve ? 'Pengeluaran disetujui.' : 'Pengeluaran ditolak.')
          : (provider.error ?? 'Gagal memproses.'),
      error: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrganizationProvider>();
    final expenses = provider.expensesOf(orgId);
    if (expenses.isEmpty) {
      return const GfEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Belum ada pengajuan',
        subtitle: 'Pengajuan pengeluaran kas dari anggota akan tampil di sini.',
      );
    }
    final waiting = expenses
        .where((e) =>
            e.status == ExpenseStatus.pending ||
            e.status == ExpenseStatus.undoPending)
        .toList();
    final others = expenses.where((e) => !waiting.contains(e)).toList();

    Widget card(OrgExpense e) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: ExpenseCard(
            expense: e,
            showAdminActions: OrgPermissions.canReviewExpense(role, e),
            busy: provider.isBusy('expense_${e.id}'),
            onApprove: () => _quickReview(context, e, true),
            onReject: () => _quickReview(context, e, false),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ExpenseDetailPage(orgId: orgId, expenseId: e.id),
            )),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (waiting.isNotEmpty) ...[
          GfSectionLabel('Menunggu Persetujuan',
              trailing: Text('${waiting.length}',
                  style: TextStyle(
                      color: context.colors.primaryText,
                      fontWeight: FontWeight.w700,
                      fontSize: 12))),
          ...waiting.map(card),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (others.isNotEmpty) ...[
          const GfSectionLabel('Riwayat Pengajuan'),
          ...others.map(card),
        ],
      ],
    );
  }
}

// ─────────────────────────── Tab RAB ───────────────────────────

class _RabTab extends StatelessWidget {
  final String orgId;
  final String role;
  const _RabTab({required this.orgId, required this.role});

  Future<void> _create(BuildContext context) async {
    final created = await showCreateRabDialog(context, orgId: orgId);
    if (created != null && context.mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => RabEditorPage(orgId: orgId, rabId: created),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rabs = context.watch<OrganizationProvider>().rabsOf(orgId);
    final isAdmin = OrgPermissions.canCreateRab(role);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rabs.isEmpty)
          GfEmptyState(
            icon: Icons.table_chart_outlined,
            title: 'Belum ada RAB kegiatan',
            subtitle: isAdmin
                ? 'Buat Rencana Anggaran Biaya untuk kegiatan organisasi.'
                : 'Admin Grup belum membuat RAB kegiatan.',
          )
        else
          for (final r in rabs) ...[
            GfCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RabEditorPage(orgId: orgId, rabId: r.id),
              )),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.colors.softSurface,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Icon(Icons.table_chart_outlined,
                        color: context.colors.primaryText, size: 20),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.eventName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.billName.copyWith(
                            color: context.colors.textPrimary,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          '${formatGfDate(r.eventDate)} • ${formatRupiah(r.totalBudget)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  GfStatusBadge(
                    label: r.isFinalized ? 'FINAL' : 'DRAFT',
                    tone: r.isFinalized ? GfTone.success : GfTone.warning,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        if (isAdmin) ...[
          const SizedBox(height: AppSpacing.sm),
          GfButton(
            label: 'Buat RAB Kegiatan',
            icon: Icons.add_rounded,
            height: 44,
            style: GfButtonStyle.outlined,
            onPressed: () => _create(context),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────── Tab Anggota ───────────────────────────

class _MembersTab extends StatelessWidget {
  final String orgId;
  final String role;
  final List<OrgMember> members;

  const _MembersTab({
    required this.orgId,
    required this.role,
    required this.members,
  });

  Future<void> _addMember(BuildContext context) async {
    final social = context.read<SocialProvider>();
    final memberIds = members.map((m) => m.userId).toSet();
    final memberEmails =
        members.map((m) => m.email.toLowerCase()).where((e) => e.isNotEmpty).toSet();
    final candidates = social.friends
        .where((f) =>
            !memberIds.contains(f.id) &&
            !memberEmails.contains(f.email.toLowerCase()))
        .toList();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
      ),
      builder: (_) => _AddMemberSheet(orgId: orgId, candidates: candidates),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canManage = OrgPermissions.canManageMembers(role);
    final sorted = [...members]..sort((a, b) {
        if (a.isGroupAdmin != b.isGroupAdmin) return a.isGroupAdmin ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canManage) ...[
          GfButton(
            label: 'Tambah Anggota',
            icon: Icons.person_add_alt_1_rounded,
            height: 44,
            style: GfButtonStyle.outlined,
            onPressed: () => _addMember(context),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (sorted.isEmpty)
          const GfEmptyState(
            icon: Icons.group_outlined,
            title: 'Belum ada anggota',
          )
        else
          GfCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Column(
              children: [
                for (var i = 0; i < sorted.length; i++) ...[
                  ListTile(
                    dense: true,
                    leading: GfAvatar(initials: sorted[i].initials, size: 36),
                    title: Text(
                      sorted[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: sorted[i].email.isEmpty
                        ? null
                        : Text(
                            sorted[i].email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText,
                              fontSize: 11,
                            ),
                          ),
                    trailing: GfStatusBadge(
                      label: OrgRoles.label(sorted[i].role),
                      tone: sorted[i].isGroupAdmin
                          ? GfTone.success
                          : GfTone.neutral,
                    ),
                  ),
                  if (i != sorted.length - 1)
                    Divider(height: 1, color: context.colors.border),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AddMemberSheet extends StatefulWidget {
  final String orgId;
  final List<AppUserProfile> candidates;
  const _AddMemberSheet({required this.orgId, required this.candidates});

  @override
  State<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends State<_AddMemberSheet> {
  String? _submittingId;
  final Set<String> _added = {};

  Future<void> _add(AppUserProfile friend) async {
    if (_submittingId != null) return;
    setState(() => _submittingId = friend.id);
    final provider = context.read<OrganizationProvider>();
    final ok = await provider.addMember(orgId: widget.orgId, userId: friend.id);
    if (!mounted) return;
    setState(() {
      _submittingId = null;
      if (ok) _added.add(friend.id);
    });
    showGfSnack(
      context,
      ok
          ? '${friend.name} ditambahkan ke grup.'
          : (provider.error ?? 'Gagal menambah anggota.'),
      error: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal),
              child: Text(
                'Tambah Anggota dari Teman',
                style: AppTextStyles.sheetTitle
                    .copyWith(color: context.colors.textPrimary),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: widget.candidates.isEmpty
                  ? const GfEmptyState(
                      icon: Icons.person_search_outlined,
                      title: 'Tidak ada teman yang bisa ditambahkan',
                      subtitle:
                          'Semua temanmu sudah menjadi anggota, atau kamu belum punya teman di Go Finance.',
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: widget.candidates.length,
                      itemBuilder: (_, i) {
                        final f = widget.candidates[i];
                        final added = _added.contains(f.id);
                        final busy = _submittingId == f.id;
                        return ListTile(
                          leading: GfAvatar(initials: f.initials, size: 36),
                          title: Text(f.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.billName.copyWith(
                                  color: context.colors.textPrimary)),
                          subtitle: Text(f.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.footnote.copyWith(
                                  color: context.colors.mutedText)),
                          trailing: SizedBox(
                            width: 96,
                            child: GfButton(
                              label: added ? 'Ditambah' : 'Tambah',
                              height: 34,
                              loading: busy,
                              style: added
                                  ? GfButtonStyle.outlined
                                  : GfButtonStyle.primary,
                              onPressed: added || _submittingId != null
                                  ? null
                                  : () => _add(f),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}
