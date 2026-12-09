import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/pages/create_organization_page.dart';
import 'package:go_finance/features/organization/pages/organization_detail_page.dart';
import 'package:go_finance/features/organization/pages/organization_pending_page.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';
import 'package:go_finance/features/organization/widgets/org_widgets.dart';

/// Buka grup: aktif -> dashboard, selain itu -> layar status pengajuan.
Future<void> openOrganization(BuildContext context, OrganizationModel org) {
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => org.isActive
        ? OrganizationDetailPage(orgId: org.id, initial: org)
        : OrganizationPendingPage(organization: org),
  ));
}

Future<void> openCreateOrganization(BuildContext context) async {
  final created = await Navigator.of(context).push<OrganizationModel>(
    MaterialPageRoute(builder: (_) => const CreateOrganizationPage()),
  );
  if (created != null && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => OrganizationPendingPage(organization: created),
    ));
  }
}

/// Halaman mandiri "Grup Organisasi".
class OrganizationListPage extends StatelessWidget {
  const OrganizationListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: 'Grup Organisasi',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: Icon(Icons.refresh_rounded, color: context.colors.primaryText),
            onPressed: () =>
                context.read<OrganizationProvider>().loadOrganizations(),
          ),
        ],
      ),
      body: const SafeArea(top: false, child: OrganizationListView()),
    );
  }
}

/// Daftar grup (aktif & pending) + tombol "+ Buat Grup Organisasi".
/// Dipakai di halaman mandiri maupun tab "Grup" pada halaman Teman.
class OrganizationListView extends StatefulWidget {
  final String query;
  const OrganizationListView({super.key, this.query = ''});

  @override
  State<OrganizationListView> createState() => _OrganizationListViewState();
}

class _OrganizationListViewState extends State<OrganizationListView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<OrganizationProvider>().loadOrganizations();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrganizationProvider>();
    final q = widget.query.trim().toLowerCase();
    final orgs = provider.organizations
        .where((o) => q.isEmpty || o.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: context.colors.primary,
            onRefresh: provider.loadOrganizations,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
                  AppSpacing.md, AppSpacing.pageHorizontal, AppSpacing.lg),
              children: [
                GfSectionLabel(
                  'Organisasi Saya',
                  trailing: Text(
                    '${orgs.length} Grup',
                    style: TextStyle(
                      color: context.colors.mutedText,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (provider.isLoading && orgs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.section),
                    child: Center(
                      child: CircularProgressIndicator(
                          color: context.colors.primary),
                    ),
                  )
                else if (orgs.isEmpty)
                  GfEmptyState(
                    icon: provider.error != null
                        ? Icons.cloud_off_rounded
                        : Icons.groups_2_outlined,
                    title: provider.error != null
                        ? 'Gagal memuat grup'
                        : 'Belum ada grup organisasi',
                    subtitle: provider.error ??
                        'Buat grup untuk mengelola kas, pengeluaran, dan RAB kegiatan bersama.',
                  )
                else
                  for (final o in orgs) ...[
                    OrganizationCard(
                      organization: o,
                      onTap: () async {
                        await openOrganization(context, o);
                        if (context.mounted) {
                          context
                              .read<OrganizationProvider>()
                              .loadOrganizations();
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
              AppSpacing.pageHorizontal, AppSpacing.md),
          child: GfButton(
            label: 'Buat Grup Organisasi',
            icon: Icons.add_rounded,
            onPressed: () => openCreateOrganization(context),
          ),
        ),
      ],
    );
  }
}
