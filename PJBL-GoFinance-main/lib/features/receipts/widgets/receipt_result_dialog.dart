import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/features/receipts/models/receipt_analysis_model.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/features/transactions/utils/transaction_localization.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

/// Pop-up hasil scan struk pembayaran dari Gemini AI.
/// Menampilkan data terurai (toko, nominal, kategori, tanggal, serta rincian item/produk)
/// dan opsi untuk menambahkan ke Pengeluaran atau tidak.
class ReceiptResultDialog extends StatefulWidget {
  final ReceiptAnalysisModel result;

  const ReceiptResultDialog({
    super.key,
    required this.result,
  });

  @override
  State<ReceiptResultDialog> createState() => _ReceiptResultDialogState();
}

class _ReceiptResultDialogState extends State<ReceiptResultDialog> {
  late String _merchant;
  late double _amount;
  late TransactionCategory _category;
  late DateTime _date;
  late String _description;

  @override
  void initState() {
    super.initState();
    _merchant = widget.result.merchant;
    _amount = widget.result.amount;
    _category = widget.result.category;
    _date = widget.result.date;
    _description = (widget.result.summary ?? '').trim();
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
    Future.delayed(const Duration(milliseconds: 300), controller.dispose);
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
      TransactionCategory.tagihan,
      TransactionCategory.transportasi,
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.chooseCategory,
                  style: AppTextStyles.sheetTitle
                      .copyWith(color: colors.deepGreen),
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
      initialDate: _date.isAfter(DateTime.now()) ? DateTime.now() : _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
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

  Future<void> _editDescription() async {
    final value = await _showTextEditor(
      title: 'Deskripsi Tambahan',
      initialValue: _description,
    );
    if (value != null) {
      setState(() => _description = value.trim());
    }
  }

  String _buildItemsAttachment() {
    final items = widget.result.items;
    if (items.isEmpty) {
      return _description.isNotEmpty ? _description : _category.label;
    }
    final itemsText = items
        .map((item) {
          final qtyPrefix = item.qty > 1 ? '${item.qty}x ' : '';
          return '$qtyPrefix${item.name} (${item.category.shortLabel})';
        })
        .join(', ');
    return _description.isNotEmpty ? '$_description — $itemsText' : itemsText;
  }

  void _saveAndClose() {
    if (_merchant.trim().isEmpty || _amount <= 0) return;

    final attachedItems = _buildItemsAttachment();
    final subtitleText =
        _description.isNotEmpty ? _description : attachedItems;
    final tx = TransactionModel(
      id: 'receipt_${DateTime.now().microsecondsSinceEpoch}',
      title: _merchant,
      subtitle: subtitleText,
      amount: _amount,
      type: TransactionType.pengeluaran,
      category: _category,
      date: _date,
      note: attachedItems,
    );

    HapticFeedback.mediumImpact();
    final provider = context.read<TransactionProvider>();
    provider.addTransaction(tx);

    final messenger = ScaffoldMessenger.of(context);
    final primaryColor = context.colors.primary;
    Navigator.of(context).popUntil((route) => route.isFirst);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('$_merchant berhasil ditambahkan ke Pengeluaran.'),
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
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toString();
    final currencyFormat = NumberFormat.currency(
      locale: locale,
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final formattedAmount = currencyFormat.format(_amount);
    final formattedDate = DateFormat('d MMM yyyy', locale).format(_date);

    return Dialog(
      backgroundColor: colors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.softSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.receipt_long_rounded,
                      color: colors.primaryText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hasil Scan Struk',
                          style: AppTextStyles.sectionTitle.copyWith(
                            color: colors.deepGreen,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'Foto langsung dihapus & tidak disimpan.',
                          style: AppTextStyles.footnote.copyWith(
                            color: colors.mutedText,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Material(
                color: colors.softSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                child: InkWell(
                  onTap: _editAmount,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.35),
                      ),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.totalAmount,
                                style: AppTextStyles.footnote.copyWith(
                                  color: colors.mutedText,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formattedAmount,
                                  maxLines: 1,
                                  style: AppTextStyles.pageTitle.copyWith(
                                    color: colors.deepGreen,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            _editAmount();
                          },
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: colors.primaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _PopupFieldRow(
                label: l10n.merchantName,
                value: _merchant,
                onEdit: _editMerchant,
              ),
              const SizedBox(height: 8),
              _PopupFieldRow(
                label: l10n.transactionCategory,
                value: localizedCategoryLabel(l10n, _category),
                leadingIcon: _category.icon,
                onEdit: _editCategory,
              ),
              const SizedBox(height: 8),
              _PopupFieldRow(
                label: l10n.transactionDateLabel,
                value: formattedDate,
                leadingIcon: Icons.calendar_today_outlined,
                onEdit: _editDate,
              ),
              const SizedBox(height: 8),
              _PopupFieldRow(
                label: 'Deskripsi Tambahan',
                value: _description.isNotEmpty
                    ? _description
                    : 'Tambah deskripsi (opsional)',
                leadingIcon: Icons.notes_rounded,
                onEdit: _editDescription,
              ),
              if (widget.result.items.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Rincian Produk / Item (${widget.result.items.length})',
                  style: AppTextStyles.fieldLabel.copyWith(
                    color: colors.deepGreen,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.softSurface,
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < widget.result.items.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 12,
                            color: colors.border,
                          ),
                        _ItemBreakdownRow(
                          item: widget.result.items[i],
                          currencyFormat: currencyFormat,
                          categoryLabel: localizedCategoryLabel(
                            l10n,
                            widget.result.items[i].category,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('btn_discard_receipt_popup'),
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(42),
                        foregroundColor: colors.mutedText,
                        side: BorderSide(color: colors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Tidak', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('btn_add_receipt_popup'),
                      onPressed: _saveAndClose,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(42),
                        backgroundColor: colors.primary,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Tambah ke Pengeluaran',
                          maxLines: 1,
                          style: AppTextStyles.primaryButton.copyWith(
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemBreakdownRow extends StatelessWidget {
  final ReceiptItem item;
  final NumberFormat currencyFormat;
  final String categoryLabel;

  const _ItemBreakdownRow({
    required this.item,
    required this.currencyFormat,
    required this.categoryLabel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: item.category.iconBg,
            shape: BoxShape.circle,
          ),
          child: Icon(
            item.category.icon,
            size: 13,
            color: item.category.iconColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.qty > 1 ? '${item.qty}x ${item.name}' : item.name,
                style: AppTextStyles.fieldLabel.copyWith(
                  color: colors.deepGreen,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                categoryLabel,
                style: AppTextStyles.footnote.copyWith(
                  color: colors.mutedText,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ),
        if (item.price != null) ...[
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: Text(
              currencyFormat.format(item.price),
              style: AppTextStyles.fieldLabel.copyWith(
                color: colors.textPrimary,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PopupFieldRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData? leadingIcon;
  final VoidCallback onEdit;

  const _PopupFieldRow({
    required this.label,
    required this.value,
    required this.onEdit,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.canvas,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          decoration: BoxDecoration(
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
      child: Row(
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 16, color: colors.primaryText),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.footnote.copyWith(
                    color: colors.mutedText,
                    fontSize: 9,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.inputText.copyWith(
                    color: colors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              onEdit();
            },
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            padding: EdgeInsets.zero,
            icon: Icon(Icons.edit_outlined, size: 16, color: colors.secondary),
          ),
        ],
      ),
    ),
    ),
    );
  }
}
