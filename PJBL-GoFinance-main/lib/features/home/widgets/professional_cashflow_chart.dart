import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';

/// Callback saat pengguna menekan area chart / ringkasan untuk membuka halaman detail.
typedef CashflowDetailCallback = void Function({
  TransactionType? initialTypeFilter,
  DateTime? focusedDate,
  int periodDays,
});

/// Widget chart profesional untuk menampilkan pemasukan, pengeluaran,
/// metrik ringkasan, garis rata-rata/tren, dan navigasi ke halaman detail.
class ProfessionalCashflowChart extends StatefulWidget {
  final List<TransactionModel> transactions;
  final CashflowDetailCallback onOpenDetail;

  const ProfessionalCashflowChart({
    super.key,
    required this.transactions,
    required this.onOpenDetail,
  });

  @override
  State<ProfessionalCashflowChart> createState() =>
      _ProfessionalCashflowChartState();
}

class _ProfessionalCashflowChartState extends State<ProfessionalCashflowChart> {
  int _periodDays = 7;
  int? _selectedIndex;

  List<_ChartDayBucket> _buildBuckets() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return List.generate(_periodDays, (i) {
      final day = today.subtract(Duration(days: _periodDays - 1 - i));
      double income = 0;
      double expense = 0;
      int count = 0;
      for (final tx in widget.transactions) {
        if (tx.date.year == day.year &&
            tx.date.month == day.month &&
            tx.date.day == day.day) {
          count++;
          if (tx.isIncome) {
            income += tx.amount;
          } else {
            expense += tx.amount;
          }
        }
      }
      return _ChartDayBucket(
        date: day,
        income: income,
        expense: expense,
        txCount: count,
      );
    });
  }

  String _formatCompact(double value, String locale) {
    if (value == 0) return '0';
    if (value >= 1000000) {
      final jt = value / 1000000;
      return '${jt.toStringAsFixed(jt >= 10 || jt == jt.roundToDouble() ? 0 : 1)}jt';
    }
    if (value >= 1000) {
      final rb = value / 1000;
      return '${rb.toStringAsFixed(0)}rb';
    }
    return NumberFormat.compact(locale: locale).format(value);
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final colors = context.colors;
    final fmtCurrency = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    );

    final buckets = _buildBuckets();
    final double totalIncome =
        buckets.fold(0.0, (sum, b) => sum + b.income);
    final double totalExpense =
        buckets.fold(0.0, (sum, b) => sum + b.expense);
    final double netCashflow = totalIncome - totalExpense;
    final double savingRate =
        totalIncome > 0 ? ((netCashflow / totalIncome) * 100) : 0;

    double maxVal = 100000;
    for (final b in buckets) {
      if (b.income > maxVal) maxVal = b.income;
      if (b.expense > maxVal) maxVal = b.expense;
    }
    // Bulatkan batas atas sumbu Y agar rapi
    final double niceMax = _niceCeiling(maxVal);
    final double avgExpense = totalExpense / _periodDays;

    final int? safeSelected =
        (_selectedIndex != null && _selectedIndex! < buckets.length)
            ? _selectedIndex
            : null;
    final _ChartDayBucket? selectedBucket =
        safeSelected != null ? buckets[safeSelected] : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: colors.deepGreen.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Judul + Pemilih Periode + Tombol Detail
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Arus Kas & Tren Harian',
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ketuk grafik atau kartu untuk rincian barang',
                      style: AppTextStyles.footnote.copyWith(
                        color: colors.mutedText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onOpenDetail(periodDays: _periodDays);
                },
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.softSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Detail',
                        style: AppTextStyles.sectionAction.copyWith(
                          color: colors.primaryText,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 11,
                        color: colors.primaryText,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Period Selector + Saving Rate Badge
          Row(
            children: [
              _PeriodChip(
                label: '7H',
                selected: _periodDays == 7,
                onTap: () => setState(() {
                  _periodDays = 7;
                  _selectedIndex = null;
                }),
              ),
              const SizedBox(width: 6),
              _PeriodChip(
                label: '14H',
                selected: _periodDays == 14,
                onTap: () => setState(() {
                  _periodDays = 14;
                  _selectedIndex = null;
                }),
              ),
              const SizedBox(width: 6),
              _PeriodChip(
                label: '30H',
                selected: _periodDays == 30,
                onTap: () => setState(() {
                  _periodDays = 30;
                  _selectedIndex = null;
                }),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: netCashflow >= 0
                      ? colors.softSurface
                      : colors.negative.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      netCashflow >= 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 13,
                      color: netCashflow >= 0
                          ? colors.primaryText
                          : colors.negative,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      totalIncome > 0
                          ? 'Tabung ${savingRate.toStringAsFixed(0)}%'
                          : 'Net ${_formatCompact(netCashflow, locale)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: netCashflow >= 0
                            ? colors.primaryText
                            : colors.negative,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // KPI Summary Cards: Pemasukan & Pengeluaran (Tappable!)
          Row(
            children: [
              Expanded(
                child: _KpiSummaryTile(
                  label: 'Pemasukan',
                  amount: fmtCurrency.format(totalIncome),
                  color: colors.primary,
                  textColor: colors.primaryText,
                  icon: Icons.arrow_downward_rounded,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onOpenDetail(
                      initialTypeFilter: TransactionType.pemasukan,
                      periodDays: _periodDays,
                    );
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _KpiSummaryTile(
                  label: 'Pengeluaran',
                  amount: fmtCurrency.format(totalExpense),
                  color: colors.negative,
                  textColor: colors.negative,
                  icon: Icons.arrow_upward_rounded,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onOpenDetail(
                      initialTypeFilter: TransactionType.pengeluaran,
                      periodDays: _periodDays,
                    );
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Interactive Selected Day Tooltip Banner
          if (selectedBucket != null)
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onOpenDetail(
                  focusedDate: selectedBucket.date,
                  periodDays: _periodDays,
                );
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.softSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEEE, d MMM yyyy', locale)
                                .format(selectedBucket.date),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Text(
                                '+${fmtCurrency.format(selectedBucket.income)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.primaryText,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '−${fmtCurrency.format(selectedBucket.expense)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.negative,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Lihat (${selectedBucket.txCount})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Custom Painted Chart Area
          SizedBox(
            height: 172,
            child: LayoutBuilder(
              builder: (context, constraints) {
                const double leftAxisWidth = 44.0;
                const double bottomLabelHeight = 24.0;
                final double plotWidth =
                    math.max(40, constraints.maxWidth - leftAxisWidth);

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final localX = details.localPosition.dx - leftAxisWidth;
                    if (localX < 0 || localX > plotWidth) {
                      widget.onOpenDetail(periodDays: _periodDays);
                      return;
                    }
                    final colWidth = plotWidth / buckets.length;
                    final tappedIdx =
                        (localX / colWidth).floor().clamp(0, buckets.length - 1);
                    HapticFeedback.selectionClick();
                    if (_selectedIndex == tappedIdx) {
                      // Ketuk dua kali pada hari yang sama -> langsung buka halaman detail hari itu
                      widget.onOpenDetail(
                        focusedDate: buckets[tappedIdx].date,
                        periodDays: _periodDays,
                      );
                    } else {
                      setState(() => _selectedIndex = tappedIdx);
                    }
                  },
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, 172),
                    painter: _ProfessionalChartPainter(
                      buckets: buckets,
                      maxValue: niceMax,
                      avgExpense: avgExpense,
                      selectedIndex: safeSelected,
                      leftAxisWidth: leftAxisWidth,
                      bottomLabelHeight: bottomLabelHeight,
                      incomeColor: colors.primary,
                      expenseColor: colors.negative,
                      gridColor: colors.border,
                      labelColor: colors.mutedText,
                      highlightBg: colors.softSurface,
                      locale: locale,
                      formatCompact: (v) => _formatCompact(v, locale),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Legend + Rata-rata Harian
          Row(
            children: [
              _LegendDot(color: colors.primary, label: 'Pemasukan'),
              const SizedBox(width: AppSpacing.md),
              _LegendDot(color: colors.negative, label: 'Pengeluaran'),
              const SizedBox(width: AppSpacing.md),
              _DashedLegendItem(
                color: colors.warningText,
                label: 'Rata-rata ${_formatCompact(avgExpense, locale)}/hr',
              ),
            ],
          ),
        ],
      ),
    );
  }

  double _niceCeiling(double val) {
    if (val <= 0) return 100000;
    final exp = (math.log(val) / math.ln10).floor();
    final base = math.pow(10, exp).toDouble();
    final normalized = val / base;
    double nice;
    if (normalized <= 1) {
      nice = 1;
    } else if (normalized <= 2) {
      nice = 2;
    } else if (normalized <= 5) {
      nice = 5;
    } else {
      nice = 10;
    }
    return nice * base;
  }
}

class _ChartDayBucket {
  final DateTime date;
  final double income;
  final double expense;
  final int txCount;

  const _ChartDayBucket({
    required this.date,
    required this.income,
    required this.expense,
    required this.txCount,
  });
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.canvas,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? colors.primary : colors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : colors.mutedText,
          ),
        ),
      ),
    );
  }
}

class _KpiSummaryTile extends StatelessWidget {
  final String label;
  final String amount;
  final Color color;
  final Color textColor;
  final IconData icon;
  final VoidCallback onTap;

  const _KpiSummaryTile({
    required this.label,
    required this.amount,
    required this.color,
    required this.textColor,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.canvas,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: textColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.footnote.copyWith(
                        fontSize: 10,
                        color: colors.mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      amount,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.billAmount.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: colors.mutedText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppTextStyles.footnote.copyWith(
            color: context.colors.mutedText,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _DashedLegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _DashedLegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 2,
          color: color,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppTextStyles.footnote.copyWith(
            color: context.colors.mutedText,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _ProfessionalChartPainter extends CustomPainter {
  final List<_ChartDayBucket> buckets;
  final double maxValue;
  final double avgExpense;
  final int? selectedIndex;
  final double leftAxisWidth;
  final double bottomLabelHeight;
  final Color incomeColor;
  final Color expenseColor;
  final Color gridColor;
  final Color labelColor;
  final Color highlightBg;
  final String locale;
  final String Function(double) formatCompact;

  _ProfessionalChartPainter({
    required this.buckets,
    required this.maxValue,
    required this.avgExpense,
    required this.selectedIndex,
    required this.leftAxisWidth,
    required this.bottomLabelHeight,
    required this.incomeColor,
    required this.expenseColor,
    required this.gridColor,
    required this.labelColor,
    required this.highlightBg,
    required this.locale,
    required this.formatCompact,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double plotWidth = size.width - leftAxisWidth;
    final double plotHeight = size.height - bottomLabelHeight - 8;
    const double topPad = 8.0;

    // 1. Grid lines & Y-axis labels (0%, 50%, 100%)
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;

    for (int step = 0; step <= 2; step++) {
      final ratio = step / 2.0;
      final y = topPad + plotHeight * (1 - ratio);
      _drawDashedLine(
        canvas,
        Offset(leftAxisWidth, y),
        Offset(size.width, y),
        gridPaint,
      );

      final val = maxValue * ratio;
      final tp = TextPainter(
        text: TextSpan(
          text: formatCompact(val),
          style: TextStyle(
            fontSize: 10,
            color: labelColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: leftAxisWidth - 6);
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    if (buckets.isEmpty) return;

    final double colWidth = plotWidth / buckets.length;
    final double barWidth = buckets.length <= 7
        ? 11.0
        : (buckets.length <= 14 ? 6.5 : 3.5);
    final double barGap = buckets.length <= 7 ? 3.5 : 1.5;

    // 2. Highlight selected column
    if (selectedIndex != null) {
      final colX = leftAxisWidth + selectedIndex! * colWidth;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(colX + 2, topPad, colWidth - 4, plotHeight),
        const Radius.circular(8),
      );
      canvas.drawRRect(rect, Paint()..color = highlightBg);
    }

    // 3. Draw bars
    for (int i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      final centerX = leftAxisWidth + i * colWidth + colWidth / 2;
      final bool isSelected = selectedIndex == i;

      final double inH = b.income <= 0
          ? 3.0
          : ((b.income / maxValue) * plotHeight).clamp(4.0, plotHeight);
      final double outH = b.expense <= 0
          ? 3.0
          : ((b.expense / maxValue) * plotHeight).clamp(4.0, plotHeight);

      final double inLeft = centerX - barWidth - barGap / 2;
      final double outLeft = centerX + barGap / 2;
      final double baseBottom = topPad + plotHeight;

      final inPaint = Paint()
        ..color = isSelected
            ? incomeColor
            : incomeColor.withValues(alpha: b.income > 0 ? 0.88 : 0.25);
      final outPaint = Paint()
        ..color = isSelected
            ? expenseColor
            : expenseColor.withValues(alpha: b.expense > 0 ? 0.88 : 0.25);

      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(inLeft, baseBottom - inH, barWidth, inH),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        inPaint,
      );

      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(outLeft, baseBottom - outH, barWidth, outH),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        outPaint,
      );

      // X-axis label
      final bool showLabel = buckets.length <= 7 ||
          (buckets.length <= 14 && i % 2 == 0) ||
          (buckets.length > 14 && (i % 5 == 0 || i == buckets.length - 1));

      if (showLabel) {
        final labelText = buckets.length <= 7
            ? DateFormat('EEE', locale).format(b.date)
            : DateFormat('d/M', locale).format(b.date);
        final tp = TextPainter(
          text: TextSpan(
            text: labelText,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              color: isSelected ? incomeColor : labelColor,
            ),
          ),
          textDirection: ui.TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(centerX - tp.width / 2, topPad + plotHeight + 6),
        );
      }
    }

    // 4. Average daily expense reference line
    if (avgExpense > 0) {
      final avgY = topPad +
          plotHeight * (1 - (avgExpense / maxValue).clamp(0.0, 1.0));
      final avgPaint = Paint()
        ..color = const Color(0xFFC89222).withValues(alpha: 0.75)
        ..strokeWidth = 1.5;
      _drawDashedLine(
        canvas,
        Offset(leftAxisWidth, avgY),
        Offset(size.width, avgY),
        avgPaint,
      );
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    const double dashWidth = 4;
    const double dashSpace = 4;
    double startX = p1.dx;
    while (startX < p2.dx) {
      final endX = math.min(startX + dashWidth, p2.dx);
      canvas.drawLine(Offset(startX, p1.dy), Offset(endX, p1.dy), paint);
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _ProfessionalChartPainter oldDelegate) {
    return oldDelegate.buckets != buckets ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.avgExpense != avgExpense;
  }
}
