import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/core/widgets/proof_image_picker.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';

/// Form buat laporan kendala + lampiran foto opsional (desain B02).
class CreateCsTicketPage extends StatefulWidget {
  final String? initialCategory;
  final String? initialSubject;

  const CreateCsTicketPage({
    super.key,
    this.initialCategory,
    this.initialSubject,
  });

  @override
  State<CreateCsTicketPage> createState() => _CreateCsTicketPageState();
}

class _CreateCsTicketPageState extends State<CreateCsTicketPage> {
  late final TextEditingController _subjectCtrl =
      TextEditingController(text: widget.initialSubject ?? '');
  final _descCtrl = TextEditingController();
  late String _category = CsCategories.all.contains(widget.initialCategory)
      ? widget.initialCategory!
      : CsCategories.all.first;
  String? _proofKey;
  bool _uploading = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _subjectCtrl.text.trim().isNotEmpty &&
      _descCtrl.text.trim().isNotEmpty &&
      !_uploading &&
      !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final gov = context.read<GovernanceProvider>();
    final ok = await gov.createTicket(
      category: _category,
      subject: _subjectCtrl.text,
      description: _descCtrl.text,
      proofS3Key: _proofKey,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      showGfSnack(context, gov.error ?? 'Gagal mengirim laporan.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Buat Laporan'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
              AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Sampaikan detail kendala agar tim kami segera membantu.',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 12),
              ),
              const GfFieldLabel('Kategori Laporan'),
              GfDropdown<String>(
                value: _category,
                items: CsCategories.all,
                labelOf: (c) => c,
                onChanged: (v) => setState(() => _category = v),
              ),
              const GfFieldLabel('Subjek Laporan', required: true),
              GfTextField(
                controller: _subjectCtrl,
                hint: 'Contoh: Konfirmasi pelunasan utang tertunda',
                maxLength: 120,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Deskripsi Detail', required: true),
              GfTextField(
                controller: _descCtrl,
                hint: 'Ceritakan kronologi kendala secara lengkap…',
                maxLines: 6,
                maxLength: 1000,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Unggah Bukti Pendukung (Opsional)'),
              ProofImagePicker(
                folder: 'cs',
                title: 'Pilih Screenshot atau Dokumen',
                subtitle: 'JPG atau PNG, maks. 5MB',
                onUploadingChanged: (v) => setState(() => _uploading = v),
                onChanged: (key) => setState(() => _proofKey = key),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Kirim Laporan',
          loading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ),
    );
  }
}
