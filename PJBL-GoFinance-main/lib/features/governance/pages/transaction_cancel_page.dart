import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/core/widgets/proof_image_picker.dart';
import 'package:go_finance/features/bills/models/peer_loan.dart';
import 'package:go_finance/features/bills/providers/peer_loan_provider.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

/// Ringkasan transaksi yang akan dibatalkan.
class CancelTarget {
  final String txId;

  /// `personal_tx` atau `peer_loan`.
  final String txSource;
  final String title;
  final double amount;
  final DateTime? date;
  final String partyAName;
  final String? partyBName;

  const CancelTarget({
    required this.txId,
    required this.txSource,
    required this.title,
    required this.amount,
    this.date,
    this.partyAName = 'Kamu',
    this.partyBName,
  });

  bool get isTwoParty => txSource == 'peer_loan';
}

/// Buka alur pembatalan yang tepat untuk sebuah pinjaman teman:
/// - pihak lain sudah mengajukan -> layar persetujuan (consent),
/// - saya sudah mengajukan -> info sedang diproses,
/// - selain itu -> form pengajuan pembatalan.
Future<void> openLoanCancellation(BuildContext context, PeerLoan loan,
    {String? title, DateTime? date}) async {
  final target = CancelTarget(
    txId: loan.id,
    txSource: 'peer_loan',
    title: title ??
        (loan.isBorrower
            ? 'Pinjaman dari ${loan.lenderName}'
            : 'Pinjaman ke ${loan.borrowerName}'),
    amount: loan.amount,
    date: date ?? loan.paidAt ?? loan.createdAt,
    partyAName: loan.awaitsMyCancellationConsent ? loan.counterpartyName : 'Kamu',
    partyBName: loan.awaitsMyCancellationConsent ? 'Kamu' : loan.counterpartyName,
  );
  if (loan.awaitsMyCancellationConsent) {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TransactionCancelPage.consent(
        target: target,
        cancellationId: loan.cancellationId!,
      ),
    ));
    return;
  }
  if (loan.hasActiveCancellation) {
    showGfSnack(context,
        'Pengajuan pembatalan #CXL-${loan.cancellationId} sedang diproses.');
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => TransactionCancelPage(target: target),
  ));
}

/// Buka alur pembatalan dari sebuah transaksi di riwayat transaksi.
Future<void> openTransactionCancellation(
    BuildContext context, TransactionModel tx) async {
  final loanId = tx.linkedPeerLoanId;
  if (loanId != null) {
    final loan = context
        .read<PeerLoanProvider>()
        .loans
        .where((l) => l.id == loanId)
        .firstOrNull;
    if (loan != null) {
      await openLoanCancellation(context, loan, title: tx.title, date: tx.date);
      return;
    }
  }
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => TransactionCancelPage(
      target: CancelTarget(
        txId: loanId ?? tx.id,
        txSource: loanId != null ? 'peer_loan' : 'personal_tx',
        title: tx.title,
        amount: tx.amount,
        date: tx.date,
      ),
    ),
  ));
}

/// Badge "APPROVED • Terkunci" untuk transaksi yang tidak bisa dihapus sepihak.
class LockedApprovedBadge extends StatelessWidget {
  const LockedApprovedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.colors.softSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded,
              size: 14, color: context.colors.primaryText),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'APPROVED • Terkunci, tidak dapat dihapus sepihak',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(
                color: context.colors.primaryText,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pengajuan pembatalan transaksi approved (desain D02) dan layar status
/// persetujuan dua pihak (desain D03).
///
/// Gunakan [TransactionCancelPage.consent] bagi pihak kedua untuk menyetujui
/// atau menolak pembatalan via `POST /transactions/{txId}/cancel-consent`.
class TransactionCancelPage extends StatefulWidget {
  final CancelTarget target;
  final int? consentCancellationId;

  const TransactionCancelPage({super.key, required this.target})
      : consentCancellationId = null;

  const TransactionCancelPage.consent({
    super.key,
    required this.target,
    required int cancellationId,
  }) : consentCancellationId = cancellationId;

  bool get isConsentMode => consentCancellationId != null;

  @override
  State<TransactionCancelPage> createState() => _TransactionCancelPageState();
}

class _TransactionCancelPageState extends State<TransactionCancelPage> {
  final _reasonCtrl = TextEditingController();
  String? _proofKey;
  bool _uploading = false;
  bool _isSubmitting = false;

  /// Terisi setelah pengajuan sukses -> tampilkan layar status (D03).
  int? _submittedId;
  DateTime? _submittedAt;

  /// Hasil keputusan pihak kedua pada mode consent.
  bool? _consentResult;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _reasonCtrl.text.trim().isNotEmpty &&
      _proofKey != null &&
      !_uploading &&
      !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final id = await gov.requestCancellation(
      txId: widget.target.txId,
      txSource: widget.target.txSource,
      reason: _reasonCtrl.text,
      proofS3Key: _proofKey!,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (id == null) {
      showGfSnack(context, gov.error ?? 'Gagal mengajukan pembatalan.',
          error: true);
      return;
    }
    if (widget.target.isTwoParty) {
      context.read<PeerLoanProvider>().refresh();
    }
    setState(() {
      _submittedId = id;
      _submittedAt = DateTime.now();
    });
  }

  Future<void> _consent(bool approve) async {
    if (_isSubmitting) return;
    final confirm = await showGfConfirmDialog(
      context,
      title: approve ? 'Setujui Pembatalan?' : 'Tolak Pembatalan?',
      message: approve
          ? 'Kamu menyetujui transaksi ini dibatalkan. Keputusan akhir tetap ditinjau System Admin.'
          : 'Transaksi akan tetap berlaku (APPROVED) dan pengajuan ditutup.',
      confirmLabel: approve ? 'Setujui' : 'Tolak',
      danger: !approve,
    );
    if (!confirm || !mounted) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final ok = await gov.consentCancellation(
      txId: widget.target.txId,
      cancellationId: widget.consentCancellationId!,
      approve: approve,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (!ok) {
      showGfSnack(context, gov.error ?? 'Gagal memproses persetujuan.',
          error: true);
      return;
    }
    context.read<PeerLoanProvider>().refresh();
    setState(() => _consentResult = approve);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isConsentMode) return _buildConsent(context);
    if (_submittedId != null) return _buildStatus(context);
    return _buildForm(context);
  }

  // ─────────────────────────── D02: Form pengajuan ───────────────────────────

  Widget _buildForm(BuildContext context) {
    final t = widget.target;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Ajukan Pembatalan'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TargetCard(target: t),
              const GfFieldLabel('Alasan Koreksi', required: true),
              GfTextField(
                controller: _reasonCtrl,
                hint:
                    'Contoh: Kesalahan input nominal invoice catering, seharusnya Rp 320.000.',
                maxLines: 4,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Bukti Konkret (JPG, PNG)', required: true),
              ProofImagePicker(
                folder: 'cancellations',
                title: 'Unggah Bukti Konkret',
                subtitle: 'Invoice revisi / chat / mutasi • maks. 5MB',
                onUploadingChanged: (v) => setState(() => _uploading = v),
                onChanged: (key) => setState(() => _proofKey = key),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (t.isTwoParty) ...[
                const GfSectionLabel('Persetujuan Kedua Belah Pihak'),
                _PartyTile(
                  role: 'Party A (Pengaju)',
                  name: t.partyAName,
                  status: 'AGREED',
                  tone: GfTone.success,
                ),
                const SizedBox(height: AppSpacing.sm),
                _PartyTile(
                  role: 'Party B (Pihak Terkait)',
                  name: t.partyBName ?? 'Teman',
                  status: 'PENDING',
                  tone: GfTone.warning,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Menunggu persetujuan Party B sebelum permintaan dapat dikirim ke System Admin.',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.warningText, fontSize: 11),
                ),
              ] else
                const GfInfoBanner(
                  tone: GfTone.warning,
                  icon: Icons.lock_outline_rounded,
                  text:
                      'Transaksi berstatus APPROVED terkunci dan tidak dapat dihapus sepihak. Pembatalan akan ditinjau System Admin.',
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Kirim Permintaan',
          loading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ),
    );
  }

  // ─────────────────────────── D03: Status ───────────────────────────

  Widget _buildStatus(BuildContext context) {
    final t = widget.target;
    final code = (_submittedId ?? -1) > 0 ? '#CXL-$_submittedId' : 'Terkirim';
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: 'Status Pembatalan',
        badge: const GfStatusBadge(label: 'IN_PROGRESS', tone: GfTone.warning),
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
                      Expanded(
                        child: Text('Request $code',
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.primaryText,
                                fontWeight: FontWeight.w700)),
                      ),
                      Text('Ref: ${t.txId}',
                          style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(formatRupiah(t.amount),
                      style: AppTextStyles.pageTitle.copyWith(
                          color: context.colors.textPrimary, fontSize: 24)),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Alasan: ${_reasonCtrl.text.trim()}',
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText,
                          fontSize: 12,
                          height: 1.4)),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Icon(Icons.verified_outlined,
                          size: 14, color: context.colors.primaryText),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('Bukti konkret terunggah',
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.primaryText,
                                fontSize: 11)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Verifikasi Persetujuan Ganda',
                      style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary, fontSize: 13)),
                  const SizedBox(height: AppSpacing.sm),
                  _PartyTile(
                    role: 'Party A',
                    name: t.partyAName,
                    status: 'AGREED',
                    tone: GfTone.success,
                    compact: true,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (t.isTwoParty)
                    _PartyTile(
                      role: 'Party B',
                      name: t.partyBName ?? 'Teman',
                      status: 'PENDING',
                      tone: GfTone.warning,
                      compact: true,
                    )
                  else
                    const _PartyTile(
                      role: 'Pihak Kedua',
                      name: 'Tidak diperlukan (transaksi pribadi)',
                      status: 'N/A',
                      tone: GfTone.neutral,
                      compact: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Timeline Keputusan Admin',
                      style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary, fontSize: 13)),
                  const SizedBox(height: AppSpacing.sm),
                  _TimelineItem(
                    title: 'Pengajuan pembatalan dikirim',
                    subtitle: formatGfDate(_submittedAt, withTime: true),
                    active: true,
                  ),
                  _TimelineItem(
                    title: t.isTwoParty
                        ? 'Menunggu persetujuan Party B'
                        : 'Menunggu tinjauan System Admin',
                    subtitle: 'Transaksi tetap terkunci (APPROVED) selama proses audit.',
                    active: false,
                  ),
                  const _TimelineItem(
                    title: 'Keputusan akhir System Admin',
                    subtitle: 'Status menjadi CANCELLED_BY_ADMIN jika disetujui.',
                    active: false,
                    last: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Selesai',
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ),
    );
  }

  // ─────────────────────────── Mode Consent (Party B) ───────────────────────────

  Widget _buildConsent(BuildContext context) {
    final t = widget.target;
    final done = _consentResult != null;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: 'Persetujuan Pembatalan',
        badge: GfStatusBadge(
          label: done
              ? (_consentResult! ? 'AGREED' : 'REJECTED')
              : 'PENDING',
          tone: done
              ? (_consentResult! ? GfTone.success : GfTone.danger)
              : GfTone.warning,
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          children: [
            _TargetCard(
              target: t,
              header: 'Request #CXL-${widget.consentCancellationId}',
            ),
            const SizedBox(height: AppSpacing.md),
            _PartyTile(
              role: 'Party A (Pengaju)',
              name: t.partyAName,
              status: 'AGREED',
              tone: GfTone.success,
            ),
            const SizedBox(height: AppSpacing.sm),
            _PartyTile(
              role: 'Party B (Kamu)',
              name: t.partyBName ?? 'Kamu',
              status: done
                  ? (_consentResult! ? 'AGREED' : 'REJECTED')
                  : 'PENDING',
              tone: done
                  ? (_consentResult! ? GfTone.success : GfTone.danger)
                  : GfTone.warning,
            ),
            const SizedBox(height: AppSpacing.md),
            GfInfoBanner(
              tone: done ? GfTone.success : GfTone.warning,
              icon: done
                  ? Icons.check_circle_outline_rounded
                  : Icons.info_outline_rounded,
              text: done
                  ? (_consentResult!
                      ? 'Persetujuanmu tercatat. Permintaan diteruskan ke System Admin untuk keputusan akhir.'
                      : 'Kamu menolak pembatalan. Transaksi tetap berlaku.')
                  : '${t.partyAName} mengajukan pembatalan transaksi ini. Periksa kembali sebelum menyetujui — keputusan akhir ada pada System Admin.',
            ),
          ],
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: done
            ? GfButton(
                label: 'Kembali',
                onPressed: () => Navigator.of(context).pop(true),
              )
            : Row(
                children: [
                  Expanded(
                    child: GfButton(
                      label: 'Tolak',
                      style: GfButtonStyle.dangerOutlined,
                      onPressed: _isSubmitting ? null : () => _consent(false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: GfButton(
                      label: 'Setujui Pembatalan',
                      loading: _isSubmitting,
                      onPressed: () => _consent(true),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  final CancelTarget target;
  final String? header;
  const _TargetCard({required this.target, this.header});

  @override
  Widget build(BuildContext context) {
    final t = target;
    return GfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  header ?? 'TRX-${t.txId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.mutedText, fontSize: 11),
                ),
              ),
              const GfStatusBadge(label: 'APPROVED', tone: GfTone.success),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  t.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                      color: context.colors.textPrimary, fontSize: 14),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(formatRupiah(t.amount),
                  style: AppTextStyles.billAmount.copyWith(
                      color: context.colors.textPrimary, fontSize: 15)),
            ],
          ),
          if (t.date != null) ...[
            const SizedBox(height: 2),
            Text(formatGfDate(t.date, withTime: true),
                style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText, fontSize: 11)),
          ],
        ],
      ),
    );
  }
}

class _PartyTile extends StatelessWidget {
  final String role;
  final String name;
  final String status;
  final GfTone tone;
  final bool compact;

  const _PartyTile({
    required this.role,
    required this.name,
    required this.status,
    required this.tone,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.mutedText, fontSize: 10.5)),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                      color: context.colors.textPrimary, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        GfStatusBadge(label: status, tone: tone),
      ],
    );
    if (compact) return content;
    return GfCard(padding: const EdgeInsets.all(AppSpacing.md), child: content);
  }
}

class _TimelineItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool active;
  final bool last;

  const _TimelineItem({
    required this.title,
    required this.subtitle,
    required this.active,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? context.colors.primary : context.colors.border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(top: 3),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              if (!last)
                Expanded(child: Container(width: 2, color: context.colors.border)),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppTextStyles.billName.copyWith(
                          color: active
                              ? context.colors.textPrimary
                              : context.colors.mutedText,
                          fontSize: 12.5)),
                  Text(subtitle,
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText, fontSize: 10.5)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
