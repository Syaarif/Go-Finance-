import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/full_screen_proof_viewer.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';
import 'package:go_finance/features/organization/widgets/org_widgets.dart';

/// Detail pengajuan pengeluaran (desain A08): bukti foto, approve/reject
/// (Admin Grup), ajukan undo (status approved), dan setujui undo (Admin Grup).
class ExpenseDetailPage extends StatefulWidget {
  final String orgId;
  final String expenseId;

  const ExpenseDetailPage({
    super.key,
    required this.orgId,
    required this.expenseId,
  });

  @override
  State<ExpenseDetailPage> createState() => _ExpenseDetailPageState();
}

class _ExpenseDetailPageState extends State<ExpenseDetailPage> {
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<OrganizationProvider>();
      if (p.expenseById(widget.orgId, widget.expenseId) == null) {
        p.loadExpenses(widget.orgId);
      }
      if (p.detailOf(widget.orgId) == null) p.loadDetail(widget.orgId);
    });
  }

  Future<void> _run(Future<bool> Function(OrganizationProvider p) action,
      String successMsg) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final p = context.read<OrganizationProvider>();
    final ok = await action(p);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    showGfSnack(context, ok ? successMsg : (p.error ?? 'Gagal memproses.'),
        error: !ok);
  }

  Future<void> _approve(OrgExpense e, double balance) async {
    final confirm = await showGfConfirmDialog(
      context,
      title: 'Setujui Pengeluaran?',
      message:
          'Saldo kas akan berkurang ${formatRupiah(e.amount)} menjadi ${formatRupiah(balance - e.amount)}.',
      confirmLabel: 'Setujui',
    );
    if (!confirm) return;
    await _run(
      (p) => p.respondExpense(orgId: widget.orgId, expense: e, approve: true),
      'Pengeluaran disetujui & saldo kas dipotong.',
    );
  }

  Future<void> _reject(OrgExpense e) async {
    final note = await showGfReasonDialog(
      context,
      title: 'Tolak Pengeluaran',
      hint: 'Tulis alasan penolakan untuk pemohon…',
      confirmLabel: 'Tolak',
      danger: true,
    );
    if (note == null) return;
    await _run(
      (p) => p.respondExpense(
          orgId: widget.orgId, expense: e, approve: false, reviewNote: note),
      'Pengeluaran ditolak.',
    );
  }

  Future<void> _requestUndo(OrgExpense e) async {
    final reason = await showGfReasonDialog(
      context,
      title: 'Ajukan Undo Pengeluaran',
      hint: 'Contoh: Barang batal dibeli, uang dikembalikan ke kas.',
      confirmLabel: 'Ajukan Undo',
      danger: true,
    );
    if (reason == null) return;
    await _run(
      (p) => p.requestUndo(orgId: widget.orgId, expense: e, reason: reason),
      'Permintaan undo dikirim ke Admin Grup.',
    );
  }

  Future<void> _respondUndo(OrgExpense e, bool approve) async {
    if (approve) {
      final confirm = await showGfConfirmDialog(
        context,
        title: 'Setujui Undo?',
        message:
            '${formatRupiah(e.amount)} akan dikembalikan ke saldo kas organisasi.',
        confirmLabel: 'Setujui Undo',
      );
      if (!confirm) return;
    }
    await _run(
      (p) => p.respondUndo(orgId: widget.orgId, expense: e, approve: approve),
      approve ? 'Undo disetujui, dana kembali ke kas.' : 'Undo ditolak.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<OrganizationProvider>();
    final e = p.expenseById(widget.orgId, widget.expenseId);
    final role = p.roleIn(widget.orgId);
    final balance = p.detailOf(widget.orgId)?.organization.treasuryBalance ?? 0;

    if (e == null) {
      return Scaffold(
        backgroundColor: context.colors.canvas,
        appBar: gfAppBar(context, title: 'Detail Pengajuan'),
        body: Center(
          child: CircularProgressIndicator(color: context.colors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Detail Pengajuan'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          children: [
            GfCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  GfAvatar(initials: e.initials, size: 42),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.requesterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.billName.copyWith(
                              color: context.colors.textPrimary),
                        ),
                        Text(
                          e.category.isEmpty ? 'Pengeluaran kas' : e.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ExpenseStatusBadge(status: e.status, label: e.statusLabel),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NOMINAL PENGAJUAN',
                    style: AppTextStyles.footnote.copyWith(
                      color: context.colors.mutedText,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatRupiah(e.amount),
                      style: AppTextStyles.pageTitle.copyWith(
                        color: context.colors.textPrimary,
                        fontSize: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Divider(color: context.colors.border, height: 1),
                  const SizedBox(height: AppSpacing.sm),
                  GfKeyValueRow(
                    label: 'Kategori',
                    value: e.category.isEmpty ? '-' : e.category,
                    valueColor: context.colors.primaryText,
                  ),
                  GfKeyValueRow(
                    label: 'Waktu Pengajuan',
                    value: formatGfDate(e.createdAt, withTime: true),
                  ),
                  if (e.reviewedAt != null && e.status != ExpenseStatus.pending)
                    GfKeyValueRow(
                      label: 'Waktu Diproses',
                      value: formatGfDate(e.reviewedAt, withTime: true),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Text('Deskripsi',
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    e.description.isEmpty ? '-' : e.description,
                    style: AppTextStyles.footnote.copyWith(
                      color: context.colors.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Bukti Struk / Nota',
                            style: AppTextStyles.billName.copyWith(
                                color: context.colors.textPrimary,
                                fontSize: 13)),
                      ),
                      if (e.proofUrl != null)
                        Flexible(
                          child: Text(
                            e.proofFileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.primaryText,
                                fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _ProofPreview(url: e.proofUrl),
                ],
              ),
            ),
            if ((e.reviewNote ?? '').isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              GfInfoBanner(
                tone: e.status == ExpenseStatus.rejected
                    ? GfTone.danger
                    : GfTone.success,
                icon: Icons.rate_review_outlined,
                text:
                    'Catatan Admin${e.reviewerName.isNotEmpty ? ' (${e.reviewerName})' : ''}: ${e.reviewNote}',
              ),
            ],
            if ((e.undoReason ?? '').isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              GfInfoBanner(
                tone: GfTone.info,
                icon: Icons.undo_rounded,
                text: 'Alasan undo: ${e.undoReason}',
              ),
            ],
            if (e.status == ExpenseStatus.pending) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.colors.softSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Saldo Kas Jika Disetujui',
                          style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText, fontSize: 12)),
                    ),
                    Text(
                      formatRupiah(balance - e.amount),
                      style: AppTextStyles.billAmount.copyWith(
                        color: balance - e.amount < 0
                            ? context.colors.negative
                            : context.colors.primaryText,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              if (!OrgPermissions.isAdmin(role)) ...[
                const SizedBox(height: AppSpacing.md),
                const GfInfoBanner(
                  tone: GfTone.warning,
                  icon: Icons.hourglass_top_rounded,
                  text: 'Menunggu persetujuan Admin Grup.',
                ),
              ],
            ],
            if (e.status == ExpenseStatus.undoPending &&
                !OrgPermissions.isAdmin(role)) ...[
              const SizedBox(height: AppSpacing.md),
              const GfInfoBanner(
                tone: GfTone.info,
                icon: Icons.hourglass_top_rounded,
                text:
                    'Permintaan undo sedang menunggu persetujuan Admin Grup.',
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _buildActions(e, role, balance),
    );
  }

  Widget? _buildActions(OrgExpense e, String role, double balance) {
    if (OrgPermissions.canReviewExpense(role, e)) {
      return GfBottomBar(
        child: Row(
          children: [
            Expanded(
              child: GfButton(
                label: 'Tolak',
                style: GfButtonStyle.dangerOutlined,
                onPressed: _isSubmitting ? null : () => _reject(e),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: GfButton(
                label: 'Setujui',
                loading: _isSubmitting,
                onPressed: () => _approve(e, balance),
              ),
            ),
          ],
        ),
      );
    }
    if (OrgPermissions.canReviewUndo(role, e)) {
      return GfBottomBar(
        child: Row(
          children: [
            Expanded(
              child: GfButton(
                label: 'Tolak Undo',
                style: GfButtonStyle.dangerOutlined,
                onPressed: _isSubmitting ? null : () => _respondUndo(e, false),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: GfButton(
                label: 'Setujui Undo',
                loading: _isSubmitting,
                onPressed: () => _respondUndo(e, true),
              ),
            ),
          ],
        ),
      );
    }
    if (OrgPermissions.canRequestUndo(e, role)) {
      return GfBottomBar(
        child: GfButton(
          label: 'Ajukan Undo Pengeluaran',
          icon: Icons.undo_rounded,
          style: GfButtonStyle.dangerOutlined,
          loading: _isSubmitting,
          onPressed: () => _requestUndo(e),
        ),
      );
    }
    return null;
  }
}

class _ProofPreview extends StatelessWidget {
  final String? url;
  const _ProofPreview({required this.url});

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return Container(
        height: 90,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.colors.canvas,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Text('Tidak ada lampiran',
            style: AppTextStyles.footnote
                .copyWith(color: context.colors.mutedText)),
      );
    }
    return GestureDetector(
      onTap: () =>
          FullScreenProofViewer.show(context, url: url, title: 'Bukti Struk'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Stack(
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.network(
                url!,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : Container(
                        color: context.colors.canvas,
                        alignment: Alignment.center,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: context.colors.primary),
                      ),
                errorBuilder: (context, _, __) => Container(
                  color: context.colors.canvas,
                  alignment: Alignment.center,
                  child: Icon(Icons.broken_image_outlined,
                      color: context.colors.mutedText),
                ),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text('Perbesar',
                        style: TextStyle(color: Colors.white, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
