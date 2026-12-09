import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

enum _LedgerFilter { all, inflow, outflow }

/// Buku besar mutasi kas organisasi (desain A09): setoran, pengeluaran,
/// dan pengembalian dari undo.
class TreasuryHistoryPage extends StatefulWidget {
  final String orgId;
  const TreasuryHistoryPage({super.key, required this.orgId});

  @override
  State<TreasuryHistoryPage> createState() => _TreasuryHistoryPageState();
}

class _TreasuryHistoryPageState extends State<TreasuryHistoryPage> {
  _LedgerFilter _filter = _LedgerFilter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<OrganizationProvider>().loadDetail(widget.orgId));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrganizationProvider>();
    final detail = provider.detailOf(widget.orgId);
    final logs = [...(detail?.treasuryLogs ?? const <TreasuryLog>[])]
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));
    final filtered = logs.where((l) => switch (_filter) {
          _LedgerFilter.all => true,
          _LedgerFilter.inflow => l.isInflow,
          _LedgerFilter.outflow => !l.isInflow,
        });

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Riwayat Kas'),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: context.colors.primary,
          onRefresh: () => provider.loadDetail(widget.orgId),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
            children: [
              GfCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Saldo Kas Saat Ini',
                              style: AppTextStyles.footnote.copyWith(
                                  color: context.colors.mutedText,
                                  fontSize: 12)),
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatRupiah(
                                  detail?.organization.treasuryBalance ?? 0),
                              style: AppTextStyles.billAmount.copyWith(
                                color: context.colors.textPrimary,
                                fontSize: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _totalBox(
                            context,
                            'Total Kas Masuk',
                            formatRupiah(detail?.totalIn ?? 0, signed: true),
                            context.colors.primaryText,
                            context.colors.softSurface,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _totalBox(
                            context,
                            'Total Kas Keluar',
                            formatRupiah(detail?.totalOut ?? 0,
                                signed: true, positive: false),
                            context.colors.negative,
                            context.colors.negative.withValues(alpha: 0.08),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _chip('Semua', _LedgerFilter.all),
                  _chip('Kas Masuk', _LedgerFilter.inflow),
                  _chip('Kas Keluar', _LedgerFilter.outflow),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (detail == null)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.section),
                  child: Center(
                      child: CircularProgressIndicator(
                          color: context.colors.primary)),
                )
              else if (filtered.isEmpty)
                const GfEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Belum ada mutasi kas',
                )
              else
                for (final l in filtered) ...[
                  _LedgerTile(log: l),
                  const SizedBox(height: AppSpacing.sm),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _totalBox(BuildContext context, String label, String value,
      Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote
                  .copyWith(color: context.colors.mutedText, fontSize: 10.5)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: AppTextStyles.billAmount
                    .copyWith(color: color, fontSize: 14)),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, _LedgerFilter f) {
    final selected = _filter == f;
    return GestureDetector(
      onTap: () => setState(() => _filter = f),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? context.colors.primary : context.colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? context.colors.primary : context.colors.border),
        ),
        child: Text(
          label,
          style: AppTextStyles.footnote.copyWith(
            color: selected ? Colors.white : context.colors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _LedgerTile extends StatelessWidget {
  final TreasuryLog log;
  const _LedgerTile({required this.log});

  @override
  Widget build(BuildContext context) {
    final inflow = log.isInflow;
    final color = inflow ? context.colors.primaryText : context.colors.negative;
    final icon = switch (log.type) {
      TreasuryLogType.deposit => Icons.south_rounded,
      TreasuryLogType.undoRefund => Icons.undo_rounded,
      TreasuryLogType.expense => Icons.shopping_bag_outlined,
      TreasuryLogType.other => Icons.swap_vert_rounded,
    };
    final subtitleParts = [
      if (log.actorName.isNotEmpty) 'Oleh: ${log.actorName}',
      formatGfDate(log.createdAt),
    ];
    return GfCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: inflow
                  ? context.colors.softSurface
                  : context.colors.negative.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.note.isEmpty ? log.typeLabel : log.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                    color: context.colors.textPrimary,
                    fontSize: 13,
                  ),
                ),
                Text(
                  subtitleParts.join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            formatRupiah(log.amount, signed: true, positive: inflow),
            style: AppTextStyles.billAmount.copyWith(color: color, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
