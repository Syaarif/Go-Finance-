import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/rounded_square_icon.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/pages/numpad_page.dart';
import 'package:go_finance/features/transactions/utils/transaction_localization.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

/// Halaman form tambah transaksi (03_Tambah_Transaksi).
class AddTransactionPage extends StatefulWidget {
  const AddTransactionPage({super.key});

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  TransactionType _type = TransactionType.pengeluaran;
  TransactionCategory? _selectedCategory;
  IncomeFrequency _incomeFrequency = IncomeFrequency.harian;
  double _amount = 0;
  DateTime _date = DateTime.now();
  final _noteController = TextEditingController();
  final _noteFocus = FocusNode();

  String _formattedAmount(String locale) {
    if (_amount == 0) return 'Rp 0';
    return NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(_amount);
  }

  String _formattedDate(String locale) =>
      DateFormat('d MMMM yyyy', locale).format(_date);

  bool get _isValid =>
      _amount > 0 &&
      (_type == TransactionType.pemasukan || _selectedCategory != null);

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    _noteController.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  Future<void> _openNumpad() async {
    final result = await Navigator.of(context).push<double>(
      PageRouteBuilder(
        pageBuilder: (_, anim, __) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(
                CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
            child: NumpadPage(initialAmount: _amount),
          ),
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
    if (result != null) setState(() => _amount = result);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: Localizations.localeOf(context),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: AppColors.surface,
            surface: AppColors.canvas,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickCategory() async {
    final result = await showModalBottomSheet<TransactionCategory>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _CategoryPicker(selected: _selectedCategory),
    );
    if (result != null) setState(() => _selectedCategory = result);
  }

  void _save() {
    if (!_isValid) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.transactionFormIncomplete,
              style: AppTextStyles.primaryButton),
          backgroundColor: AppColors.negative,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    final resolvedCategory = _type == TransactionType.pemasukan
        ? TransactionCategory.gaji
        : _selectedCategory!;
    final noteText = _noteController.text.trim();
    final isMonthly = _incomeFrequency == IncomeFrequency.bulanan;
    final incomeLabel =
        isMonthly ? 'Pemasukan Bulanan' : 'Pemasukan Harian';
    final titleText = (_type == TransactionType.pemasukan)
        ? (noteText.isNotEmpty ? noteText : incomeLabel)
        : resolvedCategory.label;
    final subtitleText = (_type == TransactionType.pemasukan)
        ? incomeLabel
        : resolvedCategory.label;
    final tx = TransactionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: titleText,
      subtitle: subtitleText,
      amount: _amount,
      type: _type,
      category: resolvedCategory,
      date: DateTime(
        _date.year,
        _date.month,
        _date.day,
        DateTime.now().hour,
        DateTime.now().minute,
      ),
      note: noteText,
      incomeFrequency:
          _type == TransactionType.pemasukan ? _incomeFrequency : null,
    );
    Navigator.of(context).pop(tx);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Column(
            children: [
              // ===== APP BAR =====
              _FormAppBar(onBack: () => Navigator.pop(context)),

              // ===== TYPE TOGGLE =====
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.pageHorizontal,
                    vertical: AppSpacing.sm),
                child: _TypeToggle(
                  selected: _type,
                  onChanged: (t) => setState(() {
                    _type = t;
                    if (t == TransactionType.pengeluaran &&
                        _selectedCategory == TransactionCategory.gaji) {
                      _selectedCategory = null;
                    }
                  }),
                ),
              ),

              // ===== FORM BODY =====
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.pageHorizontal),
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, child) => FadeTransition(
                      opacity: _anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.06),
                          end: Offset.zero,
                        ).animate(CurvedAnimation(
                            parent: _anim, curve: Curves.easeOutCubic)),
                        child: child,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: AppSpacing.sm),

                        if (_type == TransactionType.pengeluaran) ...[
                          // --- Kategori (khusus Pengeluaran) ---
                          _FieldLabel(l10n.transactionCategory),
                          const SizedBox(height: AppSpacing.xs),
                          _CategoryField(
                            selected: _selectedCategory,
                            onTap: _pickCategory,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ] else ...[
                          // --- Jenis Pemasukan: Harian / Bulanan ---
                          const _FieldLabel('Jenis Pemasukan'),
                          const SizedBox(height: AppSpacing.xs),
                          _IncomeFrequencySelector(
                            selected: _incomeFrequency,
                            onChanged: (freq) =>
                                setState(() => _incomeFrequency = freq),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],

                        // --- Nominal ---
                        _FieldLabel(l10n.amount),
                        const SizedBox(height: AppSpacing.xs),
                        _AmountField(
                          amount: _formattedAmount(locale),
                          onTap: _openNumpad,
                          isEmpty: _amount == 0,
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        // --- Tanggal ---
                        _FieldLabel(l10n.transactionDate),
                        const SizedBox(height: AppSpacing.xs),
                        _DateField(
                          date: _formattedDate(locale),
                          onTap: _pickDate,
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        // --- Catatan ---
                        _FieldLabel(l10n.optionalNote),
                        const SizedBox(height: AppSpacing.xs),
                        _NoteField(
                          controller: _noteController,
                          focusNode: _noteFocus,
                          hintOverride: _type == TransactionType.pemasukan
                              ? (_incomeFrequency == IncomeFrequency.bulanan
                                  ? 'Misal: Gaji bulanan, tunjangan...'
                                  : 'Misal: Uang jajan, bonus harian...')
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.xxl),

                        // --- Tombol Simpan ---
                        _SaveButton(
                          enabled: _isValid,
                          onTap: _save,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Center(
                          child: Text(
                            l10n.transactionEditableNote,
                            style:
                                AppTextStyles.footnote.copyWith(fontSize: 11),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                      ],
                    ),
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

// ───────────────────────────────────────────────────────────────
// SUB-WIDGET FORM
// ───────────────────────────────────────────────────────────────
class _FormAppBar extends StatelessWidget {
  final VoidCallback onBack;
  const _FormAppBar({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal, 16, AppSpacing.pageHorizontal, 0),
      child: Row(
        children: [
          RoundedSquareIcon(
            icon: Icons.chevron_left_rounded,
            backgroundColor: AppColors.surface,
            iconColor: AppColors.deepGreen,
            size: 40,
            iconSize: 22,
            borderRadius: AppSpacing.radiusSm,
            border: Border.all(color: AppColors.border),
            onTap: () {
              HapticFeedback.lightImpact();
              onBack();
            },
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.addTransaction,
              style: AppTextStyles.pageTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeToggle extends StatelessWidget {
  final TransactionType selected;
  final ValueChanged<TransactionType> onChanged;

  const _TypeToggle({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.softSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: TransactionType.values.map((t) {
          final isActive = selected == t;
          final label = localizedTransactionType(l10n, t);
          return Expanded(
            child: GestureDetector(
              onTap: () {
                onChanged(t);
                HapticFeedback.selectionClick();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : Colors.transparent,
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusCard - 3),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? AppColors.surface : AppColors.mutedText,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppTextStyles.fieldLabel);
  }
}

class _CategoryField extends StatelessWidget {
  final TransactionCategory? selected;
  final VoidCallback onTap;

  const _CategoryField({this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      onTap: () {
        onTap();
        HapticFeedback.selectionClick();
      },
      child: Container(
        height: AppSpacing.inputHeight,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            if (selected != null) ...[
              RoundedSquareIcon(
                icon: selected!.icon,
                backgroundColor: selected!.iconBg,
                iconColor: selected!.iconColor,
                size: 32,
                iconSize: 18,
                borderRadius: AppSpacing.radiusXs,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  localizedCategoryLabel(l10n, selected!),
                  style: AppTextStyles.inputText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ] else ...[
              const RoundedSquareIcon(
                icon: Icons.emoji_emotions_outlined,
                backgroundColor: AppColors.softSurface,
                iconColor: AppColors.mutedText,
                size: 32,
                iconSize: 18,
                borderRadius: AppSpacing.radiusXs,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child:
                    Text(l10n.selectCategory, style: AppTextStyles.inputHint),
              ),
            ],
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.mutedText, size: 18),
          ],
        ),
      ),
    );
  }
}

class _AmountField extends StatefulWidget {
  final String amount;
  final VoidCallback onTap;
  final bool isEmpty;

  const _AmountField({
    required this.amount,
    required this.onTap,
    required this.isEmpty,
  });

  @override
  State<_AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<_AmountField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        widget.onTap();
        HapticFeedback.lightImpact();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: AppSpacing.nominalInputHeight,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: widget.isEmpty ? AppColors.border : AppColors.primary,
            width: widget.isEmpty ? 1.0 : 1.5,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.amount,
                style: widget.isEmpty
                    ? AppTextStyles.inputHint
                        .copyWith(fontSize: 18, fontWeight: FontWeight.w500)
                    : AppTextStyles.nominalInputText,
              ),
            ),
            if (widget.isEmpty)
              FadeTransition(
                opacity: _pulse,
                child: Container(
                  width: 2,
                  height: 22,
                  color: AppColors.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String date;
  final VoidCallback onTap;

  const _DateField({required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        onTap();
        HapticFeedback.selectionClick();
      },
      child: Container(
        height: AppSpacing.inputHeight,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            const RoundedSquareIcon(
              icon: Icons.calendar_today_outlined,
              backgroundColor: AppColors.softSurface,
              iconColor: AppColors.primary,
              size: 32,
              iconSize: 16,
              borderRadius: AppSpacing.radiusXs,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(date, style: AppTextStyles.inputText),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.mutedText, size: 18),
          ],
        ),
      ),
    );
  }
}

class _IncomeFrequencySelector extends StatelessWidget {
  final IncomeFrequency selected;
  final ValueChanged<IncomeFrequency> onChanged;

  const _IncomeFrequencySelector({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _IncomeFrequencyOption(
            key: const Key('income_freq_harian'),
            title: 'Harian',
            subtitle: 'Uang jajan, dll',
            icon: Icons.today_rounded,
            isSelected: selected == IncomeFrequency.harian,
            onTap: () => onChanged(IncomeFrequency.harian),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _IncomeFrequencyOption(
            key: const Key('income_freq_bulanan'),
            title: 'Bulanan',
            subtitle: 'Gaji, tunjangan, dll',
            icon: Icons.calendar_month_rounded,
            isSelected: selected == IncomeFrequency.bulanan,
            onTap: () => onChanged(IncomeFrequency.bulanan),
          ),
        ),
      ],
    );
  }
}

class _IncomeFrequencyOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _IncomeFrequencyOption({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.softSurface : AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? AppColors.primary : AppColors.mutedText,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.inputText.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? AppColors.deepGreen
                          : context.colors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.footnote.copyWith(
                      fontSize: 10,
                      color: AppColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? hintOverride;

  const _NoteField({
    required this.controller,
    required this.focusNode,
    this.hintOverride,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        maxLines: 3,
        minLines: 3,
        style: AppTextStyles.inputText,
        decoration: InputDecoration(
          hintText: hintOverride ?? l10n.transactionNoteExample,
          hintStyle: AppTextStyles.inputHint,
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

class _SaveButton extends StatefulWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _SaveButton({required this.enabled, required this.onTap});

  @override
  State<_SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<_SaveButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.96,
      upperBound: 1.0,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => _ctrl.reverse() : null,
      onTapUp: widget.enabled
          ? (_) {
              _ctrl.forward();
              widget.onTap();
            }
          : null,
      onTapCancel: () => _ctrl.forward(),
      child: ScaleTransition(
        scale: _ctrl,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          height: AppSpacing.buttonHeight,
          decoration: BoxDecoration(
            color:
                widget.enabled ? AppColors.primary : AppColors.disabledSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            boxShadow: widget.enabled
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          alignment: Alignment.center,
          child: Text(
            l10n.saveTransaction,
            style: AppTextStyles.primaryButton.copyWith(
              color: widget.enabled ? AppColors.surface : AppColors.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────
// CATEGORY PICKER BOTTOM SHEET
// ───────────────────────────────────────────────────────────────
class _CategoryPicker extends StatelessWidget {
  final TransactionCategory? selected;
  const _CategoryPicker({this.selected});

  static const _cats = [
    TransactionCategory.makananMinuman,
    TransactionCategory.belanja,
    TransactionCategory.tagihan,
    TransactionCategory.transportasi,
    TransactionCategory.transfer,
    TransactionCategory.lainnya,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
      ),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.xxl, AppSpacing.lg, AppSpacing.xxl, AppSpacing.xxl),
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
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Text(l10n.chooseCategory, style: AppTextStyles.sheetTitle),
          const SizedBox(height: AppSpacing.lg),
          ..._cats.map((cat) {
            final isSelected = selected == cat;
            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.pop(context, cat);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.softSurface : AppColors.canvas,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: isSelected ? AppColors.primary : AppColors.border,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    RoundedSquareIcon(
                      icon: cat.icon,
                      backgroundColor: cat.iconBg,
                      iconColor: cat.iconColor,
                      size: 40,
                      iconSize: 20,
                      borderRadius: AppSpacing.radiusSm,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        localizedCategoryLabel(l10n, cat),
                        style: AppTextStyles.inputText,
                      ),
                    ),
                    if (isSelected)
                      const Icon(Icons.check_circle_rounded,
                          color: AppColors.primary, size: 18),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
