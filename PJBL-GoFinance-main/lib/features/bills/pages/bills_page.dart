import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/core/widgets/profile_action.dart';
import 'package:go_finance/core/widgets/rounded_square_icon.dart';
import 'package:go_finance/features/bills/models/bill.dart';
import 'package:go_finance/features/bills/providers/bill_provider.dart';
import 'package:go_finance/features/bills/providers/peer_loan_provider.dart';
import 'package:go_finance/features/bills/widgets/add_bill_sheet.dart';
import 'package:go_finance/features/bills/widgets/bill_calendar.dart';
import 'package:go_finance/features/bills/widgets/bill_card.dart';
import 'package:go_finance/features/social/pages/friends_page.dart';
import 'package:go_finance/features/social/pages/peer_loans_page.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

/// Halaman utama "Kalender Tagihan" Go Finance (Tagihan Rutin & Pinjaman Teman).
class BillsPage extends StatefulWidget {
  const BillsPage({super.key});

  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  int _selectedBillTab = 0; // 0 = Tagihan Rutin, 1 = Pinjaman Teman

  Future<void> _payBill(
    BuildContext context,
    BillProvider billProvider,
    Bill bill,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final billName = BillCard.localizedNameFor(bill, l10n);
    final formattedAmount = NumberFormat.decimalPattern(locale).format(
      bill.amount,
    );

    TransactionProvider? txProvider;
    try {
      txProvider = context.read<TransactionProvider>();
    } catch (_) {
      txProvider = null;
    }

    await billProvider.markAsDone(bill.id);

    TransactionModel? recordedTx;
    if (txProvider != null) {
      recordedTx = TransactionModel(
        id: 'bill_pay_${bill.id}_${DateTime.now().millisecondsSinceEpoch}',
        title: billName,
        subtitle: l10n.payBill,
        amount: bill.amount.toDouble(),
        type: TransactionType.pengeluaran,
        category: TransactionCategory.tagihan,
        date: DateTime.now(),
        note: '${l10n.payBill}: $billName',
      );
      txProvider.addTransaction(recordedTx);
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.billPaidSuccess(billName, formattedAmount)),
          backgroundColor: context.colors.primary,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
            label: l10n.undoAction,
            textColor: Colors.white,
            onPressed: () {
              if (recordedTx != null) {
                txProvider?.undoTransaction(recordedTx);
              }
              billProvider.markAsUndone(bill.id);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BillProvider>(
      builder: (context, provider, _) {
        final l10n = AppLocalizations.of(context)!;
        final bills = provider.filteredBills;
        final selectedDate = provider.selectedDate;

        return Scaffold(
          backgroundColor: context.colors.canvas,
          body: SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.xxl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header halaman: "Kalender Tagihan" + tombol "+" & Profil
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          l10n.billCalendarTitle,
                          style: AppTextStyles.pageTitle.copyWith(
                            color: context.colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RoundedSquareIcon(
                            actionKey: const Key('btn_open_add_bill'),
                            icon: Icons.add_rounded,
                            backgroundColor: context.colors.primary,
                            iconColor: Colors.white,
                            size: 40,
                            iconSize: 22,
                            borderRadius: AppSpacing.radiusSm,
                            tooltip: l10n.addBillTooltip,
                            onTap: () => AddBillSheet.show(context),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          const ProfileAction(),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Segmented Tab Switcher: Tagihan Rutin vs Pinjaman Teman
                  _BillTabSwitcher(
                    selectedIndex: _selectedBillTab,
                    onChanged: (idx) =>
                        setState(() => _selectedBillTab = idx),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  if (_selectedBillTab == 1)
                    const _PeerLoansTabSection()
                  else ...[
                    // 1. Kalender Tagihan (kustom)
                    BillCalendar(
                      focusedMonth: provider.focusedMonth,
                      today: provider.today,
                      selectedDate: selectedDate,
                      hasBillOnDate: provider.hasUnpaidBillOn,
                      onDateSelected: provider.toggleDateSelection,
                      onPreviousMonth: provider.previousMonth,
                      onNextMonth: provider.nextMonth,
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    // 2. Header daftar "Tagihan Mendatang" + "Lihat semua"
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.upcomingBills,
                            style: AppTextStyles.sectionTitle.copyWith(
                              color: context.colors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        InkWell(
                          key: const Key('btn_reset_date_filter'),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusXs),
                          onTap: provider.clearSelectedDate,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: AppSpacing.xxs,
                            ),
                            child: Text(
                              l10n.seeAll,
                              style: AppTextStyles.sectionAction.copyWith(
                                color: context.colors.primaryText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // 3. Daftar kartu tagihan atau Empty State
                    if (bills.isEmpty)
                      _EmptyBillsCard(
                        selectedDate: selectedDate,
                        onResetFilter: provider.clearSelectedDate,
                      )
                    else
                      Column(
                        children: [
                          for (int i = 0; i < bills.length; i++) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.md),
                            BillCard(
                              key: ValueKey(bills[i].id),
                              bill: bills[i],
                              referenceDate: provider.today,
                              onMarkDone: () => _payBill(
                                context,
                                provider,
                                bills[i],
                              ),
                            ),
                          ],
                        ],
                      ),

                    const SizedBox(height: AppSpacing.xl),

                    // 4. Catatan kaki sesuai instruksi
                    Text(
                      l10n.completedBillsFootnote,
                      style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // ===== BOTTOM NAV START: pakai di halaman lain =====
          bottomNavigationBar: const AppBottomNav(currentIndex: NavTab.bills),
        );
      },
    );
  }
}

class _EmptyBillsCard extends StatelessWidget {
  final DateTime? selectedDate;
  final VoidCallback onResetFilter;

  const _EmptyBillsCard({
    required this.selectedDate,
    required this.onResetFilter,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final dateText = selectedDate != null
        ? DateFormat('d MMM yyyy', locale).format(selectedDate!)
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(
          color: context.colors.border,
          width: AppSpacing.borderThin,
        ),
      ),
      child: Column(
        children: [
          RoundedSquareIcon(
            svgAsset: 'assets/svg/Bill.svg',
            backgroundColor: context.colors.billHighlight,
            iconColor: context.colors.primaryText,
            size: AppSpacing.billIconCircleSize,
            iconSize: AppSpacing.billIconSize,
            borderRadius: AppSpacing.radiusSm,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            dateText != null
                ? l10n.noBillsForDate(dateText)
                : l10n.noUpcomingBills,
            style: AppTextStyles.billName.copyWith(
              color: context.colors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            dateText != null ? l10n.filteredBillsHint : l10n.addBillHint,
            style: AppTextStyles.footnote.copyWith(
              color: context.colors.mutedText,
            ),
            textAlign: TextAlign.center,
          ),
          if (dateText != null) ...[
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: onResetFilter,
              child: Text(
                l10n.seeAll,
                style: AppTextStyles.sectionAction.copyWith(
                  color: context.colors.primaryText,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BillTabSwitcher extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _BillTabSwitcher({
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colors.softSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: context.colors.border,
          width: AppSpacing.borderThin,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: 'Tagihan Rutin',
              isActive: selectedIndex == 0,
              onTap: () => onChanged(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabPill(
              label: 'Pinjaman Teman',
              isActive: selectedIndex == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? context.colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTextStyles.sectionAction.copyWith(
            color: isActive ? Colors.white : context.colors.mutedText,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _PeerLoansTabSection extends StatelessWidget {
  const _PeerLoansTabSection();

  @override
  Widget build(BuildContext context) {
    PeerLoanProvider? loanProvider;
    try {
      loanProvider = context.watch<PeerLoanProvider>();
    } catch (_) {
      loanProvider = null;
    }

    final activeLoans = loanProvider?.activeLoans ?? const [];
    final paidLoans = loanProvider?.paidLoans ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: context.colors.softSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: context.colors.border,
              width: AppSpacing.borderThin,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.qr_code_scanner_rounded,
                  color: context.colors.primaryText, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Pinjamkan uang lewat chat teman, lalu lunasi dengan memasukkan kode referral unik.',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FriendsPage()),
                ),
                child: Text(
                  'Teman',
                  style: AppTextStyles.sectionAction.copyWith(
                    color: context.colors.primaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Belum Lunas (${activeLoans.length})',
          style: AppTextStyles.sectionTitle.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (activeLoans.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.xxl),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              border: Border.all(
                color: context.colors.border,
                width: AppSpacing.borderThin,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.handshake_outlined,
                  size: 48,
                  color: context.colors.primaryText.withValues(alpha: 0.35),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Belum ada pinjaman aktif',
                  style: AppTextStyles.billName.copyWith(
                    color: context.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Buka tab Teman dan pilih Pinjamkan Uang di chat.',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          Column(
            children: [
              for (int i = 0; i < activeLoans.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                PeerLoanCard(loan: activeLoans[i]),
              ],
            ],
          ),
        if (paidLoans.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Riwayat Lunas (${paidLoans.length})',
            style: AppTextStyles.sectionTitle.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Column(
            children: [
              for (int i = 0; i < paidLoans.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                PeerLoanCard(loan: paidLoans[i]),
              ],
            ],
          ),
        ],
      ],
    );
  }
}
