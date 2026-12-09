import 'package:flutter/material.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';

/// Layar status pengajuan grup yang menunggu verifikasi System Admin (desain A03).
class OrganizationPendingPage extends StatelessWidget {
  final OrganizationModel organization;
  const OrganizationPendingPage({super.key, required this.organization});

  @override
  Widget build(BuildContext context) {
    final o = organization;
    final rejected = o.isRejected;
    final accent =
        rejected ? context.colors.negative : context.colors.warningText;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context, title: 'Status Pengajuan'),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.lg, AppSpacing.pageHorizontal, AppSpacing.xxl),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  rejected ? Icons.block_rounded : Icons.schedule_rounded,
                  color: accent,
                  size: 40,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              GfStatusBadge(
                label: rejected ? 'REJECTED' : 'PENDING_APPROVAL',
                tone: rejected ? GfTone.danger : GfTone.warning,
                dense: false,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                rejected
                    ? 'Pengajuan Grup Ditolak'
                    : 'Menunggu Persetujuan Admin',
                textAlign: TextAlign.center,
                style: AppTextStyles.sheetTitle.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 19,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                o.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.billName.copyWith(
                  color: context.colors.primaryText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Diajukan pada ${formatGfDate(o.createdAt ?? DateTime.now(), withTime: true)}',
                textAlign: TextAlign.center,
                style: AppTextStyles.footnote.copyWith(
                  color: context.colors.mutedText,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              GfCard(
                child: Column(
                  children: [
                    GfKeyValueRow(
                      label: 'Kategori',
                      value: o.orgType.isEmpty ? '-' : o.orgType,
                    ),
                    GfKeyValueRow(
                      label: 'Pemohon',
                      value: o.creatorName.isEmpty
                          ? 'Kamu (Admin Grup)'
                          : o.creatorName,
                    ),
                    GfKeyValueRow(
                      label: 'Akses Keuangan',
                      value: rejected ? 'Ditutup' : 'Terkunci Selama Review',
                      valueColor: accent,
                    ),
                    if (rejected && (o.rejectReason ?? '').isNotEmpty)
                      GfKeyValueRow(
                        label: 'Alasan Penolakan',
                        value: o.rejectReason!,
                        valueColor: context.colors.negative,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              GfInfoBanner(
                tone: rejected ? GfTone.danger : GfTone.success,
                text: rejected
                    ? 'Grup tidak dapat digunakan. Hubungi Pusat Bantuan jika menurutmu ini keliru, atau ajukan ulang dengan bukti yang valid.'
                    : 'Tim System Admin sedang memverifikasi legalitas dan deskripsi organisasi. Fitur setor & pengeluaran kas akan aktif otomatis setelah disetujui.',
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: GfBottomBar(
        child: GfButton(
          label: 'Kembali ke Grup',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
