import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/governance/pages/loan_dispute_page.dart';
import 'package:go_finance/features/governance/pages/transaction_cancel_page.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/features/bills/models/peer_loan.dart';
import 'package:go_finance/features/bills/providers/peer_loan_provider.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Halaman daftar dan manajemen Pinjaman Teman (Peer Loans).
class PeerLoansPage extends StatefulWidget {
  const PeerLoansPage({super.key});

  @override
  State<PeerLoansPage> createState() => _PeerLoansPageState();
}

class _PeerLoansPageState extends State<PeerLoansPage>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => context
        .read<PeerLoanProvider>()
        .refresh(txProvider: context.read<TransactionProvider>()));
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PeerLoanProvider>();
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: Icon(Icons.arrow_back_rounded,
                    color: context.colors.textPrimary),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        title: Text('Pinjaman Teman',
            style: AppTextStyles.sectionTitle
                .copyWith(color: context.colors.textPrimary)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: provider.isLoading
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.colors.primary),
                    ),
                  )
                : IconButton(
                    icon: Icon(Icons.refresh_rounded,
                        color: context.colors.mutedText, size: 22),
                    onPressed: () => provider.refresh(
                      txProvider: context.read<TransactionProvider>(),
                    ),
                  ),
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: context.colors.primaryText,
          unselectedLabelColor: context.colors.mutedText,
          indicatorColor: context.colors.primary,
          labelStyle: AppTextStyles.sectionAction,
          tabs: [
            Tab(text: 'Aktif (${provider.activeLoans.length})'),
            Tab(text: 'Lunas (${provider.paidLoans.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _LoanList(loans: provider.activeLoans, isPaid: false),
          _LoanList(loans: provider.paidLoans, isPaid: true),
        ],
      ),
    );
  }
}

class _LoanList extends StatelessWidget {
  final List<PeerLoan> loans;
  final bool isPaid;
  const _LoanList({required this.loans, required this.isPaid});

  @override
  Widget build(BuildContext context) {
    if (loans.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPaid
                    ? Icons.check_circle_outline_rounded
                    : Icons.handshake_outlined,
                size: 64,
                color: context.colors.primaryText.withValues(alpha: 0.3),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                isPaid
                    ? 'Belum ada pinjaman yang lunas'
                    : 'Tidak ada pinjaman aktif',
                style: AppTextStyles.sectionTitle
                    .copyWith(color: context.colors.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isPaid
                    ? 'Pinjaman yang sudah dilunasi akan muncul di sini.'
                    : 'Buka chat dengan teman untuk membuat tagihan pinjaman.',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl * 3),
      separatorBuilder: (_, __) =>
          const SizedBox(height: AppSpacing.sm),
      itemCount: loans.length,
      itemBuilder: (ctx, i) => PeerLoanCard(loan: loans[i]),
    );
  }
}

class PeerLoanCard extends StatelessWidget {
  final PeerLoan loan;
  const PeerLoanCard({super.key, required this.loan});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern('id');
    final today = DateTime.now();
    final daysLeft = loan.daysRemainingFrom(today);
    final isOverdue = loan.isOverdueAt(today);
    final statusColor = loan.isPaid
        ? context.colors.primary
        : isOverdue
            ? context.colors.negative
            : daysLeft <= 3
                ? context.colors.warning
                : context.colors.info;
    final statusLabel = loan.isPaid
        ? 'Lunas'
        : isOverdue
            ? 'Terlambat'
            : 'Belum Dibayar';

    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(
            color: loan.isPaid
                ? context.colors.border
                : isOverdue
                    ? context.colors.negative.withValues(alpha: 0.4)
                    : context.colors.border,
            width: AppSpacing.borderThin),
        boxShadow: [
          BoxShadow(
              color: context.colors.cardShadow,
              blurRadius: AppSpacing.sm,
              offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: loan.isBorrower
                            ? context.colors.negative.withValues(alpha: 0.1)
                            : context.colors.info.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        loan.isBorrower
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        color: loan.isBorrower
                            ? context.colors.negative
                            : context.colors.info,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            loan.isBorrower
                                ? 'Hutang ke ${loan.lenderName}'
                                : 'Piutang dari ${loan.borrowerName}',
                            style: AppTextStyles.billName.copyWith(
                                color: context.colors.textPrimary),
                          ),
                          if (loan.note.isNotEmpty)
                            Text(loan.note,
                                style: AppTextStyles.footnote.copyWith(
                                    color: context.colors.mutedText),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(statusLabel,
                          style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Rp ${fmt.format(loan.amount.round())}',
                  style: AppTextStyles.billAmount.copyWith(
                      color: context.colors.textPrimary, fontSize: 22),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(Icons.calendar_today_rounded,
                        size: 13, color: context.colors.mutedText),
                    const SizedBox(width: 4),
                    Text(
                      'Jatuh tempo: ${DateFormat('d MMM yyyy', 'id').format(loan.dueDate)}',
                      style: AppTextStyles.billMeta.copyWith(
                          color: context.colors.mutedText),
                    ),
                    if (!loan.isPaid) ...[
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        isOverdue
                            ? '${daysLeft.abs()} hari terlambat'
                            : daysLeft == 0
                                ? 'Hari ini'
                                : '$daysLeft hari lagi',
                        style: AppTextStyles.footnote.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                // Kode referral untuk pemberi pinjaman
                if (!loan.isPaid && !loan.isBorrower) ...[
                  const SizedBox(height: AppSpacing.sm),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                          ClipboardData(text: loan.referralCode));
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: const Text('Kode referral disalin!'),
                        backgroundColor: context.colors.primary,
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: context.colors.softSurface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(
                            color: context.colors.primary
                                .withValues(alpha: 0.3),
                            width: 1),
                      ),
                      child: Row(children: [
                        Icon(Icons.qr_code_rounded,
                            color: context.colors.primaryText, size: 16),
                        const SizedBox(width: 6),
                        Text('Kode Referral: ',
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.mutedText)),
                        Text(loan.referralCode,
                            style: AppTextStyles.footnote.copyWith(
                                color: context.colors.primaryText,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5)),
                        const Spacer(),
                        Icon(Icons.copy_rounded,
                            color: context.colors.mutedText, size: 14),
                      ]),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Tombol bayar hanya untuk peminjam yang belum bayar
          if (!loan.isPaid && loan.isBorrower) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              child: SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm)),
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Bayar dengan Kode',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () =>
                      _showScanDialog(context, loan),
                ),
              ),
            ),
          ],
          _LoanGovernanceFooter(loan: loan),
        ],
      ),
    );
  }

  void _showScanDialog(BuildContext context, PeerLoan loan) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(AppSpacing.radiusCard)),
        title: Text('Masukkan Kode Referral',
            style: AppTextStyles.sheetTitle
                .copyWith(color: ctx.colors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Masukkan kode referral unik dari ${loan.lenderName} untuk mengubah status menjadi Lunas dan memotong saldo aktif.',
              style: AppTextStyles.footnote
                  .copyWith(color: ctx.colors.mutedText),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: ctrl,
              textCapitalization: TextCapitalization.characters,
              style: AppTextStyles.inputText.copyWith(
                  color: ctx.colors.textPrimary,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2),
              decoration: InputDecoration(
                hintText: 'GF-LN-XXXXXX',
                hintStyle: AppTextStyles.inputText
                    .copyWith(color: ctx.colors.mutedText),
                filled: true,
                fillColor: ctx.colors.canvas,
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide:
                      BorderSide(color: ctx.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide:
                      BorderSide(color: ctx.colors.border),
                ),
                prefixIcon: Icon(Icons.qr_code_rounded,
                    color: ctx.colors.mutedText, size: 20),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Batal',
                style: AppTextStyles.footnote
                    .copyWith(color: ctx.colors.mutedText)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ctx.colors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusSm)),
            ),
            onPressed: () async {
              final code = ctrl.text.trim().toUpperCase();
              if (code.isEmpty) return;
              Navigator.of(ctx).pop();
              TransactionProvider? txProvider;
              try {
                txProvider = context.read<TransactionProvider>();
              } catch (_) {
                txProvider = null;
              }
              final ok = await context.read<PeerLoanProvider>().payLoan(
                    loanId: loan.id,
                    referralCode: code,
                    txProvider: txProvider,
                  );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? '✅ Pinjaman lunas & saldo aktif berkurang!'
                      : '❌ Kode referral tidak cocok. Coba lagi.'),
                  backgroundColor: ok
                      ? context.colors.primary
                      : context.colors.negative,
                  behavior: SnackBarBehavior.floating,
                ));
              }
            },
            child: const Text('Verifikasi & Bayar'),
          ),
        ],
      ),
    );
  }
}

/// Halaman buat Pinjaman Teman baru.
class CreatePeerLoanPage extends StatefulWidget {
  final AppUserProfile friend;
  const CreatePeerLoanPage({super.key, required this.friend});

  @override
  State<CreatePeerLoanPage> createState() =>
      _CreatePeerLoanPageState();
}

class _CreatePeerLoanPageState extends State<CreatePeerLoanPage> {
  final _amountCtrl = TextEditingController();
  final _daysCtrl = TextEditingController(text: '7');
  final _noteCtrl = TextEditingController();
  bool _loading = false;
  String? _error;
  String? _referralCode;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _daysCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final amount = double.tryParse(
        _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final days = int.tryParse(_daysCtrl.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Nominal harus lebih dari Rp 0');
      return;
    }
    if (days == null || days < 1) {
      setState(() => _error = 'Jumlah hari minimal 1');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final code = await context.read<PeerLoanProvider>().createLoan(
        borrowerUserId: widget.friend.id,
        borrowerName: widget.friend.name,
        amount: amount,
        agreedDays: days,
        note: _noteCtrl.text.trim(),
        txProvider: context.read<TransactionProvider>(),
      );
      setState(() { _referralCode = code; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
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
        title: Text('Pinjamkan Uang',
            style: AppTextStyles.sectionTitle
                .copyWith(color: context.colors.textPrimary)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: context.colors.border),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        child: _referralCode != null
            ? _ReferralSuccess(
                referralCode: _referralCode!,
                friendName: widget.friend.name,
                onDone: () => Navigator.of(context).pop(),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: context.colors.info.withValues(alpha: 0.1),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Row(children: [
                      Icon(Icons.handshake_outlined,
                          color: context.colors.info, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Meminjamkan ke ${widget.friend.name}',
                        style: AppTextStyles.footnote.copyWith(
                            color: context.colors.info,
                            fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    style: AppTextStyles.inputText
                        .copyWith(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Nominal Pinjaman',
                      prefixText: 'Rp ',
                      labelStyle: AppTextStyles.footnote
                          .copyWith(color: context.colors.mutedText),
                      filled: true,
                      fillColor: context.colors.surface,
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _daysCtrl,
                    keyboardType: TextInputType.number,
                    style: AppTextStyles.inputText
                        .copyWith(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Batas Waktu (hari)',
                      suffixText: 'hari',
                      labelStyle: AppTextStyles.footnote
                          .copyWith(color: context.colors.mutedText),
                      filled: true,
                      fillColor: context.colors.surface,
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _noteCtrl,
                    style: AppTextStyles.inputText
                        .copyWith(color: context.colors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'Mis. Pinjaman buat keperluan mendesak',
                      labelStyle: AppTextStyles.footnote
                          .copyWith(color: context.colors.mutedText),
                      filled: true,
                      fillColor: context.colors.surface,
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide:
                            BorderSide(color: context.colors.border),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(_error!,
                        style: AppTextStyles.footnote
                            .copyWith(color: context.colors.negative)),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.buttonHeight,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd)),
                      ),
                      onPressed: _loading ? null : _create,
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white))
                          : const Text('Buat Tagihan Pinjaman',
                              style:
                                  TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ReferralSuccess extends StatelessWidget {
  final String referralCode;
  final String friendName;
  final VoidCallback onDone;
  const _ReferralSuccess(
      {required this.referralCode,
      required this.friendName,
      required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: AppSpacing.xl),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: context.colors.softSurface,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(Icons.check_circle_rounded,
              color: context.colors.primary, size: 40),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Tagihan Dibuat!',
            style: AppTextStyles.pageTitle.copyWith(
                color: context.colors.textPrimary, fontSize: 20)),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Bagikan kode referral ini ke $friendName untuk pelunasan pinjaman.',
          style: AppTextStyles.footnote
              .copyWith(color: context.colors.mutedText),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.xl),
        GestureDetector(
          onTap: () {
            Clipboard.setData(ClipboardData(text: referralCode));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: const Text('Kode disalin ke clipboard!'),
              backgroundColor: context.colors.primary,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
            decoration: BoxDecoration(
              color: context.colors.softSurface,
              borderRadius:
                  BorderRadius.circular(AppSpacing.radiusCard),
              border: Border.all(
                  color: context.colors.primary.withValues(alpha: 0.4),
                  width: 1.5),
            ),
            child: Column(
              children: [
                Text('KODE REFERRAL',
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText,
                        letterSpacing: 1.5)),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  referralCode,
                  style: TextStyle(
                    color: context.colors.primaryText,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.copy_rounded,
                      color: context.colors.mutedText, size: 14),
                  const SizedBox(width: 4),
                  Text('Tap untuk salin',
                      style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText)),
                ]),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SizedBox(
          width: double.infinity,
          height: AppSpacing.buttonHeight,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusMd)),
            ),
            onPressed: onDone,
            child: const Text('Selesai',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}


/// Aksi governance pada kartu pinjaman: lapor sengketa (peminjam) dan
/// pembatalan transaksi dengan persetujuan dua pihak.
class _LoanGovernanceFooter extends StatelessWidget {
  final PeerLoan loan;
  const _LoanGovernanceFooter({required this.loan});

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];

    if (loan.isDisputed) {
      children.add(const GfInfoBanner(
        tone: GfTone.info,
        icon: Icons.manage_search_rounded,
        text: 'Sedang Ditinjau Admin • laporan transfer kamu sedang diverifikasi.',
      ));
    } else if (loan.canReportTransfer) {
      children.add(GfButton(
        label: 'Lapor Admin: Sudah Transfer',
        icon: Icons.report_gmailerrorred_rounded,
        height: 38,
        style: GfButtonStyle.outlined,
        onPressed: () async {
          final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => LoanDisputePage(loan: loan),
          ));
          if (ok == true && context.mounted) {
            showGfSnack(context, 'Laporan terkirim. System Admin akan meninjau.');
          }
        },
      ));
    }

    final cancelLabel = loan.awaitsMyCancellationConsent
        ? 'Tinjau Permintaan Pembatalan'
        : loan.hasActiveCancellation
            ? 'Pembatalan Sedang Diproses'
            : 'Ajukan Pembatalan';
    if (children.isNotEmpty) children.add(const SizedBox(height: AppSpacing.sm));
    children.add(Row(
      children: [
        Icon(Icons.lock_outline_rounded,
            size: 13, color: context.colors.mutedText),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            'Transaksi terkunci, tidak dapat dihapus sepihak',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.footnote
                .copyWith(color: context.colors.mutedText, fontSize: 10.5),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: loan.hasActiveCancellation &&
                  !loan.awaitsMyCancellationConsent
              ? null
              : () => openLoanCancellation(context, loan),
          child: Text(
            cancelLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: loan.awaitsMyCancellationConsent
                  ? context.colors.warningText
                  : loan.hasActiveCancellation
                      ? context.colors.mutedText
                      : context.colors.negative,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    ));

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
