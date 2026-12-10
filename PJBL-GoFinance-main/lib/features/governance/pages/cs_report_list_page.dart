import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';
import 'package:go_finance/features/governance/pages/create_cs_ticket_page.dart';
import 'package:go_finance/features/governance/pages/cs_ticket_detail_page.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';

GfTone csTicketTone(CsTicketStatus s) => switch (s) {
      CsTicketStatus.open => GfTone.warning,
      CsTicketStatus.inProgress => GfTone.info,
      CsTicketStatus.resolved => GfTone.success,
    };

IconData csCategoryIcon(String category) => switch (category) {
      'Akun & Profil' => Icons.person_outline_rounded,
      'Transaksi' => Icons.swap_horiz_rounded,
      'Tagihan & Utang' => Icons.receipt_long_outlined,
      'Tabungan' => Icons.savings_outlined,
      'Grup Organisasi' => Icons.groups_2_outlined,
      _ => Icons.more_horiz_rounded,
    };

/// Pusat Bantuan & daftar laporan user (desain B01).
class CsReportListPage extends StatefulWidget {
  /// `true` saat dibuka dari tab "Bantuan" di bottom navigation utama.
  final bool asMainTab;

  const CsReportListPage({super.key, this.asMainTab = false});

  @override
  State<CsReportListPage> createState() => _CsReportListPageState();
}

class _CsReportListPageState extends State<CsReportListPage> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<GovernanceProvider>().loadTickets());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _create([String? category]) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => CreateCsTicketPage(initialCategory: category),
    ));
    if (ok == true && mounted) {
      showGfSnack(context, 'Laporan terkirim. Tim kami akan segera membantu.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final gov = context.watch<GovernanceProvider>();
    final q = _searchCtrl.text.trim().toLowerCase();
    final tickets = gov.tickets
        .where((t) =>
            q.isEmpty ||
            t.subject.toLowerCase().contains(q) ||
            t.category.toLowerCase().contains(q) ||
            t.code.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(context,
          title: 'Pusat Bantuan', showBack: !widget.asMainTab),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: context.colors.primary,
          onRefresh: gov.loadTickets,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal, 0,
                AppSpacing.pageHorizontal, AppSpacing.xxl),
            children: [
              Text(
                'Kami siap membantu kendala keuanganmu.',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 12),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                style: AppTextStyles.inputText.copyWith(
                    color: context.colors.textPrimary, fontSize: 14),
                decoration: gfInputDecoration(
                  context,
                  hint: 'Cari bantuan atau laporan…',
                  prefix: Icon(Icons.search_rounded,
                      color: context.colors.mutedText, size: 20),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              const GfSectionLabel('Kategori Bantuan'),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                childAspectRatio: 1.05,
                children: [
                  for (final c in CsCategories.all)
                    GfCard(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      onTap: () => _create(c),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: context.colors.softSurface,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Icon(csCategoryIcon(c),
                                color: context.colors.primaryText, size: 18),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.footnote.copyWith(
                              color: context.colors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              GfSectionLabel(
                'Laporan Saya',
                trailing: Text('${tickets.length} Tiket',
                    style: TextStyle(
                        color: context.colors.mutedText,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ),
              if (gov.isLoading && tickets.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xxl),
                  child: Center(
                      child: CircularProgressIndicator(
                          color: context.colors.primary)),
                )
              else if (tickets.isEmpty)
                GfEmptyState(
                  icon: gov.error != null
                      ? Icons.cloud_off_rounded
                      : Icons.support_agent_rounded,
                  title: gov.error != null
                      ? 'Gagal memuat laporan'
                      : 'Belum ada laporan',
                  subtitle: gov.error ??
                      'Laporkan kendala transaksi, tagihan, atau grup organisasi kepada tim kami.',
                )
              else
                for (final t in tickets) ...[
                  CsTicketCard(
                    ticket: t,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => CsTicketDetailPage(ticketId: t.id),
                    )),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
            ],
          ),
        ),
      ),
      floatingActionButton: widget.asMainTab
          ? FloatingActionButton.extended(
              heroTag: 'cs_create_report',
              onPressed: () => _create(),
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Buat Laporan',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: widget.asMainTab
          ? const AppBottomNav(currentIndex: NavTab.help)
          : GfBottomBar(
              child: GfButton(
                label: 'Buat Laporan',
                icon: Icons.add_rounded,
                onPressed: () => _create(),
              ),
            ),
    );
  }
}

class CsTicketCard extends StatelessWidget {
  final CsTicket ticket;
  final VoidCallback onTap;
  final bool showReporter;

  const CsTicketCard({
    super.key,
    required this.ticket,
    required this.onTap,
    this.showReporter = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    return GfCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      t.code,
                      style: AppTextStyles.footnote.copyWith(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: GfStatusBadge(
                          label: t.statusCode, tone: csTicketTone(t.status)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  t.subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                    color: context.colors.textPrimary,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (showReporter && t.userName.isNotEmpty) t.userName,
                    if (t.category.isNotEmpty) t.category,
                    'Diajukan ${formatGfDate(t.createdAt)}',
                  ].join(' • '),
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
          Icon(Icons.chevron_right_rounded, color: context.colors.mutedText),
        ],
      ),
    );
  }
}
