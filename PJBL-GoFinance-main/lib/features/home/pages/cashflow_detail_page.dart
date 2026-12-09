import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/features/governance/pages/transaction_cancel_page.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/rounded_square_icon.dart';
import 'package:go_finance/features/analytics/pages/ai_analyst_page.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Halaman detail pemasukan & pengeluaran yang dibuka saat pengguna
/// menekan chart pada Beranda. Menampilkan rincian barang yang dibeli,
/// kategori, serta waktu transaksi dilakukan.
class CashflowDetailPage extends StatefulWidget {
  final TransactionType? initialTypeFilter;
  final DateTime? focusedDate;
  final int initialPeriodDays;

  const CashflowDetailPage({
    super.key,
    this.initialTypeFilter,
    this.focusedDate,
    this.initialPeriodDays = 30,
  });

  @override
  State<CashflowDetailPage> createState() => _CashflowDetailPageState();
}

class _CashflowDetailPageState extends State<CashflowDetailPage> {
  TransactionType? _typeFilter;
  DateTime? _focusedDate;
  late int _periodDays;

  @override
  void initState() {
    super.initState();
    _typeFilter = widget.initialTypeFilter;
    _focusedDate = widget.focusedDate;
    _periodDays = widget.initialPeriodDays;
  }

  List<TransactionModel> _applyFilters(List<TransactionModel> all) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate = today.subtract(Duration(days: _periodDays - 1));

    final filtered = all.where((tx) {
      if (_typeFilter != null && tx.type != _typeFilter) return false;
      final d = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (_focusedDate != null) {
        return d.year == _focusedDate!.year &&
            d.month == _focusedDate!.month &&
            d.day == _focusedDate!.day;
      }
      if (_periodDays > 0) {
        return !d.isBefore(startDate) && !d.isAfter(today);
      }
      return true;
    }).toList();

    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  }

  List<String> _extractPurchasedItems(TransactionModel tx) {
    final raw = (tx.note != null && tx.note!.trim().isNotEmpty)
        ? tx.note!.trim()
        : tx.subtitle.trim();
    if (raw.isEmpty) return [];

    // Jika format berasal dari scan struk ("2x Indomie (Makanan), Aqua (Makanan)")
    if (raw.contains(',')) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [raw];
  }

  void _openTransactionDetailModal(TransactionModel tx) {
    final locale = Localizations.localeOf(context).toString();
    final colors = context.colors;
    final fmt = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final items = _extractPurchasedItems(tx);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        margin: const EdgeInsets.all(AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                RoundedSquareIcon(
                  icon: tx.category.icon,
                  backgroundColor: tx.category.iconBg,
                  iconColor: tx.category.iconColor,
                  size: 46,
                  iconSize: 22,
                  borderRadius: AppSpacing.radiusMd,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        style: AppTextStyles.sheetTitle.copyWith(
                          color: colors.textPrimary,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tx.category.label,
                        style: AppTextStyles.footnote.copyWith(
                          color: colors.mutedText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${tx.isIncome ? '+' : '−'}${fmt.format(tx.amount)}',
                  style: AppTextStyles.billAmount.copyWith(
                    color: tx.isIncome ? colors.primaryText : colors.negative,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.softSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MetaRow(
                    icon: Icons.schedule_rounded,
                    label: 'Waktu Transaksi',
                    value: DateFormat('EEEE, d MMM yyyy • HH:mm', locale)
                        .format(tx.date),
                  ),
                  const SizedBox(height: 8),
                  _MetaRow(
                    icon: tx.isIncome
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    label: 'Jenis Arus Kas',
                    value: tx.isIncome ? 'Pemasukan' : 'Pengeluaran',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              tx.isIncome
                  ? 'Sumber / Keterangan Pemasukan'
                  : 'Barang / Rincian yang Dibeli',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Text(
                'Tidak ada rincian barang tambahan.',
                style: AppTextStyles.footnote.copyWith(
                  color: colors.mutedText,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: items
                    .map(
                      (item) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.canvas,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          item,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: AppSpacing.xl),
            if (tx.isLockedApproved) ...[
              const LockedApprovedBadge(),
              const SizedBox(height: AppSpacing.md),
            ],
            Row(
              children: [
                Expanded(
                  child: tx.isLockedApproved
                      ? OutlinedButton.icon(
                          onPressed: () {
                            final navContext = Navigator.of(context).context;
                            Navigator.pop(context);
                            openTransactionCancellation(navContext, tx);
                          },
                          icon: Icon(Icons.gavel_rounded,
                              size: 18, color: context.colors.negative),
                          label: Text(
                            'Ajukan Pembatalan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.colors.negative,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: context.colors.negative),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusCard),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        )
                      : OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      final provider = context.read<TransactionProvider>();
                      final ok = provider.undoTransaction(tx);
                      if (ok) {
                        try {
                          context
                              .read<SocialProvider>()
                              .revertContributionFromTransaction(tx);
                        } catch (_) {}
                      }
                      Navigator.pop(context);
                      if (ok) {
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                'Pencatatan "${tx.title}" dibatalkan & saldo dikembalikan.',
                              ),
                              backgroundColor: colors.primary,
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                      }
                    },
                    icon: Icon(
                      Icons.undo_rounded,
                      size: 18,
                      color: colors.negative,
                    ),
                    label: Text(
                      'Batalkan',
                      style: TextStyle(
                        color: colors.negative,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: colors.negative),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      'Tutup',
                      style: AppTextStyles.primaryButton.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toString();
    final fmt = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    final allTransactions =
        context.watch<TransactionProvider>().allTransactions;
    final filtered = _applyFilters(allTransactions);

    final double totalIn = filtered
        .where((t) => t.isIncome)
        .fold(0.0, (sum, t) => sum + t.amount);
    final double totalOut = filtered
        .where((t) => !t.isIncome)
        .fold(0.0, (sum, t) => sum + t.amount);

    // Breakdown kategori untuk transaksi terfilter (utamanya pengeluaran atau semua)
    final Map<TransactionCategory, double> catTotals = {};
    final targetForCat = _typeFilter == TransactionType.pemasukan
        ? filtered
        : filtered.where((t) => !t.isIncome);
    double catGrandTotal = 0;
    for (final tx in targetForCat) {
      catTotals[tx.category] = (catTotals[tx.category] ?? 0) + tx.amount;
      catGrandTotal += tx.amount;
    }
    final sortedCats = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      backgroundColor: colors.canvas,
      appBar: AppBar(
        backgroundColor: colors.canvas,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: colors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Rincian Arus Kas',
          style: AppTextStyles.pageTitle.copyWith(
            color: colors.textPrimary,
            fontSize: 18,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AiAnalystPage(),
                  ),
                );
              },
              icon: Icon(
                Icons.auto_awesome,
                size: 16,
                color: colors.primaryText,
              ),
              label: Text(
                'Analisis AI',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.primaryText,
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.sm,
          AppSpacing.pageHorizontal,
          AppSpacing.xxl,
        ),
        children: [
          // Filter Tipe: Semua / Pengeluaran / Pemasukan
          Row(
            children: [
              _FilterTabChip(
                label: 'Semua',
                selected: _typeFilter == null,
                onTap: () => setState(() => _typeFilter = null),
              ),
              const SizedBox(width: 8),
              _FilterTabChip(
                label: 'Pengeluaran',
                selected: _typeFilter == TransactionType.pengeluaran,
                onTap: () =>
                    setState(() => _typeFilter = TransactionType.pengeluaran),
              ),
              const SizedBox(width: 8),
              _FilterTabChip(
                label: 'Pemasukan',
                selected: _typeFilter == TransactionType.pemasukan,
                onTap: () =>
                    setState(() => _typeFilter = TransactionType.pemasukan),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.sm),

          // Filter Periode atau Tanggal Terpilih
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (_focusedDate != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text(
                        DateFormat('d MMM yyyy', locale).format(_focusedDate!),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.primaryText,
                        ),
                      ),
                      backgroundColor: colors.softSurface,
                      deleteIcon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: colors.primaryText,
                      ),
                      onDeleted: () => setState(() => _focusedDate = null),
                    ),
                  ),
                _PeriodFilterPill(
                  label: '7 Hari',
                  selected: _focusedDate == null && _periodDays == 7,
                  onTap: () => setState(() {
                    _focusedDate = null;
                    _periodDays = 7;
                  }),
                ),
                const SizedBox(width: 6),
                _PeriodFilterPill(
                  label: '30 Hari',
                  selected: _focusedDate == null && _periodDays == 30,
                  onTap: () => setState(() {
                    _focusedDate = null;
                    _periodDays = 30;
                  }),
                ),
                const SizedBox(width: 6),
                _PeriodFilterPill(
                  label: 'Semua Waktu',
                  selected: _focusedDate == null && _periodDays == 0,
                  onTap: () => setState(() {
                    _focusedDate = null;
                    _periodDays = 0;
                  }),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Kartu Ringkasan Periode
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pemasukan',
                        style: AppTextStyles.footnote.copyWith(
                          color: colors.mutedText,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fmt.format(totalIn),
                        style: AppTextStyles.billAmount.copyWith(
                          color: colors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 34, color: colors.border),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengeluaran',
                        style: AppTextStyles.footnote.copyWith(
                          color: colors.mutedText,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fmt.format(totalOut),
                        style: AppTextStyles.billAmount.copyWith(
                          color: colors.negative,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Distribusi Kategori
          if (sortedCats.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Distribusi Kategori',
              style: AppTextStyles.sectionTitle.copyWith(
                color: colors.textPrimary,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                children: sortedCats.take(4).map((entry) {
                  final pct =
                      catGrandTotal > 0 ? (entry.value / catGrandTotal) : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(
                              entry.key.icon,
                              size: 16,
                              color: entry.key.iconColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.key.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '${(pct * 100).toStringAsFixed(0)}% • ${fmt.format(entry.value)}',
                              style: AppTextStyles.billAmount.copyWith(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct.clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: colors.softSurface,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              entry.key.iconColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.lg),

          // Daftar Rincian Barang & Waktu Transaksi
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rincian Transaksi & Barang',
                style: AppTextStyles.sectionTitle.copyWith(
                  color: colors.textPrimary,
                  fontSize: 15,
                ),
              ),
              Text(
                '${filtered.length} transaksi',
                style: AppTextStyles.footnote.copyWith(
                  color: colors.mutedText,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                border: Border.all(color: colors.border),
              ),
              child: Center(
                child: Text(
                  'Belum ada transaksi pada filter ini.',
                  style: AppTextStyles.footnote.copyWith(
                    color: colors.mutedText,
                  ),
                ),
              ),
            )
          else
            ...filtered.map((tx) {
              final items = _extractPurchasedItems(tx);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  child: InkWell(
                    onTap: () => _openTransactionDetailModal(tx),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              RoundedSquareIcon(
                                icon: tx.category.icon,
                                backgroundColor: tx.category.iconBg,
                                iconColor: tx.category.iconColor,
                                size: 40,
                                iconSize: 20,
                                borderRadius: AppSpacing.radiusSm,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.title,
                                      style: AppTextStyles.billName.copyWith(
                                        color: colors.textPrimary,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      DateFormat(
                                        'EEE, d MMM yyyy • HH:mm',
                                        locale,
                                      ).format(tx.date),
                                      style: AppTextStyles.footnote.copyWith(
                                        color: colors.mutedText,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${tx.isIncome ? '+' : '−'}${fmt.format(tx.amount)}',
                                style: AppTextStyles.billAmount.copyWith(
                                  color: tx.isIncome
                                      ? colors.primaryText
                                      : colors.negative,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          if (items.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: items.take(4).map((item) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.softSurface,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _FilterTabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.softSurface : colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? colors.primary : colors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? colors.primaryText : colors.mutedText,
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(icon, size: 16, color: colors.primaryText),
        const SizedBox(width: 8),
        Text(
          '$label:',
          style: AppTextStyles.footnote.copyWith(
            color: colors.mutedText,
            fontSize: 12,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
