import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/core/widgets/proof_image_picker.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

const List<String> kExpenseCategories = [
  'Equipment (Perlengkapan)',
  'Food & Bev (Konsumsi)',
  'Transportasi',
  'Sewa Tempat',
  'Cetak & Publikasi',
  'Lainnya',
];

/// Form pengajuan ambil uang kas (desain A06). Wajib foto barang / struk.
/// Mengembalikan `true` saat pengajuan berhasil dikirim.
class RequestExpensePage extends StatefulWidget {
  final String orgId;
  final double currentBalance;

  const RequestExpensePage({
    super.key,
    required this.orgId,
    required this.currentBalance,
  });

  @override
  State<RequestExpensePage> createState() => _RequestExpensePageState();
}

class _RequestExpensePageState extends State<RequestExpensePage> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _category = kExpenseCategories.first;
  String? _proofKey;
  bool _uploading = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  double get _amount => parseRupiah(_amountCtrl.text);
  bool get _overBalance => _amount > widget.currentBalance;

  bool get _canSubmit =>
      _amount > 0 &&
      !_overBalance &&
      _descCtrl.text.trim().isNotEmpty &&
      _proofKey != null &&
      !_uploading &&
      !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final provider = context.read<OrganizationProvider>();
    final ok = await provider.requestExpense(
      orgId: widget.orgId,
      amount: _amount,
      category: _category,
      description: _descCtrl.text,
      proofS3Key: _proofKey!,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      showGfSnack(context, provider.error ?? 'Gagal mengirim pengajuan.',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Ajukan Pengeluaran'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
              AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const GfFieldLabel('Nominal Pengeluaran (IDR)', required: true),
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
                suffix: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.md),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Saldo Kas: ${formatRupiah(widget.currentBalance)}',
                        style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_overBalance) ...[
                const SizedBox(height: 4),
                Text(
                  'Nominal melebihi saldo kas organisasi.',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.negative,
                    fontSize: 11,
                  ),
                ),
              ],
              const GfFieldLabel('Kategori Pengeluaran'),
              GfDropdown<String>(
                value: _category,
                items: kExpenseCategories,
                labelOf: (c) => c,
                onChanged: (v) => setState(() => _category = v),
              ),
              const GfFieldLabel('Deskripsi Kebutuhan', required: true),
              GfTextField(
                controller: _descCtrl,
                hint: 'Contoh: Cetak 2 banner utama panggung acara Class Meeting.',
                maxLines: 4,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Foto / Bukti Struk', required: true),
              ProofImagePicker(
                folder: 'expenses',
                title: 'Ketuk untuk Unggah Bukti',
                subtitle: 'Foto barang / struk / nota • JPG atau PNG, maks. 5MB',
                onUploadingChanged: (v) => setState(() => _uploading = v),
                onChanged: (key) => setState(() => _proofKey = key),
              ),
              const SizedBox(height: AppSpacing.lg),
              const GfInfoBanner(
                text:
                    'Pengajuan akan diperiksa oleh Group Admin sebelum masuk ke catatan kas dan memotong saldo.',
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Kirim Pengajuan',
          loading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ),
    );
  }
}
