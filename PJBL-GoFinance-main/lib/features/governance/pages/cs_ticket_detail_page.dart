import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/full_screen_proof_viewer.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';
import 'package:go_finance/features/governance/pages/cs_report_list_page.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';

/// Detail tiket & thread pesan antara User dan System Admin (desain B03).
/// [isAdmin] mengaktifkan tombol "Tandai Selesai" untuk System Admin.
class CsTicketDetailPage extends StatefulWidget {
  final String ticketId;
  final bool isAdmin;

  const CsTicketDetailPage({
    super.key,
    required this.ticketId,
    this.isAdmin = false,
  });

  @override
  State<CsTicketDetailPage> createState() => _CsTicketDetailPageState();
}

class _CsTicketDetailPageState extends State<CsTicketDetailPage> {
  final _replyCtrl = TextEditingController();
  bool _isSending = false;
  bool _isResolving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context
        .read<GovernanceProvider>()
        .loadTicketDetail(widget.ticketId));
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _replyCtrl.text.trim();
    if (text.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    final gov = context.read<GovernanceProvider>();
    final ok = await gov.replyTicket(ticketId: widget.ticketId, message: text);
    if (!mounted) return;
    setState(() => _isSending = false);
    if (ok) {
      _replyCtrl.clear();
      FocusScope.of(context).unfocus();
    } else {
      showGfSnack(context, gov.error ?? 'Gagal mengirim balasan.', error: true);
    }
  }

  Future<void> _resolve() async {
    if (_isResolving) return;
    final confirm = await showGfConfirmDialog(
      context,
      title: 'Tandai Laporan Selesai?',
      message: 'Tiket akan ditutup dan user tidak dapat membalas lagi.',
      confirmLabel: 'Tandai Selesai',
    );
    if (!confirm || !mounted) return;
    setState(() => _isResolving = true);
    final gov = context.read<GovernanceProvider>();
    final ok = await gov.resolveTicket(widget.ticketId);
    if (!mounted) return;
    setState(() => _isResolving = false);
    showGfSnack(context,
        ok ? 'Laporan ditandai selesai.' : (gov.error ?? 'Gagal memproses.'),
        error: !ok);
  }

  @override
  Widget build(BuildContext context) {
    final gov = context.watch<GovernanceProvider>();
    final detail = gov.ticketDetailOf(widget.ticketId);
    final t = detail?.ticket;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: gfAppBar(
        context,
        title: 'Detail Laporan',
        badge: t == null
            ? null
            : GfStatusBadge(label: t.statusCode, tone: csTicketTone(t.status)),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: Icon(Icons.refresh_rounded, color: context.colors.primaryText),
            onPressed: () => gov.loadTicketDetail(widget.ticketId),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: t == null
            ? Center(
                child: gov.error != null
                    ? GfEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Gagal memuat laporan',
                        subtitle: gov.error,
                      )
                    : CircularProgressIndicator(color: context.colors.primary),
              )
            : Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      color: context.colors.primary,
                      onRefresh: () async {
                        await gov.loadTicketDetail(widget.ticketId);
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.pageHorizontal,
                            AppSpacing.sm,
                            AppSpacing.pageHorizontal,
                            AppSpacing.lg),
                        children: [
                          _TicketCard(ticket: t, showReporter: widget.isAdmin),
                          const SizedBox(height: AppSpacing.lg),
                          const GfSectionLabel('Riwayat Penanganan'),
                          if (detail!.messages.isEmpty)
                            const GfInfoBanner(
                              tone: GfTone.warning,
                              icon: Icons.hourglass_top_rounded,
                              text:
                                  'Laporan sudah diterima dan sedang menunggu antrean tim System Admin.',
                            )
                          else
                            for (final m in detail.messages)
                              _MessageBubble(
                                message: m,
                                mine: widget.isAdmin ? m.isAdmin : !m.isAdmin,
                              ),
                          if (t.isResolved) ...[
                            const SizedBox(height: AppSpacing.md),
                            const GfInfoBanner(
                              icon: Icons.check_circle_outline_rounded,
                              text:
                                  'Catatan Tim Dukungan: laporan ini sudah diselesaikan. Buat laporan baru jika kendala berlanjut.',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (!t.isResolved) _buildComposer(context),
                ],
              ),
      ),
      bottomNavigationBar: widget.isAdmin && t != null && !t.isResolved
          ? GfBottomBar(
              child: GfButton(
                label: 'Tandai Selesai',
                icon: Icons.check_circle_outline_rounded,
                loading: _isResolving,
                onPressed: _resolve,
              ),
            )
          : null,
    );
  }

  Widget _buildComposer(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
          AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _replyCtrl,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: AppTextStyles.inputText
                  .copyWith(color: context.colors.textPrimary, fontSize: 14),
              decoration: gfInputDecoration(
                context,
                hint: widget.isAdmin
                    ? 'Balas sebagai System Admin…'
                    : 'Tulis balasan untuk tim dukungan…',
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            tooltip: 'Kirim',
            onPressed: _isSending ? null : _send,
            icon: _isSending
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: context.colors.primary),
                  )
                : Icon(Icons.send_rounded, color: context.colors.primaryText),
          ),
        ],
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  final CsTicket ticket;
  final bool showReporter;
  const _TicketCard({required this.ticket, required this.showReporter});

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    return GfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tiket ${t.code}',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (t.category.isNotEmpty)
                Flexible(
                  child: GfStatusBadge(label: t.category, tone: GfTone.success),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            t.subject,
            style: AppTextStyles.billName.copyWith(
              color: context.colors.textPrimary,
              fontSize: 15,
            ),
          ),
          if (showReporter && (t.userName.isNotEmpty || t.userEmail.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Pelapor: ${[t.userName, t.userEmail].where((s) => s.isNotEmpty).join(' • ')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 11),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            t.description,
            style: AppTextStyles.footnote.copyWith(
              color: context.colors.textPrimary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Diajukan ${formatGfDate(t.createdAt, withTime: true)}',
            style: AppTextStyles.footnote
                .copyWith(color: context.colors.mutedText, fontSize: 10.5),
          ),
          if (t.proofUrl != null) ...[
            const SizedBox(height: AppSpacing.md),
            ProofThumbnailTile(
              url: t.proofUrl,
              label: 'Lampiran Laporan',
              actionLabel: 'Lihat Bukti',
            ),
          ],
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final CsMessage message;
  final bool mine;
  const _MessageBubble({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) {
    final m = message;
    final sender = m.isAdmin
        ? 'System Admin'
        : (m.senderName.isEmpty ? 'Pengguna' : m.senderName);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: mine ? context.colors.softSurface : context.colors.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(AppSpacing.radiusMd),
              topRight: const Radius.circular(AppSpacing.radiusMd),
              bottomLeft: Radius.circular(mine ? AppSpacing.radiusMd : 4),
              bottomRight: Radius.circular(mine ? 4 : AppSpacing.radiusMd),
            ),
            border: Border.all(color: context.colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.isAdmin) ...[
                    Icon(Icons.verified_rounded,
                        size: 13, color: context.colors.primaryText),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.footnote.copyWith(
                        color: m.isAdmin
                            ? context.colors.primaryText
                            : context.colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                m.message,
                style: AppTextStyles.footnote.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatGfDate(m.createdAt, withTime: true),
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
