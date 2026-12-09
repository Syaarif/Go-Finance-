import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

const List<String> kDepositCategories = [
  'Iuran Anggota',
  'Dana Sponsorship',
  'Donasi',
  'Hasil Usaha / Bazar',
  'Lainnya',
];

/// BottomSheet "Setor Uang Kas" khusus Group Admin (desain A05).
/// Mengembalikan `true` jika setoran berhasil.
Future<bool?> showTreasuryDepositSheet(
  BuildContext context, {
  required String orgId,
  required String orgName,
  required double currentBalance,
}) {
  final provider = context.read<OrganizationProvider>();
  if (!OrgPermissions.canDeposit(provider.roleIn(orgId))) {
    showGfSnack(context, 'Hanya Admin Grup yang dapat mengisi saldo kas.',
        error: true);
    return Future.value(false);
  }
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
    ),
    builder: (_) => TreasuryDepositSheet(
      orgId: orgId,
      orgName: orgName,
      currentBalance: currentBalance,
    ),
  );
}

class TreasuryDepositSheet extends StatefulWidget {
  final String orgId;
  final String orgName;
  final double currentBalance;

  const TreasuryDepositSheet({
    super.key,
    required this.orgId,
    required this.orgName,
    required this.currentBalance,
  });

  @override
  State<TreasuryDepositSheet> createState() => _TreasuryDepositSheetState();
}

class _TreasuryDepositSheetState extends State<TreasuryDepositSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _category = kDepositCategories.first;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double get _amount => parseRupiah(_amountCtrl.text);

  Future<void> _submit() async {
    if (_isSubmitting || _amount <= 0) return;
    setState(() => _isSubmitting = true);
    final provider = context.read<OrganizationProvider>();
    final note = _noteCtrl.text.trim().isEmpty
        ? _category
        : '$_category • ${_noteCtrl.text.trim()}';
    final ok = await provider.deposit(
      orgId: widget.orgId,
      amount: _amount,
      note: note,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      showGfSnack(context, provider.error ?? 'Gagal mengisi saldo kas.',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
              AppSpacing.pageHorizontal, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: context.colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Setor Uang Kas',
                textAlign: TextAlign.center,
                style: AppTextStyles.sheetTitle
                    .copyWith(color: context.colors.textPrimary),
              ),
              Text(
                '${widget.orgName} • Dicatat oleh Admin',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 11),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: context.colors.softSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Saldo Kas Saat Ini',
                          style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText, fontSize: 12)),
                    ),
                    Text(formatRupiah(widget.currentBalance),
                        style: AppTextStyles.billAmount.copyWith(
                            color: context.colors.primaryText, fontSize: 13)),
                  ],
                ),
              ),
              const GfFieldLabel('Nominal Setoran (IDR)', required: true),
              GfTextField(
                controller: _amountCtrl,
                hint: 'Rp 0',
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                onChanged: (_) => setState(() {}),
                style: AppTextStyles.billAmount.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 18,
                ),
                suffix: const Padding(
                  padding: EdgeInsets.all(10),
                  child: GfStatusBadge(label: 'IDR', tone: GfTone.success),
                ),
              ),
              const GfFieldLabel('Kategori Setoran'),
              GfDropdown<String>(
                value: _category,
                items: kDepositCategories,
                labelOf: (c) => c,
                onChanged: (v) => setState(() => _category = v),
              ),
              const GfFieldLabel('Catatan (Opsional)'),
              GfTextField(
                controller: _noteCtrl,
                hint: 'Contoh: Iuran bulan Desember',
                maxLength: 120,
              ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: context.colors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Estimasi Saldo Setelah Setor',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.footnote.copyWith(
                                  color: context.colors.mutedText,
                                  fontSize: 11)),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatRupiah(widget.currentBalance + _amount),
                              style: AppTextStyles.billAmount.copyWith(
                                color: context.colors.primaryText,
                                fontSize: 17,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_amount > 0)
                      GfStatusBadge(
                        label: formatRupiah(_amount, signed: true),
                        tone: GfTone.success,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: GfButton(
                      label: 'Batal',
                      style: GfButtonStyle.outlined,
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: GfButton(
                      label: 'Konfirmasi',
                      loading: _isSubmitting,
                      onPressed: _amount > 0 ? _submit : null,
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
