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

/// Form peminjam melapor ke System Admin: sudah transfer tetapi pemberi
/// pinjaman belum mengonfirmasi pelunasan (desain C01 / C02).
class LoanDisputePage extends StatefulWidget {
  final PeerLoan loan;
  const LoanDisputePage({super.key, required this.loan});

  @override
  State<LoanDisputePage> createState() => _LoanDisputePageState();
}

class _LoanDisputePageState extends State<LoanDisputePage> {
  final _reasonCtrl = TextEditingController();
  String? _proofKey;
  bool _uploading = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      widget.loan.canReportTransfer &&
      _reasonCtrl.text.trim().isNotEmpty &&
      _proofKey != null &&
      !_uploading &&
      !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final loans = context.read<PeerLoanProvider>();
    final ok = await gov.disputeLoan(
      loanId: widget.loan.id,
      reason: _reasonCtrl.text,
      proofS3Key: _proofKey!,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (!ok) {
      showGfSnack(context, gov.error ?? 'Gagal mengirim laporan.', error: true);
      return;
    }
    loans.markDisputed(widget.loan.id);
    loans.refresh();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.loan;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Laporkan Kendala'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GfCard(
                child: Column(
                  children: [
                    GfKeyValueRow(label: 'ID Transaksi', value: 'TRX-${l.id}'),
                    GfKeyValueRow(
                        label: 'Peminjam / Pengirim',
                        value: '${l.borrowerName} (Kamu)'),
                    GfKeyValueRow(
                        label: 'Pemberi Pinjaman', value: l.lenderName),
                    GfKeyValueRow(
                      label: 'Nominal & Jatuh Tempo',
                      value:
                          '${formatRupiah(l.amount)} • ${formatGfDate(l.dueDate)}',
                      valueColor: context.colors.primaryText,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const GfInfoBanner(
                tone: GfTone.warning,
                icon: Icons.hourglass_top_rounded,
                text:
                    'Gunakan fitur ini jika kamu sudah transfer, tetapi pemberi pinjaman tidak merespons / belum memberikan kode referral pelunasan.',
              ),
              const GfFieldLabel('Bukti Transfer', required: true),
              ProofImagePicker(
                folder: 'disputes',
                title: 'Unggah Bukti Transfer',
                subtitle: 'Screenshot mutasi / struk transfer • JPG atau PNG',
                onUploadingChanged: (v) => setState(() => _uploading = v),
                onChanged: (key) => setState(() => _proofKey = key),
              ),
              const GfFieldLabel('Keterangan / Kronologi', required: true),
              GfTextField(
                controller: _reasonCtrl,
                hint:
                    'Contoh: Sudah transfer via BCA pada 7 Des 2026 pukul 19:42, namun belum dikonfirmasi.',
                maxLines: 5,
                maxLength: 600,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'System Admin akan meninjau bukti dan dapat menandai pinjaman sebagai lunas. Laporan palsu dapat menyebabkan akun dinonaktifkan.',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Kirim Laporan ke Admin',
          loading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ),
    );
  }
}
