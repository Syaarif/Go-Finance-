import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/rounded_square_icon.dart';
import 'package:go_finance/features/analytics/models/financial_analysis_model.dart';
import 'package:go_finance/features/analytics/services/financial_ai_analyst_service.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Halaman AI Financial Analyst: analisis pengeluaran & pendapatan harian,
/// rekomendasi persentase tabungan, deteksi barang/pos yang perlu dikurangi,
/// serta kalkulator proyeksi uang yang dapat ditabung.
class AiAnalystPage extends StatefulWidget {
  final FinancialAiAnalystService? analystService;

  const AiAnalystPage({
    super.key,
    this.analystService,
  });

  @override
  State<AiAnalystPage> createState() => _AiAnalystPageState();
}

class _AiAnalystPageState extends State<AiAnalystPage> {
  late final FinancialAiAnalystService _service;
  FinancialAnalysisReport? _report;
  bool _isAnalyzingAi = false;
  int _periodDays = 30;
  final Set<String> _selectedCutIds = {};

  @override
  void initState() {
    super.initState();
    _service = widget.analystService ?? FinancialAiAnalystService();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runAnalysis(useGemini: true);
    });
  }

  Future<void> _runAnalysis({required bool useGemini}) async {
    final transactions = context.read<TransactionProvider>().allTransactions;

    // Tampilkan laporan lokal terlebih dahulu agar instan tanpa menunggu jaringan
    final localReport = _service.buildLocalReport(
      transactions: transactions,
      periodDays: _periodDays,
    );
    if (!mounted) return;
    setState(() {
      _report = localReport;
      _selectedCutIds
        ..clear()
        ..addAll(localReport.unnecessaryExpenses.map((e) => e.id));
      _isAnalyzingAi = useGemini && transactions.isNotEmpty;
    });

    if (!useGemini || transactions.isEmpty) return;

    final aiReport = await _service.analyze(
      transactions: transactions,
      periodDays: _periodDays,
      useGemini: true,
    );
    if (!mounted) return;
    setState(() {
      _report = aiReport;
      _isAnalyzingAi = false;
    });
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

    final report = _report;

    // Hitung simulasi tabungan berdasarkan pos pengurangan yang dipilih user
    double simulatedCutMonthly = 0;
    if (report != null) {
      for (final item in report.unnecessaryExpenses) {
        if (_selectedCutIds.contains(item.id)) {
          simulatedCutMonthly += item.potentialMonthlySaving;
        }
      }
    }
    final double baseMonthlyNet = report == null
        ? 0
        : math.max(
            0.0,
            report.projectedTotalMonthlySavings -
                report.potentialExtraMonthlySavings,
          );
    final double simulatedTotalMonthlySavings =
        baseMonthlyNet + simulatedCutMonthly;
    final double simulatedYearlySavings = simulatedTotalMonthlySavings * 12;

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
          'AI Financial Analyst',
          style: AppTextStyles.pageTitle.copyWith(
            color: colors.textPrimary,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Analisis Ulang dengan AI',
            onPressed:
                _isAnalyzingAi ? null : () => _runAnalysis(useGemini: true),
            icon: _isAnalyzingAi
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primaryText,
                    ),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    color: colors.primaryText,
                  ),
          ),
        ],
      ),
      body: report == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
                AppSpacing.pageHorizontal,
                AppSpacing.xxl,
              ),
              children: [
                // Pemilih rentang analisis harian
                Row(
                  children: [
                    _PeriodChip(
                      label: '7 Hari',
                      selected: _periodDays == 7,
                      onTap: () {
                        setState(() => _periodDays = 7);
                        _runAnalysis(useGemini: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _PeriodChip(
                      label: '30 Hari',
                      selected: _periodDays == 30,
                      onTap: () {
                        setState(() => _periodDays = 30);
                        _runAnalysis(useGemini: true);
                      },
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: report.isAiPowered
                            ? colors.softSurface
                            : colors.todayFill,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 13,
                            color: report.isAiPowered
                                ? colors.primaryText
                                : colors.todayRing,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isAnalyzingAi
                                ? 'Menganalisis...'
                                : (report.isAiPowered
                                    ? 'Gemini AI'
                                    : 'Analisis Lokal'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: report.isAiPowered
                                  ? colors.primaryText
                                  : colors.todayRing,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                // Hero Card: Proyeksi Uang yang Dapat Ditabung
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusNav),
                    boxShadow: [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'ESTIMASI TABUNGAN / BLN ($_periodDays HARI)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Skor ${report.healthScore}/100',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${fmt.format(simulatedTotalMonthlySavings)} / bln',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tambahan hemat ${fmt.format(simulatedCutMonthly)}/bln • Setara ${fmt.format(simulatedYearlySavings)}/tahun',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Metrik Harian: Rata-rata Pemasukan & Pengeluaran Harian
                Row(
                  children: [
                    Expanded(
                      child: _DailyMetricCard(
                        label: 'Rata-rata Masuk/Hr',
                        value: fmt.format(report.dailyAvgIncome),
                        icon: Icons.south_west_rounded,
                        accentColor: colors.primaryText,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _DailyMetricCard(
                        label: 'Rata-rata Keluar/Hr',
                        value: fmt.format(report.dailyAvgExpense),
                        icon: Icons.north_east_rounded,
                        accentColor: colors.negative,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                // Target Persentase Tabungan
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Target Persentase Tabungan',
                            style: AppTextStyles.sectionTitle.copyWith(
                              color: colors.textPrimary,
                              fontSize: 14,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.softSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Saran: ${report.recommendedSavingRatePercent.toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: colors.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (report.currentSavingRatePercent.clamp(0, 100) /
                                  math.max(
                                    1,
                                    report.recommendedSavingRatePercent,
                                  ))
                              .clamp(0.0, 1.0),
                          minHeight: 10,
                          backgroundColor: colors.softSurface,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            report.currentSavingRatePercent >=
                                    report.recommendedSavingRatePercent
                                ? colors.primary
                                : colors.warning,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Saat ini: ${report.currentSavingRatePercent.toStringAsFixed(1)}%',
                            style: AppTextStyles.footnote.copyWith(
                              color: colors.mutedText,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Target ideal: ${fmt.format(report.recommendedMonthlySavings)}/bln',
                            style: AppTextStyles.footnote.copyWith(
                              color: colors.primaryText,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // Ringkasan & Saran AI Analyst
                Text(
                  'Saran Penyesuaian AI Analyst',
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.aiHeadline,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...report.aiRecommendations.map(
                        (tip) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                                color: colors.primaryText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tip,
                                  style: AppTextStyles.footnote.copyWith(
                                    color: colors.textPrimary,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // Daftar Pengeluaran Tidak Penting (Interaktif untuk Simulasi)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Barang/Pos yang Bisa Dikurangi',
                        style: AppTextStyles.sectionTitle.copyWith(
                          color: colors.textPrimary,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Text(
                      'Centang untuk simulasi',
                      style: AppTextStyles.footnote.copyWith(
                        color: colors.mutedText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                if (report.unnecessaryExpenses.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusCard),
                      border: Border.all(color: colors.border),
                    ),
                    child: Center(
                      child: Text(
                        'Belum ada pengeluaran non-esensial yang terdeteksi.',
                        style: AppTextStyles.footnote.copyWith(
                          color: colors.mutedText,
                        ),
                      ),
                    ),
                  )
                else
                  ...report.unnecessaryExpenses.map((item) {
                    final checked = _selectedCutIds.contains(item.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Material(
                        color: colors.surface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (checked) {
                                _selectedCutIds.remove(item.id);
                              } else {
                                _selectedCutIds.add(item.id);
                              }
                            });
                          },
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusCard),
                          child: Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusCard),
                              border: Border.all(
                                color: checked
                                    ? colors.primary.withValues(alpha: 0.45)
                                    : colors.border,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  value: checked,
                                  activeColor: colors.primary,
                                  onChanged: (val) {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      if (val == true) {
                                        _selectedCutIds.add(item.id);
                                      } else {
                                        _selectedCutIds.remove(item.id);
                                      }
                                    });
                                  },
                                ),
                                RoundedSquareIcon(
                                  icon: item.category.icon,
                                  backgroundColor: item.category.iconBg,
                                  iconColor: item.category.iconColor,
                                  size: 38,
                                  iconSize: 18,
                                  borderRadius: AppSpacing.radiusSm,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.title,
                                              style: AppTextStyles.billName
                                                  .copyWith(
                                                color: colors.textPrimary,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.softSurface,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '-${item.suggestedCutPercent}%',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: colors.primaryText,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        item.reason,
                                        style: AppTextStyles.footnote.copyWith(
                                          color: colors.mutedText,
                                          fontSize: 11,
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Hemat +${fmt.format(item.potentialMonthlySaving)}/bln',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: colors.primaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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

class _PeriodChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodChip({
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
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? colors.primary : colors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : colors.mutedText,
          ),
        ),
      ),
    );
  }
}

class _DailyMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;

  const _DailyMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: accentColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.footnote.copyWith(
                    color: colors.mutedText,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billAmount.copyWith(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
