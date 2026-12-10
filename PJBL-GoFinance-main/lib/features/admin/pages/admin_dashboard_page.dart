import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/full_screen_proof_viewer.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';
import 'package:go_finance/features/governance/pages/cs_report_list_page.dart';
import 'package:go_finance/features/governance/pages/cs_ticket_detail_page.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/pages/organization_detail_page.dart';
import 'package:go_finance/features/organization/widgets/org_widgets.dart';
import 'package:go_finance/screens/admin/admin_approval_screen.dart';

/// Dashboard governance System Admin (desain E01) dengan 5 tab:
/// Aktivasi User, Grup Organisasi, Sengketa Pinjaman, Pembatalan Transaksi,
/// dan CS Report — masing-masing dengan badge jumlah antrean.
class AdminDashboardPage extends StatefulWidget {
  final bool isEmbedded;
  const AdminDashboardPage({super.key, this.isEmbedded = false});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 5, vsync: this);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<GovernanceProvider>().loadOverview());
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gov = context.watch<GovernanceProvider>();
    final counts = [
      0,
      gov.pendingOrganizationCount,
      gov.openDisputeCount,
      gov.openCancellationCount,
      gov.openTicketCount,
    ];
    const labels = [
      'Aktivasi User',
      'Grup Organisasi',
      'Sengketa Pinjaman',
      'Pembatalan Transaksi',
      'CS Report',
    ];

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                  AppSpacing.md, AppSpacing.sm, 0),
              child: Row(
                children: [
                  if (!widget.isEmbedded && Navigator.of(context).canPop())
                    IconButton(
                      icon: Icon(Icons.chevron_left_rounded,
                          color: context.colors.textPrimary, size: 30),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const GfStatusBadge(
                            label: 'SYSTEM ADMIN', tone: GfTone.success),
                        const SizedBox(height: 4),
                        Text(
                          'Governance Center',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.pageTitle.copyWith(
                            color: context.colors.textPrimary,
                            fontSize: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Muat ulang antrean',
                    onPressed:
                        gov.isLoadingOverview ? null : () => gov.loadOverview(),
                    icon: gov.isLoadingOverview
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.colors.primary),
                          )
                        : Icon(Icons.refresh_rounded,
                            color: context.colors.primaryText),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                  AppSpacing.md, AppSpacing.pageHorizontal, AppSpacing.xs),
              child: Row(
                children: [
                  _StatTile(
                      value: gov.pendingOrganizationCount,
                      label: 'Pending Groups',
                      color: context.colors.primaryText,
                      onTap: () => _tab.animateTo(1)),
                  const SizedBox(width: AppSpacing.sm),
                  _StatTile(
                      value: gov.openDisputeCount,
                      label: 'Open Disputes',
                      color: context.colors.warningText,
                      onTap: () => _tab.animateTo(2)),
                  const SizedBox(width: AppSpacing.sm),
                  _StatTile(
                      value: gov.openCancellationCount,
                      label: 'Cancellations',
                      color: context.colors.negative,
                      onTap: () => _tab.animateTo(3)),
                  const SizedBox(width: AppSpacing.sm),
                  _StatTile(
                      value: gov.openTicketCount,
                      label: 'Tiket CS',
                      color: context.colors.info,
                      onTap: () => _tab.animateTo(4)),
                ],
              ),
            ),
            if (gov.error != null && !gov.isLoadingOverview)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                    AppSpacing.sm, AppSpacing.pageHorizontal, 0),
                child: GfInfoBanner(
                  tone: GfTone.danger,
                  icon: Icons.cloud_off_rounded,
                  text: gov.error!,
                ),
              ),
            TabBar(
              controller: _tab,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: context.colors.primaryText,
              unselectedLabelColor: context.colors.mutedText,
              indicatorColor: context.colors.primary,
              labelStyle: AppTextStyles.sectionAction.copyWith(fontSize: 13),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              tabs: [
                for (var i = 0; i < labels.length; i++)
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(labels[i]),
                        if (counts[i] > 0) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: context.colors.negative,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('${counts[i]}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
            Divider(height: 1, color: context.colors.border),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: const [
                  AdminApprovalScreen(isEmbedded: true),
                  _OrganizationsTab(),
                  _DisputesTab(),
                  _CancellationsTab(),
                  _CsTicketsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final int value;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _StatTile({
    required this.value,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GfCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.sm + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$value',
                style: AppTextStyles.pageTitle
                    .copyWith(color: color, fontSize: 20)),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText, fontSize: 9.5)),
          ],
        ),
      ),
    );
  }
}

/// Kerangka list antrean dengan pull-to-refresh & empty state.
class _QueueList extends StatelessWidget {
  final List<Widget> children;
  final String emptyTitle;
  final IconData emptyIcon;

  const _QueueList({
    required this.children,
    required this.emptyTitle,
    required this.emptyIcon,
  });

  @override
  Widget build(BuildContext context) {
    final gov = context.watch<GovernanceProvider>();
    return RefreshIndicator(
      color: context.colors.primary,
      onRefresh: gov.loadOverview,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
            AppSpacing.md, AppSpacing.pageHorizontal, AppSpacing.xxl),
        children: children.isEmpty
            ? [
                if (gov.isLoadingOverview)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.section),
                    child: Center(
                        child: CircularProgressIndicator(
                            color: context.colors.primary)),
                  )
                else
                  GfEmptyState(
                    icon: emptyIcon,
                    title: emptyTitle,
                    subtitle: 'Antrean bersih. Tarik ke bawah untuk memuat ulang.',
                  ),
              ]
            : [
                for (final c in children) ...[
                  c,
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
      ),
    );
  }
}

// ─────────────────────────── Tab Grup Organisasi ───────────────────────────

class _OrganizationsTab extends StatelessWidget {
  const _OrganizationsTab();

  @override
  Widget build(BuildContext context) {
    final orgs = [...context.watch<GovernanceProvider>().overview.organizations]
      ..sort((a, b) {
        if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
        return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
      });
    return _QueueList(
      emptyTitle: 'Tidak ada pengajuan grup',
      emptyIcon: Icons.groups_2_outlined,
      children: [
        for (final o in orgs)
          _QueueCard(
            title: o.name,
            subtitle:
                'Oleh: ${o.creatorName.isEmpty ? '-' : o.creatorName} • ${formatGfDate(o.createdAt)}',
            badge: GfStatusBadge(
                label: o.isPending ? 'NEW' : o.statusLabel,
                tone: organizationTone(o)),
            actionLabel: o.isPending ? 'Review' : 'Lihat',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _OrganizationReviewPage(organization: o),
            )),
          ),
      ],
    );
  }
}

class _OrganizationReviewPage extends StatefulWidget {
  final OrganizationModel organization;
  const _OrganizationReviewPage({required this.organization});

  @override
  State<_OrganizationReviewPage> createState() =>
      _OrganizationReviewPageState();
}

class _OrganizationReviewPageState extends State<_OrganizationReviewPage> {
  bool _isSubmitting = false;

  Future<void> _decide(bool approve) async {
    if (_isSubmitting) return;
    String reason = '';
    if (approve) {
      final ok = await showGfConfirmDialog(
        context,
        title: 'Setujui Grup?',
        message:
            'Grup "${widget.organization.name}" akan menjadi ACTIVE dan membuka akses fitur keuangan bagi seluruh anggota.',
        confirmLabel: 'Setujui Grup',
      );
      if (!ok) return;
    } else {
      final r = await showGfReasonDialog(
        context,
        title: 'Tolak Grup',
        hint: 'Alasan penolakan (akan dilihat pemohon)…',
        confirmLabel: 'Tolak',
        danger: true,
      );
      if (r == null) return;
      reason = r;
    }
    if (!mounted) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final ok = await gov.reviewOrganization(
      orgId: widget.organization.id,
      approve: approve,
      reason: reason,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      showGfSnack(context, approve ? 'Grup disetujui.' : 'Grup ditolak.');
      Navigator.of(context).pop();
    } else {
      showGfSnack(context, gov.error ?? 'Gagal memproses.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.organization;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: 'Review Organisasi',
        badge: GfStatusBadge(
            label: o.isPending ? 'PENDING' : o.statusLabel,
            tone: organizationTone(o)),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          children: [
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GfAvatar(initials: o.initials, size: 44),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.billName.copyWith(
                                    color: context.colors.textPrimary,
                                    fontSize: 15)),
                            const SizedBox(height: 2),
                            if (o.orgType.isNotEmpty)
                              GfStatusBadge(
                                  label: o.orgType, tone: GfTone.success),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Deskripsi Organisasi',
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(o.description.isEmpty ? '-' : o.description,
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 12.5,
                          height: 1.4)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GfSectionLabel('Informasi Pemohon'),
                  GfKeyValueRow(
                      label: 'Nama Lengkap',
                      value: o.creatorName.isEmpty ? '-' : o.creatorName),
                  GfKeyValueRow(
                      label: 'Username / Email',
                      value:
                          o.creatorUsername.isEmpty ? '-' : o.creatorUsername),
                  GfKeyValueRow(
                      label: 'Tanggal Pengajuan',
                      value: formatGfDate(o.createdAt, withTime: true)),
                  const SizedBox(height: AppSpacing.sm),
                  ProofThumbnailTile(
                    url: o.proofUrl,
                    label: 'Bukti Organisasi',
                    actionLabel: 'Buka',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GfSectionLabel('Ringkasan Grup'),
                  GfKeyValueRow(
                      label: 'Jumlah Anggota', value: '${o.memberCount}'),
                  GfKeyValueRow(
                      label: 'Saldo Kas',
                      value: formatRupiah(o.treasuryBalance),
                      boldValue: true),
                  GfKeyValueRow(
                      label: 'Total Pemasukan',
                      value: formatRupiah(o.totalDeposit)),
                  GfKeyValueRow(
                      label: 'Total Pengeluaran',
                      value: formatRupiah(o.totalExpense)),
                  const SizedBox(height: AppSpacing.sm),
                  GfButton(
                    label: 'Lihat Isi Grup',
                    icon: Icons.visibility_outlined,
                    style: GfButtonStyle.outlined,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => OrganizationDetailPage(
                          orgId: o.id,
                          initial: o,
                          oversight: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const GfInfoBanner(
              icon: Icons.shield_outlined,
              text:
                  'Menyetujui grup akan mengubah status menjadi ACTIVE dan membuka akses fitur keuangan bagi seluruh anggota.',
            ),
          ],
        ),
      ),
      bottomNavigationBar: o.isPending
          ? GfBottomBar(
              child: Row(
                children: [
                  Expanded(
                    child: GfButton(
                      label: 'Tolak',
                      style: GfButtonStyle.dangerOutlined,
                      onPressed: _isSubmitting ? null : () => _decide(false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: GfButton(
                      label: 'Setujui Grup',
                      loading: _isSubmitting,
                      onPressed: () => _decide(true),
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}

// ─────────────────────────── Tab Sengketa Pinjaman ───────────────────────────

class _DisputesTab extends StatelessWidget {
  const _DisputesTab();

  @override
  Widget build(BuildContext context) {
    final disputes = context.watch<GovernanceProvider>().overview.loanDisputes;
    return _QueueList(
      emptyTitle: 'Tidak ada sengketa pinjaman',
      emptyIcon: Icons.gavel_rounded,
      children: [
        for (final d in disputes)
          _QueueCard(
            title: '${d.code} • ${formatRupiah(d.amount)}',
            subtitle:
                '${d.borrowerName} → ${d.lenderName} • ${formatGfDate(d.disputedAt)}',
            badge: const GfStatusBadge(label: 'URGENT', tone: GfTone.danger),
            actionLabel: 'Review',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _DisputeReviewPage(dispute: d),
            )),
          ),
      ],
    );
  }
}

class _DisputeReviewPage extends StatefulWidget {
  final LoanDispute dispute;
  const _DisputeReviewPage({required this.dispute});

  @override
  State<_DisputeReviewPage> createState() => _DisputeReviewPageState();
}

class _DisputeReviewPageState extends State<_DisputeReviewPage> {
  bool _isSubmitting = false;

  Future<void> _complete() async {
    if (_isSubmitting) return;
    final ok = await showGfConfirmDialog(
      context,
      title: 'Tandai Lunas?',
      message:
          'Pinjaman ${widget.dispute.code} sebesar ${formatRupiah(widget.dispute.amount)} akan ditandai lunas secara permanen dan tercatat di audit log.',
      confirmLabel: 'Tandai Lunas',
    );
    if (!ok || !mounted) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final done = await gov.forceCompleteLoan(widget.dispute.loanId);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (done) {
      showGfSnack(context, 'Transaksi diselesaikan & ditandai lunas.');
      Navigator.of(context).pop();
    } else {
      showGfSnack(context, gov.error ?? 'Gagal memproses.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dispute;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Review Sengketa Tagihan'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          children: [
            GfCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${d.code} • TRX-${d.loanId}',
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.mutedText,
                                fontSize: 11)),
                      ),
                      const GfStatusBadge(
                          label: 'IN_PROGRESS', tone: GfTone.warning),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  GfKeyValueRow(label: 'Peminjam', value: d.borrowerName),
                  GfKeyValueRow(label: 'Pemberi Pinjaman', value: d.lenderName),
                  GfKeyValueRow(
                    label: 'Nominal Sengketa',
                    value: formatRupiah(d.amount),
                    valueColor: context.colors.primaryText,
                  ),
                  GfKeyValueRow(
                      label: 'Dilaporkan',
                      value: formatGfDate(d.disputedAt, withTime: true)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GfSectionLabel('Bukti Transfer Peminjam'),
                  ProofThumbnailTile(
                    url: d.disputeProofUrl,
                    label: 'Bukti Transfer',
                    actionLabel: 'Periksa',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const GfSectionLabel('Kronologi dari Peminjam'),
                  Text(d.disputeReason.isEmpty ? '-' : d.disputeReason,
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 12.5,
                          height: 1.4)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const GfInfoBanner(
              tone: GfTone.warning,
              icon: Icons.warning_amber_rounded,
              text:
                  'Menandai selesai akan memfinalisasi tagihan & mencatat jejak audit permanen. Pastikan bukti transfer valid.',
            ),
          ],
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Selesaikan Transaksi (Tandai Lunas)',
          loading: _isSubmitting,
          onPressed: _complete,
        ),
      ),
    );
  }
}

// ─────────────────────────── Tab Pembatalan Transaksi ───────────────────────────

class _CancellationsTab extends StatelessWidget {
  const _CancellationsTab();

  @override
  Widget build(BuildContext context) {
    final items = [
      ...context.watch<GovernanceProvider>().overview.cancellations
    ]..sort((a, b) {
        if (a.isFinal != b.isFinal) return a.isFinal ? 1 : -1;
        return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
      });
    return _QueueList(
      emptyTitle: 'Tidak ada pengajuan pembatalan',
      emptyIcon: Icons.cancel_outlined,
      children: [
        for (final c in items)
          _QueueCard(
            title: '${c.code} • ${formatRupiah(c.amount)}',
            subtitle:
                'TRX-${c.txId} • ${c.isPeerLoan ? 'Pinjaman Teman' : 'Transaksi Pribadi'} • ${formatGfDate(c.createdAt)}',
            badge: GfStatusBadge(
              label: c.isFinal
                  ? c.status.toUpperCase()
                  : c.isDualAgreed
                      ? 'DUAL AGREED'
                      : 'WAITING PARTY B',
              tone: c.isFinal
                  ? GfTone.neutral
                  : c.isDualAgreed
                      ? GfTone.success
                      : GfTone.warning,
            ),
            actionLabel: c.isFinal ? 'Detail' : 'Review',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _CancellationReviewPage(cancellation: c),
            )),
          ),
      ],
    );
  }
}

class _CancellationReviewPage extends StatefulWidget {
  final TransactionCancellation cancellation;
  const _CancellationReviewPage({required this.cancellation});

  @override
  State<_CancellationReviewPage> createState() =>
      _CancellationReviewPageState();
}

class _CancellationReviewPageState extends State<_CancellationReviewPage> {
  final _noteCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  GfTone _tone(ConsentStatus s) => switch (s) {
        ConsentStatus.agreed => GfTone.success,
        ConsentStatus.rejected => GfTone.danger,
        ConsentStatus.pending => GfTone.warning,
      };

  String _label(ConsentStatus s) => switch (s) {
        ConsentStatus.agreed => 'AGREED',
        ConsentStatus.rejected => 'REJECTED',
        ConsentStatus.pending => 'PENDING',
      };

  Future<void> _decide(bool approve) async {
    if (_isSubmitting) return;
    final ok = await showGfConfirmDialog(
      context,
      title: approve ? 'Konfirmasi Pembatalan?' : 'Tolak Pembatalan?',
      message: approve
          ? 'Transaksi akan dibatalkan permanen (CANCELLED_BY_ADMIN) dan tercatat di audit log.'
          : 'Transaksi tetap berlaku dan pengajuan pembatalan ditutup.',
      confirmLabel: approve ? 'Konfirmasi Batalkan' : 'Tolak',
      danger: !approve,
    );
    if (!ok || !mounted) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final done = await gov.confirmCancellation(
      cancellation: widget.cancellation,
      approve: approve,
      adminNote: _noteCtrl.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (done) {
      showGfSnack(context,
          approve ? 'Transaksi dibatalkan.' : 'Pengajuan pembatalan ditolak.');
      Navigator.of(context).pop();
    } else {
      showGfSnack(context, gov.error ?? 'Gagal memproses.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cancellation;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Review Pembatalan'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          children: [
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${c.code} • TRX-${c.txId}',
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.mutedText,
                                fontSize: 11)),
                      ),
                      Text(formatRupiah(c.amount),
                          style: AppTextStyles.billAmount.copyWith(
                              color: context.colors.textPrimary,
                              fontSize: 15)),
                    ],
                  ),
                  if (c.txTitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(c.txTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.billName.copyWith(
                            color: context.colors.textPrimary, fontSize: 13)),
                  ],
                  const SizedBox(height: 2),
                  Text(
                      'Approval asal • ${formatGfDate(c.createdAt, withTime: true)}',
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText, fontSize: 10.5)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GfSectionLabel('Verifikasi Persetujuan Ganda'),
                  _consentRow(
                      'Party A: ${c.requesterName.isEmpty ? 'Pengaju' : c.requesterName}',
                      c.partyAConsent),
                  const SizedBox(height: 6),
                  if (c.isPeerLoan)
                    _consentRow(
                        'Party B: ${c.counterpartyName.isEmpty ? 'Pihak Terkait' : c.counterpartyName}',
                        c.partyBConsent)
                  else
                    Text('Transaksi pribadi — tidak memerlukan Party B.',
                        style: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText, fontSize: 11)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GfSectionLabel('Alasan Koreksi'),
                  Text(c.reason.isEmpty ? '-' : c.reason,
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 12.5,
                          height: 1.4)),
                  const SizedBox(height: AppSpacing.md),
                  ProofThumbnailTile(
                    url: c.proofUrl,
                    label: 'Bukti Konkret',
                    actionLabel: 'Buka',
                  ),
                ],
              ),
            ),
            if (!c.isFinal) ...[
              const GfFieldLabel('Catatan Keputusan Admin (Audit Log)'),
              GfTextField(
                controller: _noteCtrl,
                hint: 'Contoh: Bukti invoice revisi valid, nominal salah ketik.',
                maxLines: 3,
                maxLength: 300,
              ),
              const SizedBox(height: AppSpacing.xs),
              GfInfoBanner(
                tone: c.isDualAgreed ? GfTone.success : GfTone.warning,
                text: c.isDualAgreed
                    ? 'Catatan transaksi awal tetap disimpan dalam log audit dengan status CANCELLED_BY_ADMIN.'
                    : 'Party B belum menyetujui. Pembatalan hanya dapat dikonfirmasi setelah kedua pihak setuju.',
              ),
            ] else if ((c.adminNote ?? '').isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              GfInfoBanner(text: 'Catatan admin: ${c.adminNote}'),
            ],
          ],
        ),
      ),
      bottomNavigationBar: c.isFinal
          ? null
          : GfBottomBar(
              child: Row(
                children: [
                  Expanded(
                    child: GfButton(
                      label: 'Tolak',
                      style: GfButtonStyle.dangerOutlined,
                      onPressed: _isSubmitting ? null : () => _decide(false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: GfButton(
                      label: 'Konfirmasi Batalkan',
                      loading: _isSubmitting,
                      onPressed: c.isDualAgreed ? () => _decide(true) : null,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _consentRow(String label, ConsentStatus s) => Row(
        children: [
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.footnote.copyWith(
                    color: context.colors.textPrimary, fontSize: 12.5)),
          ),
          GfStatusBadge(label: _label(s), tone: _tone(s)),
        ],
      );
}

// ─────────────────────────── Tab CS Report ───────────────────────────

class _CsTicketsTab extends StatelessWidget {
  const _CsTicketsTab();

  @override
  Widget build(BuildContext context) {
    final tickets = [...context.watch<GovernanceProvider>().overview.csTickets]
      ..sort((a, b) {
        if (a.isResolved != b.isResolved) return a.isResolved ? 1 : -1;
        return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
      });
    return _QueueList(
      emptyTitle: 'Tidak ada laporan CS',
      emptyIcon: Icons.support_agent_rounded,
      children: [
        for (final t in tickets)
          CsTicketCard(
            ticket: t,
            showReporter: true,
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    CsTicketDetailPage(ticketId: t.id, isAdmin: true),
              ));
              if (context.mounted) {
                context.read<GovernanceProvider>().loadOverview();
              }
            },
          ),
      ],
    );
  }
}

class _QueueCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget badge;
  final String actionLabel;
  final VoidCallback onTap;

  const _QueueCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.billName.copyWith(
                              color: context.colors.textPrimary,
                              fontSize: 13.5)),
                    ),
                    const SizedBox(width: 6),
                    Flexible(child: badge),
                  ],
                ),
                const SizedBox(height: 3),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText, fontSize: 10.5)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 76,
            child: GfButton(label: actionLabel, height: 32, onPressed: onTap),
          ),
        ],
      ),
    );
  }
}
