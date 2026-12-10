import 'package:flutter/material.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';

GfTone expenseTone(ExpenseStatus s) => switch (s) {
      ExpenseStatus.pending => GfTone.warning,
      ExpenseStatus.approved => GfTone.success,
      ExpenseStatus.rejected => GfTone.danger,
      ExpenseStatus.undoPending => GfTone.info,
      ExpenseStatus.undone => GfTone.neutral,
    };

GfTone organizationTone(OrganizationModel o) => o.isActive
    ? GfTone.success
    : o.isRejected
        ? GfTone.danger
        : GfTone.warning;

class ExpenseStatusBadge extends StatelessWidget {
  final ExpenseStatus status;
  final String label;
  const ExpenseStatusBadge(
      {super.key, required this.status, required this.label});

  @override
  Widget build(BuildContext context) =>
      GfStatusBadge(label: label, tone: expenseTone(status));
}

/// Kartu grup organisasi untuk daftar "Organisasi Saya" (desain A01).
class OrganizationCard extends StatelessWidget {
  final OrganizationModel organization;
  final VoidCallback onTap;

  const OrganizationCard({
    super.key,
    required this.organization,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final o = organization;
    final pendingTint = !o.isActive;
    return GfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          GfAvatar(
            initials: o.initials,
            size: 44,
            background: pendingTint
                ? context.colors.warning.withValues(alpha: 0.18)
                : context.colors.softSurface,
            foreground: pendingTint
                ? context.colors.warningText
                : context.colors.primaryText,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        o.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (o.isActive) ...[
                      const SizedBox(width: 6),
                      GfStatusBadge(
                          label: o.statusLabel, tone: organizationTone(o)),
                    ],
                  ],
                ),
                if (!o.isActive) ...[
                  const SizedBox(height: 4),
                  GfStatusBadge(label: o.statusLabel, tone: organizationTone(o)),
                ],
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text:
                            '${o.memberCount > 0 ? o.memberCount : '-'} Anggota • Role: '),
                    TextSpan(
                      text: OrgRoles.label(o.myRole),
                      style: TextStyle(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (o.unreadChatCount > 0)
            Tooltip(
              message: '${o.unreadChatCount} pesan chat baru',
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: context.colors.negative,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.forum_rounded,
                        size: 11, color: Colors.white),
                    const SizedBox(width: 3),
                    Text(
                      o.unreadChatCount > 99 ? '99+' : '${o.unreadChatCount}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: context.colors.canvas,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.border),
              ),
              child: Icon(Icons.chevron_right_rounded,
                  color: context.colors.mutedText, size: 18),
            ),
        ],
      ),
    );
  }
}

/// Kartu pengajuan pengeluaran (desain A04 / A07) dengan aksi cepat admin.
class ExpenseCard extends StatelessWidget {
  final OrgExpense expense;
  final VoidCallback onTap;
  final bool showAdminActions;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const ExpenseCard({
    super.key,
    required this.expense,
    required this.onTap,
    this.showAdminActions = false,
    this.busy = false,
    this.onApprove,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final e = expense;
    return GfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GfAvatar(initials: e.initials, size: 36),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.requesterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      formatGfDate(e.createdAt, withTime: true),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: GfStatusBadge(
                  label: e.category.isEmpty ? e.statusLabel : e.category,
                  tone: e.category.isEmpty ? expenseTone(e.status) : GfTone.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: context.colors.canvas,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.description.isEmpty ? 'Pengeluaran kas' : e.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.billName.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 12.5,
                        ),
                      ),
                      if (e.proofUrl != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.attach_file_rounded,
                                size: 12, color: context.colors.primaryText),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                e.proofFileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.footnote.copyWith(
                                  color: context.colors.primaryText,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  formatRupiah(e.amount),
                  style: AppTextStyles.billAmount.copyWith(
                    color: context.colors.textPrimary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          if (!showAdminActions) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: ExpenseStatusBadge(status: e.status, label: e.statusLabel),
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: GfButton(
                    label: 'Lihat Detail',
                    height: 36,
                    style: GfButtonStyle.outlined,
                    onPressed: onTap,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: GfButton(
                    label: 'Tolak',
                    height: 36,
                    style: GfButtonStyle.dangerOutlined,
                    onPressed: busy ? null : onReject,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: GfButton(
                    label: 'Setujui',
                    height: 36,
                    loading: busy,
                    onPressed: onApprove,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
