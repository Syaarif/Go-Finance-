import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/core/widgets/proof_image_picker.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

const List<String> kOrganizationTypes = [
  'School Organization',
  'Student Committee',
  'Komunitas',
  'Kepanitiaan Acara',
  'Organisasi Kampus',
  'Lainnya',
];

/// Form pengajuan grup organisasi baru (desain A02).
/// Pengajuan wajib menyertakan bukti / surat tugas untuk diverifikasi System Admin.
class CreateOrganizationPage extends StatefulWidget {
  const CreateOrganizationPage({super.key});

  @override
  State<CreateOrganizationPage> createState() => _CreateOrganizationPageState();
}

class _CreateOrganizationPageState extends State<CreateOrganizationPage> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _type = kOrganizationTypes.first;
  String? _proofKey;
  bool _uploading = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _nameCtrl.text.trim().isNotEmpty &&
      _descCtrl.text.trim().isNotEmpty &&
      _proofKey != null &&
      !_uploading &&
      !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final provider = context.read<OrganizationProvider>();
    final created = await provider.createOrganization(
      name: _nameCtrl.text,
      orgType: _type,
      description: _descCtrl.text,
      proofS3Key: _proofKey!,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (created == null) {
      showGfSnack(context, provider.error ?? 'Gagal mengajukan grup.',
          error: true);
      return;
    }
    Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Buat Grup Organisasi'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
              AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bangun ruang keuangan bersama organisasimu',
                style: AppTextStyles.footnote.copyWith(
                  color: context.colors.mutedText,
                  fontSize: 12,
                ),
              ),
              const GfFieldLabel('Nama Organisasi', required: true),
              GfTextField(
                controller: _nameCtrl,
                hint: 'Contoh: OSIS SMKN 8',
                maxLength: 80,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Kategori Organisasi', required: true),
              GfDropdown<String>(
                value: _type,
                items: kOrganizationTypes,
                labelOf: (t) => t,
                onChanged: (v) => setState(() => _type = v),
              ),
              const GfFieldLabel('Deskripsi', required: true),
              GfTextField(
                controller: _descCtrl,
                hint:
                    'Jelaskan tujuan organisasi dan pengelolaan kas bersama…',
                maxLines: 4,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Bukti / Surat Tugas Organisasi',
                  required: true),
              ProofImagePicker(
                folder: 'orgs',
                title: 'Unggah Bukti Organisasi',
                subtitle: 'SK / surat tugas / logo resmi • JPG atau PNG, maks. 5MB',
                onUploadingChanged: (v) => setState(() => _uploading = v),
                onChanged: (key) => setState(() => _proofKey = key),
              ),
              const SizedBox(height: AppSpacing.lg),
              const GfInfoBanner(
                text:
                    'Grup akan diperiksa oleh System Admin sebelum dapat digunakan untuk aktivitas kas.',
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Ajukan Pembuatan Grup',
          loading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ),
    );
  }
}
