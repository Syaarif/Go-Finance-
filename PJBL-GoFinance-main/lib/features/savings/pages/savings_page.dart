import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/features/savings/models/savings_target.dart';
import 'package:go_finance/features/savings/pages/create_savings_target_page.dart';
import 'package:go_finance/features/savings/providers/savings_provider.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

class SavingsPage extends StatelessWidget {
  const SavingsPage({super.key});

  Future<void> _createTarget(BuildContext context) async {
    final target = await Navigator.of(context).push<SavingsTarget>(
      MaterialPageRoute(builder: (_) => const CreateSavingsTargetPage()),
    );
    if (target != null && context.mounted) {
      context.read<SavingsProvider>().addTarget(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final targets = context.watch<SavingsProvider>().targets;
    final isEmpty = targets.isEmpty;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageHorizontal,
                AppSpacing.lg,
                AppSpacing.pageHorizontal,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.targetSavings,
                      style: AppTextStyles.pageTitle.copyWith(
                        color: context.colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton(
                    key: const Key('btn_add_savings_target'),
                    tooltip: l10n.createSavingsTargetTooltip,
                    onPressed: () => _createTarget(context),
                    icon: Icon(Icons.add_rounded,
                        color: context.colors.primaryText,
                        size: AppSpacing.navIconSize),
                  ),
                ],
              ),
            ),
            if (!isEmpty)
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal,
                    0,
                    AppSpacing.pageHorizontal,
                    AppSpacing.xxl,
                  ),
                  children: [
                    _SavingsSummary(
                      totalSaved: context.watch<SavingsProvider>().totalSaved,
                      targetCount: targets.length,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      l10n.activeTargets,
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ...targets.map(
                      (target) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: _TargetCard(target: target),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _SavingHabitCard(target: targets.first),
                    const SizedBox(height: AppSpacing.lg),
                    const _MonthlyActivity(),
                  ],
                ),
              ),
            if (isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.pageHorizontal,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.savings_rounded,
                          size: 72,
                          color: context.colors.primaryText
                              .withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          l10n.startSavingTitle,
                          style: AppTextStyles.pageTitle.copyWith(
                            color: context.colors.textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          l10n.savingEmptyMessage,
                          style: AppTextStyles.billMeta.copyWith(
                            color: context.colors.mutedText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton.icon(
                          onPressed: () => _createTarget(context),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(l10n.createFirstSavings),
                          style: FilledButton.styleFrom(
                            backgroundColor: context.colors.primary,
                            foregroundColor:
                                Theme.of(context).colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusCard,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: NavTab.savings),
    );
  }
}

class _SavingsSummary extends StatelessWidget {
  final double totalSaved;
  final int targetCount;

  const _SavingsSummary({required this.totalSaved, required this.targetCount});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final onPrimary = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Theme.of(context).colorScheme.onPrimary;
    final money = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(totalSaved);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        gradient: LinearGradient(
          colors: [context.colors.primary, context.colors.deepGreen],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  l10n.totalSavings,
                  style: AppTextStyles.footnote.copyWith(
                    color: onPrimary.withValues(alpha: 0.82),
                  ),
                ),
                Text(
                  money,
                  style: AppTextStyles.pageTitle.copyWith(
                    color: onPrimary,
                  ),
                ),
                Text(
                  l10n.collectedFromTargets(targetCount),
                  style: AppTextStyles.billRemainingDays.copyWith(
                    color: onPrimary.withValues(alpha: 0.8),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            width: AppSpacing.cardIconContainerSize,
            height: AppSpacing.cardIconContainerSize,
            decoration: BoxDecoration(
              color: context.colors.surface,
              shape: BoxShape.circle,
            ),
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Image.asset(
              'assets/images/piggy_icon.png',
              errorBuilder: (_, __, ___) => Icon(
                Icons.savings_rounded,
                color: context.colors.primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  final SavingsTarget target;

  const _TargetCard({required this.target});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final money = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final percent = (target.progress * 100).round();
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(
          color: context.colors.border,
          width: AppSpacing.borderThin,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: AppSpacing.billIconCircleSize,
            height: AppSpacing.billIconCircleSize,
            decoration: BoxDecoration(
              color: context.colors.softSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.savings_rounded,
                color: context.colors.primaryText,
                size: AppSpacing.billIconSize),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(target.name,
                    style: AppTextStyles.billName.copyWith(
                      color: context.colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.savedAmountSummary(
                    money.format(target.savedAmount),
                    money.format(target.amount),
                  ),
                  style: AppTextStyles.billMeta.copyWith(
                    color: context.colors.mutedText,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                  child: LinearProgressIndicator(
                    value: target.progress,
                    minHeight: AppSpacing.calendarDotSize,
                    backgroundColor: context.colors.softSurface,
                    color: context.colors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        l10n.targetReached(percent),
                        style: AppTextStyles.billRemainingDays.copyWith(
                          color: context.colors.primaryText,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        l10n.targetDate(
                          DateFormat('d MMM yyyy', locale)
                              .format(target.targetDate),
                        ),
                        style: AppTextStyles.billRemainingDays.copyWith(
                          color: context.colors.mutedText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SavingHabitCard extends StatelessWidget {
  final SavingsTarget target;

  const _SavingHabitCard({required this.target});

  void _openDailyCheckIn(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DailyCheckInSheet(initialTarget: target),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final savings = context.watch<SavingsProvider>();
    final checkedToday = savings.hasCheckedInToday;
    final streak = savings.currentStreak;
    final interval = target.intervalDays == 1
        ? l10n.everyDay
        : target.intervalDays == 7
            ? l10n.everyWeek
            : l10n.everyDays(target.intervalDays);

    return Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      child: InkWell(
        key: const Key('btn_daily_savings_checkin'),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        onTap: () => _openDailyCheckIn(context),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            border: Border.all(
              color: checkedToday
                  ? context.colors.primary.withValues(alpha: 0.45)
                  : context.colors.border,
              width: AppSpacing.borderThin,
            ),
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: AppSpacing.billIconCircleSize / 2,
                backgroundColor: checkedToday
                    ? context.colors.softSurface
                    : context.colors.todayFill,
                child: Icon(
                  checkedToday
                      ? Icons.check_circle_rounded
                      : Icons.local_fire_department_rounded,
                  color: checkedToday
                      ? context.colors.primaryText
                      : context.colors.warningText,
                  size: AppSpacing.billIconSize,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.savingHabitTitle,
                      style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                    Text(
                      checkedToday
                          ? 'Sudah check-in hari ini · Streak $streak hari'
                          : streak > 0
                              ? '${l10n.checkInNotDone} · Streak $streak hari'
                              : l10n.checkInNotDone,
                      style: AppTextStyles.billMeta.copyWith(
                        color: checkedToday
                            ? context.colors.primaryText
                            : context.colors.mutedText,
                      ),
                    ),
                    Text(
                      l10n.targetPrefix(interval),
                      style: AppTextStyles.billMeta.copyWith(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: checkedToday
                      ? context.colors.softSurface
                      : context.colors.primary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  checkedToday ? 'Tambah' : 'Check-in',
                  style: AppTextStyles.sectionAction.copyWith(
                    color: checkedToday
                        ? context.colors.primaryText
                        : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyCheckInSheet extends StatefulWidget {
  final SavingsTarget initialTarget;

  const _DailyCheckInSheet({required this.initialTarget});

  @override
  State<_DailyCheckInSheet> createState() => _DailyCheckInSheetState();
}

class _DailyCheckInSheetState extends State<_DailyCheckInSheet> {
  late String _selectedTargetId;
  final _amountCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  static const List<int> _quickAmounts = [10000, 25000, 50000, 100000];

  @override
  void initState() {
    super.initState();
    _selectedTargetId = widget.initialTarget.id;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(
      _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Masukkan nominal tabungan lebih dari Rp 0');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    TransactionProvider? txProvider;
    try {
      txProvider = context.read<TransactionProvider>();
    } catch (_) {
      txProvider = null;
    }

    final ok = await context.read<SavingsProvider>().dailyCheckIn(
          targetId: _selectedTargetId,
          amount: amount,
          txProvider: txProvider,
        );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _submitting = false;
        _error = 'Saldo aktif tidak mencukupi untuk setoran ini.';
      });
      return;
    }

    final formatted = NumberFormat.decimalPattern('id').format(amount.round());
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Check-in berhasil! Rp $formatted masuk ke tabungan.'),
          backgroundColor: context.colors.primary,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final targets = context.watch<SavingsProvider>().targets;
    TransactionProvider? txProvider;
    try {
      txProvider = context.watch<TransactionProvider>();
    } catch (_) {
      txProvider = null;
    }
    final fmt = NumberFormat.decimalPattern('id');

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusSheet),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.md,
          AppSpacing.pageHorizontal,
          AppSpacing.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Check-in Harian Tabungan',
                style: AppTextStyles.sheetTitle.copyWith(
                  color: context.colors.textPrimary,
                ),
              ),
              if (txProvider != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Saldo aktif tersedia: Rp ${fmt.format(txProvider.saldoAktif.round())}',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                  ),
                ),
              ],
              if (targets.length > 1) ...[
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  value: _selectedTargetId,
                  decoration: InputDecoration(
                    labelText: 'Pilih Target Tabungan',
                    filled: true,
                    fillColor: context.colors.canvas,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: BorderSide(color: context.colors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: BorderSide(color: context.colors.border),
                    ),
                  ),
                  items: targets
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(t.name),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedTargetId = val);
                  },
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: _quickAmounts
                    .map(
                      (amt) => ActionChip(
                        label: Text('Rp ${fmt.format(amt)}'),
                        backgroundColor: context.colors.softSurface,
                        labelStyle: AppTextStyles.footnote.copyWith(
                          color: context.colors.primaryText,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(color: context.colors.border),
                        onPressed: () {
                          _amountCtrl.text = amt.toString();
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTextStyles.inputText.copyWith(
                  color: context.colors.textPrimary,
                ),
                decoration: InputDecoration(
                  labelText: 'Nominal Setoran Tabungan',
                  prefixText: 'Rp ',
                  filled: true,
                  fillColor: context.colors.canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide: BorderSide(color: context.colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide: BorderSide(color: context.colors.border),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.negative,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: AppSpacing.buttonHeight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                  ),
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Check-in & Masukkan ke Tabungan',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlyActivity extends StatelessWidget {
  const _MonthlyActivity();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final savings = context.watch<SavingsProvider>();
    final checkedDays = savings.checkedInDaysForMonth(now.year, now.month);
    final firstWeekday = DateTime(now.year, now.month, 1).weekday % 7;
    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    final month = DateFormat('MMMM yyyy', locale).format(now);
    final cells = <Widget>[];
    for (var index = 0; index < 7; index++) {
      final weekday =
          DateFormat('E', locale).format(DateTime(2023, 1, index + 1));
      cells.add(Center(
        child: Text(
          weekday,
          style: AppTextStyles.weekdayLabel.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
      ));
    }
    for (var i = 0; i < firstWeekday; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final isToday = day == now.day;
      final isChecked = checkedDays.contains(day);
      cells.add(Center(
        child: Container(
          width: AppSpacing.calendarDaySize,
          height: AppSpacing.calendarDaySize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isChecked
                ? context.colors.primary
                : isToday
                    ? context.colors.todayFill
                    : context.colors.canvas.withValues(alpha: 0),
            shape: BoxShape.circle,
            border: isToday && !isChecked
                ? Border.all(color: context.colors.todayRing)
                : null,
          ),
          child: Text('$day',
              style: ((isToday || isChecked)
                      ? AppTextStyles.calendarDayBold
                      : AppTextStyles.calendarDay)
                  .copyWith(
                color: isChecked ? Colors.white : context.colors.textPrimary,
              )),
        ),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(
          color: context.colors.border,
          width: AppSpacing.borderThin,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  l10n.monthlyActivity,
                  style: AppTextStyles.sectionTitle.copyWith(
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  month,
                  style: AppTextStyles.billMeta.copyWith(
                    color: context.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: AppSpacing.xs,
            crossAxisSpacing: AppSpacing.xxs,
            childAspectRatio: 1.0,
            children: cells,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            checkedDays.isEmpty
                ? l10n.noMonthlyCheckIn
                : '${checkedDays.length} hari check-in tabungan bulan ini',
            style: AppTextStyles.footnote.copyWith(
              color: checkedDays.isEmpty
                  ? context.colors.mutedText
                  : context.colors.primaryText,
            ),
          ),
        ],
      ),
    );
  }
}
