import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/features/transactions/utils/transaction_localization.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

class ReviewReceiptPage extends StatefulWidget {
  final String initialMerchant;
  final double initialAmount;
  final TransactionCategory initialCategory;
  final DateTime initialDate;
  final String sourceFileName;
  final NavTab currentIndex;

  const ReviewReceiptPage({
    super.key,
    required this.initialMerchant,
    required this.initialAmount,
    required this.initialCategory,
    required this.initialDate,
    required this.sourceFileName,
    this.currentIndex = NavTab.home,
  });

  @override
  State<ReviewReceiptPage> createState() => _ReviewReceiptPageState();
}

class _ReviewReceiptPageState extends State<ReviewReceiptPage> {
  late String _merchant;
  late double _amount;
  late TransactionCategory _category;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _merchant = widget.initialMerchant;
    _amount = widget.initialAmount;
    _category = widget.initialCategory;
    _date = widget.initialDate;
  }

  Future<String?> _showTextEditor({
    required String title,
    required String initialValue,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: initialValue);
    final colors = context.colors;
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          title,
          style: AppTextStyles.sheetTitle.copyWith(color: colors.deepGreen),
        ),
        content: TextField(
          autofocus: true,
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          decoration: InputDecoration(
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: colors.border),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: colors.primary),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            style: FilledButton.styleFrom(backgroundColor: colors.primary),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _editMerchant() async {
    final l10n = AppLocalizations.of(context)!;
    final value = await _showTextEditor(
      title: l10n.merchantName,
      initialValue: _merchant,
    );
    if (value != null && value.trim().isNotEmpty) {
      setState(() => _merchant = value.trim());
    }
  }

  Future<void> _editAmount() async {
    final l10n = AppLocalizations.of(context)!;
    final value = await _showTextEditor(
      title: l10n.totalAmount,
      initialValue: _amount.toStringAsFixed(0),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    );
    final amount = double.tryParse(value ?? '');
    if (amount != null && amount > 0) setState(() => _amount = amount);
  }

  Future<void> _editCategory() async {
    final l10n = AppLocalizations.of(context)!;
    const categories = [
      TransactionCategory.belanja,
      TransactionCategory.makananMinuman,
      TransactionCategory.transportasi,
      TransactionCategory.tagihan,
      TransactionCategory.lainnya,
    ];
    final selected = await showModalBottomSheet<TransactionCategory>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.chooseCategory,
                style:
                    AppTextStyles.sheetTitle.copyWith(color: colors.deepGreen),
              ),
              const SizedBox(height: 12),
              ...categories.map(
                (category) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: category.iconBg,
                    child: Icon(category.icon,
                        color: category.iconColor, size: 20),
                  ),
                  title: Text(
                    localizedCategoryLabel(l10n, category),
                    style: AppTextStyles.fieldLabel.copyWith(
                      color: colors.deepGreen,
                    ),
                  ),
                  trailing: category == _category
                      ? Icon(Icons.check_rounded, color: colors.primaryText)
                      : null,
                  onTap: () => Navigator.pop(sheetContext, category),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null) setState(() => _category = selected);
  }

  Future<void> _editDate() async {
    final locale = Localizations.localeOf(context);
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: locale,
      builder: (context, child) {
        final colors = context.colors;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: colors.primary,
                  onPrimary: Theme.of(context).colorScheme.onPrimary,
                  surface: colors.canvas,
                ),
          ),
          child: child!,
        );
      },
    );
    if (selected != null) setState(() => _date = selected);
  }

  void _saveTransaction() {
    final l10n = AppLocalizations.of(context)!;
    if (_merchant.trim().isEmpty || _amount <= 0) return;

    final tx = TransactionModel(
      id: 'receipt_${DateTime.now().microsecondsSinceEpoch}',
      title: _merchant,
      subtitle: _category.label,
      amount: _amount,
      type: TransactionType.pengeluaran,
      category: _category,
      date: _date,
      note: 'Struk: ${widget.sourceFileName}',
    );

    final provider = context.read<TransactionProvider>();
    provider.addTransaction(tx);

    final messenger = ScaffoldMessenger.of(context);
    final primaryColor = context.colors.primary;
    Navigator.of(context).popUntil((route) => route.isFirst);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.receiptTransactionSaved(_merchant)),
          backgroundColor: primaryColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
            label: 'Urungkan',
            textColor: Colors.white,
            onPressed: () {
              provider.undoTransaction(tx);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final formattedAmount = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(_amount);
    final formattedDate = DateFormat('d MMM yyyy', locale).format(_date);
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 20, 8),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('btn_back_review_receipt'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: l10n.back,
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      l10n.checkAiResults,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.pageTitle.copyWith(
                        color: context.colors.deepGreen,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(19, 0, 19, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _ReviewProgress(),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: context.colors.softSurface,
                        border: Border.all(color: context.colors.border),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_rounded,
                              color: context.colors.primaryText, size: 23),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.extractionSuccessful,
                                  style: AppTextStyles.fieldLabel.copyWith(
                                    color: context.colors.deepGreen,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  l10n.checkBeforeSave,
                                  style: AppTextStyles.footnote.copyWith(
                                    color: context.colors.mutedText,
                                    fontSize: 9,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 13),
                    Text(
                      l10n.transactionDraft,
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: context.colors.deepGreen,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.editAiResults,
                      style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 15),
                    _ReviewField(
                      key: const Key('review_merchant_field'),
                      label: l10n.merchantName,
                      value: _merchant,
                      onEdit: _editMerchant,
                    ),
                    const SizedBox(height: 7),
                    _ReviewField(
                      key: const Key('review_amount_field'),
                      label: l10n.totalAmount,
                      value: formattedAmount,
                      onEdit: _editAmount,
                    ),
                    const SizedBox(height: 14),
                    _ReviewField(
                      key: const Key('review_category_field'),
                      label: l10n.transactionCategory,
                      value: localizedCategoryLabel(l10n, _category),
                      leadingIcon: _category.icon,
                      onEdit: _editCategory,
                    ),
                    const SizedBox(height: 14),
                    _ReviewField(
                      key: const Key('review_date_field'),
                      label: l10n.transactionDateLabel,
                      value: formattedDate,
                      leadingIcon: Icons.calendar_today_outlined,
                      onEdit: _editDate,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 14, color: context.colors.primaryText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.tapPencilToEdit,
                            style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: context.colors.softSurface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.description_outlined,
                              color: context.colors.secondary, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.receiptSource(widget.sourceFileName),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.footnote.copyWith(
                                color: context.colors.mutedText,
                                fontSize: 9,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 5, 19, 12),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  key: const Key('btn_confirm_save_receipt'),
                  onPressed: _saveTransaction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    textStyle: AppTextStyles.primaryButton.copyWith(
                      fontSize: 13,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                  ),
                  child: Text(l10n.confirmAndSave),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomNav(currentIndex: widget.currentIndex),
    );
  }
}

class _ReviewProgress extends StatelessWidget {
  const _ReviewProgress();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: _ReviewStep(
            number: '1',
            label: l10n.upload,
            isActive: false,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: _ReviewStep(
            number: '2',
            label: l10n.review,
            isActive: true,
          ),
        ),
      ],
    );
  }
}

class _ReviewStep extends StatelessWidget {
  final String number;
  final String label;
  final bool isActive;

  const _ReviewStep({
    required this.number,
    required this.label,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground =
        isActive ? Theme.of(context).colorScheme.onPrimary : colors.secondary;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: isActive ? colors.primary : colors.softSurface,
        border: Border.all(
          color: isActive ? colors.primary : colors.border,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isActive ? colors.surface : colors.primary,
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: AppTextStyles.billMeta.copyWith(
                color: isActive ? colors.primary : colors.surface,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.billMeta.copyWith(
                color: foreground,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewField extends StatelessWidget {
  final String label;
  final String value;
  final IconData? leadingIcon;
  final VoidCallback onEdit;

  const _ReviewField({
    super.key,
    required this.label,
    required this.value,
    required this.onEdit,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.fieldLabel.copyWith(
            color: colors.deepGreen,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          height: 53,
          padding: const EdgeInsets.only(left: 10, right: 4),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Row(
            children: [
              if (leadingIcon != null) ...[
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: colors.softSurface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    leadingIcon,
                    color: colors.primaryText,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  value,
                  key: ValueKey('value_$label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.inputText.copyWith(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onEdit();
                },
                tooltip: l10n.editFieldTooltip(label),
                constraints:
                    const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.edit_outlined,
                    color: colors.secondary, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
