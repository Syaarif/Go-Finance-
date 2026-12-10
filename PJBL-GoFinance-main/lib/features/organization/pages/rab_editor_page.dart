import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';

/// Dialog membuat RAB kegiatan baru. Mengembalikan id RAB baru.
Future<String?> showCreateRabDialog(BuildContext context,
    {required String orgId}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
    ),
    builder: (_) => _CreateRabSheet(orgId: orgId),
  );
}

class _CreateRabSheet extends StatefulWidget {
  final String orgId;
  const _CreateRabSheet({required this.orgId});

  @override
  State<_CreateRabSheet> createState() => _CreateRabSheetState();
}

class _CreateRabSheetState extends State<_CreateRabSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 14));
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (_isSubmitting || _nameCtrl.text.trim().isEmpty) return;
    setState(() => _isSubmitting = true);
    final p = context.read<OrganizationProvider>();
    final id = await p.createRab(
      orgId: widget.orgId,
      eventName: _nameCtrl.text,
      eventDate: _date,
      description: _descCtrl.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (id == null) {
      showGfSnack(context, p.error ?? 'Gagal membuat RAB.', error: true);
      return;
    }
    Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.lg, AppSpacing.pageHorizontal, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Buat RAB Kegiatan',
                  style: AppTextStyles.sheetTitle
                      .copyWith(color: context.colors.textPrimary)),
              const GfFieldLabel('Nama Kegiatan', required: true),
              GfTextField(
                controller: _nameCtrl,
                hint: 'Contoh: Class Meeting 2027',
                maxLength: 100,
                onChanged: (_) => setState(() {}),
              ),
              const GfFieldLabel('Tanggal Kegiatan'),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                child: InputDecorator(
                  decoration: gfInputDecoration(context,
                      suffix: Icon(Icons.calendar_today_rounded,
                          size: 18, color: context.colors.mutedText)),
                  child: Text(formatGfDate(_date),
                      style: AppTextStyles.inputText.copyWith(
                          color: context.colors.textPrimary, fontSize: 14)),
                ),
              ),
              const GfFieldLabel('Deskripsi (Opsional)'),
              GfTextField(controller: _descCtrl, maxLines: 3, maxLength: 300),
              const SizedBox(height: AppSpacing.md),
              GfButton(
                label: 'Buat RAB',
                loading: _isSubmitting,
                onPressed: _nameCtrl.text.trim().isEmpty ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu baris tabel RAB yang tersinkron live dengan server.
class _LiveRow {
  _LiveRow(RabItem item)
      : id = item.id,
        synced = item,
        updatedByName = item.updatedByName,
        name = TextEditingController(text: item.itemName),
        category = TextEditingController(text: item.category),
        qty = TextEditingController(text: _fmtQty(item.qty)),
        unit = TextEditingController(text: item.unit),
        price = TextEditingController(text: _fmtPrice(item.unitPrice)),
        notes = TextEditingController(text: item.notes) {
    for (var i = 0; i < 6; i++) {
      focus.add(FocusNode());
    }
  }

  /// Kunci stabil untuk widget (tidak berubah saat baris baru mendapat id).
  final Key key = UniqueKey();
  String? id;
  RabItem synced;
  String updatedByName;
  final TextEditingController name;
  final TextEditingController category;
  final TextEditingController qty;
  final TextEditingController unit;
  final TextEditingController price;
  final TextEditingController notes;
  final List<FocusNode> focus = [];

  Timer? debounce;
  bool dirty = false;
  bool saving = false;
  bool queued = false;
  String? error;
  DateTime? remoteFlashUntil;

  static String _fmtQty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toString();
  static String _fmtPrice(double p) =>
      p > 0 ? formatRupiah(p).replaceFirst('Rp ', '') : '';

  bool get hasFocus => focus.any((f) => f.hasFocus);

  /// Baris sedang dipegang pengguna lokal -> jangan ditimpa data server.
  bool get isLocallyActive => dirty || saving || queued || hasFocus;

  bool get isBlankNew => id == null && toItem().itemName.isEmpty;

  RabItem toItem() => RabItem(
        id: id,
        itemName: name.text.trim(),
        category: category.text.trim(),
        qty: double.tryParse(qty.text.replaceAll(',', '.')) ?? 0,
        unit: unit.text.trim().isEmpty ? 'pcs' : unit.text.trim(),
        unitPrice: parseRupiah(price.text),
        notes: notes.text.trim(),
      );

  void _setText(TextEditingController c, String v) {
    if (c.text != v) c.text = v;
  }

  /// Terapkan versi server ke controller (hanya saat baris tidak aktif).
  void applyServer(RabItem item) {
    id = item.id;
    synced = item;
    updatedByName = item.updatedByName;
    _setText(name, item.itemName);
    _setText(category, item.category);
    _setText(qty, _fmtQty(item.qty));
    _setText(unit, item.unit);
    _setText(price, _fmtPrice(item.unitPrice));
    _setText(notes, item.notes);
  }

  void dispose() {
    debounce?.cancel();
    for (final c in [name, category, qty, unit, price, notes]) {
      c.dispose();
    }
    for (final f in focus) {
      f.dispose();
    }
  }
}

/// Editor RAB Kegiatan ala spreadsheet (desain A10) dengan edit LIVE:
/// - Group Admin selalu bisa mengedit.
/// - Anggota wajib meminta izin (desain A11); setelah disetujui admin, anggota
///   bisa mengedit secara live sampai izin dicabut atau RAB difinalisasi.
/// - Setiap baris tersimpan otomatis & perubahan anggota lain muncul langsung.
class RabEditorPage extends StatefulWidget {
  final String orgId;
  final String rabId;

  /// Interval sinkronisasi live (dapat diperpendek di pengujian).
  final Duration pollInterval;

  const RabEditorPage({
    super.key,
    required this.orgId,
    required this.rabId,
    this.pollInterval = const Duration(seconds: 3),
  });

  @override
  State<RabEditorPage> createState() => _RabEditorPageState();
}

class _RabEditorPageState extends State<RabEditorPage>
    with WidgetsBindingObserver {
  static const _saveDelay = Duration(milliseconds: 700);

  late String _rabId;
  final List<_LiveRow> _rows = [];
  Timer? _poll;
  bool _loading = true;
  bool _polling = false;
  bool _wasEditable = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _rabId = widget.rabId;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _sync();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  OrganizationProvider get _p => context.read<OrganizationProvider>();

  bool _editableFor(RabDetail? d) =>
      d != null &&
      OrgPermissions.canEditRab(d.myRole,
          canEditNow: d.canEditNow, isFinalized: d.rab.isFinalized);

  bool get _hasPending => _rows.any((r) => r.dirty || r.saving || r.queued);
  bool get _hasError => _rows.any((r) => r.error != null);

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(widget.pollInterval, (_) => _sync());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final p = _p;
    final futures = <Future<void>>[
      if (p.rabsOf(widget.orgId).isEmpty) p.loadRabs(widget.orgId),
      if (p.detailOf(widget.orgId) == null) p.loadDetail(widget.orgId),
    ];
    final cached = p.rabDetailOf(_rabId);
    final detail = await p.loadRabDetail(
        orgId: widget.orgId, rabId: _rabId, editing: _editableFor(cached));
    await Future.wait(futures);
    if (!mounted) return;
    for (final r in _rows) {
      r.dispose();
    }
    _rows
      ..clear()
      ..addAll((detail?.items ?? const <RabItem>[]).map(_LiveRow.new));
    _wasEditable = _editableFor(detail);
    setState(() => _loading = false);
    _startPolling();
  }

  /// Tarik versi terbaru dari server & gabungkan tanpa mengganggu ketikan.
  Future<void> _sync() async {
    if (_polling || _loading || _leaving || !mounted) return;
    _polling = true;
    try {
      final p = _p;
      final d = await p.loadRabDetail(
        orgId: widget.orgId,
        rabId: _rabId,
        editing: _editableFor(p.rabDetailOf(_rabId)),
        silent: true,
      );
      if (d == null || !mounted) return;
      final editable = _editableFor(d);
      if (_wasEditable && !editable) {
        _dropUnsaved();
        showGfSnack(
          context,
          d.rab.isFinalized
              ? 'RAB telah difinalisasi Admin Grup. Tabel terkunci.'
              : 'Izin edit kamu dicabut Admin Grup.',
          error: true,
        );
      } else if (!_wasEditable && editable && !d.isGroupAdmin) {
        showGfSnack(context, 'Izin edit disetujui! Kamu bisa mengedit RAB sekarang.');
      }
      _wasEditable = editable;
      setState(() => _merge(d.items));
    } finally {
      _polling = false;
    }
  }

  void _dropUnsaved() {
    for (final r in _rows) {
      r.debounce?.cancel();
      r.dirty = false;
      r.queued = false;
      r.error = null;
    }
    _rows.removeWhere((r) {
      if (r.id == null) {
        r.dispose();
        return true;
      }
      return false;
    });
  }

  void _merge(List<RabItem> serverItems) {
    final byId = {for (final r in _rows) if (r.id != null) r.id!: r};
    final serverIds = <String>{};
    final ordered = <_LiveRow>[];
    final now = DateTime.now();
    for (final item in serverItems) {
      final id = item.id;
      if (id == null) continue;
      serverIds.add(id);
      final row = byId[id];
      if (row == null) {
        ordered.add(_LiveRow(item)
          ..remoteFlashUntil = now.add(const Duration(seconds: 3)));
        continue;
      }
      if (!row.isLocallyActive && !row.synced.sameContentAs(item)) {
        row.applyServer(item);
        row.remoteFlashUntil = now.add(const Duration(seconds: 3));
      } else if (!row.isLocallyActive) {
        row.updatedByName = item.updatedByName;
      }
      ordered.add(row);
    }
    // Baris yang dihapus anggota lain: buang bila tidak sedang dipegang.
    for (final r in _rows) {
      if (r.id != null && !serverIds.contains(r.id)) {
        if (r.isLocallyActive) {
          ordered.add(r);
        } else {
          r.dispose();
        }
      }
    }
    // Baris baru lokal yang belum tersimpan tetap di bawah.
    ordered.addAll(_rows.where((r) => r.id == null));
    _rows
      ..clear()
      ..addAll(ordered);
  }

  void _onEdited(_LiveRow row) {
    row.dirty = true;
    row.error = null;
    row.debounce?.cancel();
    row.debounce = Timer(_saveDelay, () => _flush(row));
    setState(() {});
  }

  Future<void> _flush(_LiveRow row) async {
    row.debounce?.cancel();
    if (!mounted || !_rows.contains(row)) return;
    if (row.saving) {
      row.queued = true;
      return;
    }
    if (!row.dirty) return;
    final item = row.toItem();
    // Baris baru tanpa nama belum dikirim agar tidak ada baris kosong.
    if (row.id == null && item.itemName.isEmpty) return;
    setState(() {
      row.saving = true;
      row.dirty = false;
    });
    final saved = await _p.upsertRabItem(
        orgId: widget.orgId, rabId: _rabId, item: item);
    if (!mounted) return;
    setState(() {
      row.saving = false;
      if (saved != null) {
        row.id = saved.id;
        row.synced = saved;
        row.updatedByName = saved.updatedByName;
        row.error = null;
      } else {
        final msg = _p.error ?? 'Gagal menyimpan baris.';
        if (msg.contains('dihapus')) {
          _rows.remove(row);
          row.dispose();
          showGfSnack(context, 'Baris yang kamu edit sudah dihapus anggota lain.',
              error: true);
          return;
        }
        row.error = msg;
        row.dirty = true;
      }
    });
    if (row.queued && _rows.contains(row)) {
      row.queued = false;
      row.dirty = true;
      await _flush(row);
    }
  }

  Future<void> _flushAll() async {
    await Future.wait(_rows
        .where((r) => r.dirty || r.queued)
        .map((r) => _flush(r)));
  }

  void _addRow() {
    final row = _LiveRow(const RabItem(itemName: '', unit: 'pcs'));
    setState(() => _rows.add(row));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rows.contains(row)) row.focus.first.requestFocus();
    });
  }

  Future<void> _removeRow(_LiveRow row) async {
    row.debounce?.cancel();
    if (row.id == null) {
      setState(() => _rows.remove(row));
      row.dispose();
      return;
    }
    final item = row.toItem();
    final ok = await showGfConfirmDialog(
      context,
      title: 'Hapus baris?',
      message:
          '"${item.itemName.isEmpty ? 'Baris tanpa nama' : item.itemName}" akan dihapus untuk semua anggota.',
      confirmLabel: 'Hapus',
      danger: true,
    );
    if (!ok || !mounted) return;
    final p = _p;
    final done =
        await p.deleteRabItem(orgId: widget.orgId, rabId: _rabId, itemId: row.id!);
    if (!mounted) return;
    if (done) {
      setState(() => _rows.remove(row));
      row.dispose();
    } else {
      showGfSnack(context, p.error ?? 'Gagal menghapus baris.', error: true);
    }
  }

  Future<void> _requestEdit(RabDetail d) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
      ),
      builder: (_) => _EditRequestSheet(
        orgId: widget.orgId,
        rab: d.rab,
        orgName: _p.detailOf(widget.orgId)?.organization.name ?? '',
      ),
    );
    if (ok == true && mounted) {
      showGfSnack(context, 'Permintaan izin edit dikirim ke Admin Grup.');
    }
  }

  Future<void> _respondEdit(RabEditRequest r, bool approve) async {
    final p = _p;
    final ok = await p.respondRabEdit(
      orgId: widget.orgId,
      rabId: _rabId,
      requestId: r.id,
      approve: approve,
    );
    if (!mounted) return;
    showGfSnack(
      context,
      ok
          ? (approve
              ? '${r.requesterName} sekarang bisa mengedit RAB secara live.'
              : 'Permintaan izin ditolak.')
          : (p.error ?? 'Gagal memproses izin.'),
      error: !ok,
    );
  }

  Future<void> _revokeEdit(RabEditRequest r) async {
    final confirm = await showGfConfirmDialog(
      context,
      title: 'Cabut izin edit?',
      message: '${r.requesterName} tidak bisa mengedit RAB ini lagi sampai meminta izin baru.',
      confirmLabel: 'Cabut Izin',
      danger: true,
    );
    if (!confirm || !mounted) return;
    final p = _p;
    final ok = await p.revokeRabEdit(
        orgId: widget.orgId, rabId: _rabId, requestId: r.id);
    if (!mounted) return;
    showGfSnack(context,
        ok ? 'Izin edit ${r.requesterName} dicabut.' : (p.error ?? 'Gagal mencabut izin.'),
        error: !ok);
  }

  Future<void> _toggleFinal(RabDetail d) async {
    final finalize = !d.rab.isFinalized;
    if (finalize) await _flushAll();
    if (!mounted) return;
    final confirm = await showGfConfirmDialog(
      context,
      title: finalize ? 'Finalisasi RAB?' : 'Buka kembali RAB?',
      message: finalize
          ? 'RAB akan terkunci untuk semua anggota dan seluruh izin edit dicabut.'
          : 'RAB kembali ke DRAFT. Anggota perlu meminta izin edit lagi.',
      confirmLabel: finalize ? 'Finalisasi' : 'Buka Kembali',
    );
    if (!confirm || !mounted) return;
    final p = _p;
    final ok = await p.setRabFinalized(
        orgId: widget.orgId, rabId: _rabId, finalized: finalize);
    if (!mounted) return;
    if (ok) {
      _wasEditable = _editableFor(p.rabDetailOf(_rabId));
      setState(() => _merge(p.rabDetailOf(_rabId)?.items ?? const []));
    }
    showGfSnack(
      context,
      ok
          ? (finalize ? 'RAB difinalisasi & terkunci.' : 'RAB dibuka kembali.')
          : (p.error ?? 'Gagal mengubah status RAB.'),
      error: !ok,
    );
  }

  Future<void> _switchRab(String id) async {
    if (id == _rabId) return;
    await _flushAll();
    if (!mounted) return;
    setState(() => _rabId = id);
    await _load();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _poll?.cancel();
    FocusScope.of(context).unfocus();
    await _flushAll();
    // Tunggu penyimpanan yang masih berjalan (maks. ~5 detik).
    for (var i = 0; i < 50 && _rows.any((r) => r.saving); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (_hasError) {
      final discard = await showGfConfirmDialog(
        context,
        title: 'Ada baris gagal tersimpan',
        message: 'Keluar sekarang akan membuang perubahan yang gagal tersimpan.',
        confirmLabel: 'Keluar',
        danger: true,
      );
      if (!discard || !mounted) {
        _leaving = false;
        _startPolling();
        return;
      }
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<OrganizationProvider>();
    final d = p.rabDetailOf(_rabId);
    final rabs = p.rabsOf(widget.orgId);
    final balance = p.detailOf(widget.orgId)?.organization.treasuryBalance ?? 0;

    return PopScope(
      canPop: !_hasPending && !_hasError,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: context.colors.canvas,
        appBar: gfAppBar(
          context,
          title: 'RAB Kegiatan',
          actions: [
            if (d != null && _editableFor(d))
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: Center(child: _SaveIndicator(rows: _rows)),
              ),
            IconButton(
              tooltip: 'Muat ulang',
              icon: Icon(Icons.refresh_rounded,
                  color: context.colors.primaryText),
              onPressed: _hasPending ? null : _load,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: (_loading && d == null)
              ? Center(
                  child: CircularProgressIndicator(
                      color: context.colors.primary))
              : d == null
                  ? GfEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'Gagal memuat RAB',
                      subtitle: p.error,
                      action: SizedBox(
                        width: 160,
                        child: GfButton(label: 'Coba Lagi', onPressed: _load),
                      ),
                    )
                  : _buildBody(context, p, d, rabs, balance),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, OrganizationProvider p, RabDetail d,
      List<RabModel> rabs, double balance) {
    final editable = _editableFor(d);
    final liveTotal = RabItem.totalOf(_rows.map((r) => r.toItem()));
    final remaining = balance - liveTotal;
    final others = d.otherActiveEditors;

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
          AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
      children: [
        _RabSelector(current: d.rab, rabs: rabs, onSelected: _switchRab),
        const SizedBox(height: AppSpacing.md),
        GfCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                  child: _summary(context, 'Saldo Kas', formatRupiah(balance),
                      context.colors.textPrimary)),
              Expanded(
                  child: _summary(context, 'Estimasi RAB',
                      formatRupiah(liveTotal), context.colors.warningText)),
              Expanded(
                  child: _summary(
                      context,
                      'Sisa Anggaran',
                      formatRupiah(remaining),
                      remaining < 0
                          ? context.colors.negative
                          : context.colors.primaryText)),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LivePresenceBar(editors: others, live: !d.rab.isFinalized),
        const SizedBox(height: AppSpacing.sm),
        if (d.isGroupAdmin) ...[
          if (d.pendingEditRequests.isNotEmpty) ...[
            const GfSectionLabel('Permintaan Izin Edit'),
            for (final r in d.pendingEditRequests) ...[
              _EditRequestCard(
                request: r,
                busy: p.isBusy('rab_resp_${r.id}'),
                onApprove: () => _respondEdit(r, true),
                onReject: () => _respondEdit(r, false),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
          if (d.editors.isNotEmpty) ...[
            const GfSectionLabel('Anggota dengan Izin Edit'),
            _EditorsCard(
              editors: d.editors,
              busyOf: (r) => p.isBusy('rab_resp_${r.id}'),
              onRevoke: _revokeEdit,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        _accessBanner(d, editable),
        const SizedBox(height: AppSpacing.md),
        _RabTable(
          rows: _rows,
          editable: editable,
          onEdited: _onEdited,
          onSubmitted: _flush,
          onRemove: _removeRow,
        ),
        if (editable) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addRow,
              icon: Icon(Icons.add_rounded,
                  size: 18, color: context.colors.primaryText),
              label: Text('Tambah Baris',
                  style: TextStyle(
                      color: context.colors.primaryText,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: context.colors.softSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text('Total Anggaran RAB',
                    style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary, fontSize: 13)),
              ),
              Text(formatRupiah(liveTotal),
                  style: AppTextStyles.billAmount.copyWith(
                      color: context.colors.primaryText, fontSize: 16)),
            ],
          ),
        ),
        if (OrgPermissions.canFinalizeRab(d.myRole)) ...[
          const SizedBox(height: AppSpacing.md),
          GfButton(
            label: d.rab.isFinalized ? 'Buka Kembali RAB' : 'Finalisasi RAB',
            icon: d.rab.isFinalized
                ? Icons.lock_open_rounded
                : Icons.verified_outlined,
            style: d.rab.isFinalized
                ? GfButtonStyle.outlined
                : GfButtonStyle.primary,
            loading: p.isBusy('rab_status_$_rabId'),
            onPressed: _hasPending ? null : () => _toggleFinal(d),
          ),
        ],
      ],
    );
  }

  Widget _accessBanner(RabDetail d, bool editable) {
    if (d.isOversight) {
      return const GfInfoBanner(
        tone: GfTone.info,
        icon: Icons.visibility_outlined,
        text: 'Mode pengawasan System Admin — RAB hanya dapat dilihat.',
      );
    }
    if (d.rab.isFinalized) {
      return const GfInfoBanner(
        icon: Icons.verified_rounded,
        text: 'RAB sudah FINAL dan terkunci untuk semua anggota.',
      );
    }
    if (d.isGroupAdmin) {
      return const GfInfoBanner(
        icon: Icons.bolt_rounded,
        text:
            'Edit live aktif. Setiap perubahan tersimpan otomatis dan langsung terlihat oleh anggota lain.',
      );
    }
    if (editable) {
      return const GfInfoBanner(
        icon: Icons.lock_open_rounded,
        text:
            'Izin edit dari Admin aktif. Perubahanmu tersimpan otomatis & terlihat live oleh anggota lain.',
      );
    }
    return GfInfoBanner(
      tone: GfTone.warning,
      icon: Icons.lock_outline_rounded,
      text: d.hasPendingEditRequest
          ? 'RAB terkunci. Permintaan izin edit kamu sedang ditinjau Admin Grup.'
          : 'RAB dikunci Admin Grup. Minta izin untuk ikut mengedit secara live.',
      action: d.hasPendingEditRequest
          ? const GfStatusBadge(label: 'Menunggu Admin', tone: GfTone.warning)
          : SizedBox(
              height: 32,
              child: ElevatedButton(
                onPressed: () => _requestEdit(d),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm)),
                ),
                child: const Text('Minta Izin Edit',
                    style:
                        TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
    );
  }

  Widget _summary(BuildContext context, String label, String value, Color c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.footnote
                .copyWith(color: context.colors.mutedText, fontSize: 10.5)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: AppTextStyles.billAmount.copyWith(color: c, fontSize: 13)),
        ),
      ],
    );
  }
}

/// Status simpan otomatis di app bar: Menyimpan… / Tersimpan / Gagal.
class _SaveIndicator extends StatelessWidget {
  final List<_LiveRow> rows;
  const _SaveIndicator({required this.rows});

  @override
  Widget build(BuildContext context) {
    final failed = rows.any((r) => r.error != null);
    final busy = rows.any((r) => r.saving || r.dirty || r.queued);
    final (IconData icon, String label, Color color) = failed
        ? (Icons.error_outline_rounded, 'Gagal', context.colors.negative)
        : busy
            ? (Icons.sync_rounded, 'Menyimpan…', context.colors.warningText)
            : (Icons.cloud_done_outlined, 'Tersimpan', context.colors.primaryText);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 3),
        Text(label,
            style: AppTextStyles.footnote.copyWith(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

/// Indikator siapa saja yang sedang mengedit RAB secara live.
class _LivePresenceBar extends StatelessWidget {
  final List<RabActiveEditor> editors;
  final bool live;
  const _LivePresenceBar({required this.editors, required this.live});

  @override
  Widget build(BuildContext context) {
    final names = editors.map((e) => e.name.split(' ').first).toList();
    final text = !live
        ? 'Sinkron live nonaktif (RAB final)'
        : names.isEmpty
            ? 'Sinkron live aktif • belum ada anggota lain yang mengedit'
            : names.length <= 2
                ? '${names.join(' & ')} sedang mengedit'
                : '${names.take(2).join(', ')} +${names.length - 2} sedang mengedit';
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: live ? context.colors.primary : context.colors.mutedText,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(
                  color: context.colors.textPrimary, fontSize: 11.5),
            ),
          ),
          if (editors.isNotEmpty)
            SizedBox(
              height: 26,
              width: 18.0 * editors.take(3).length + 8,
              child: Stack(
                children: [
                  for (var i = 0; i < editors.take(3).length; i++)
                    Positioned(
                      left: i * 18.0,
                      child: GfAvatar(initials: editors[i].initials, size: 26),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Daftar anggota yang memegang izin edit + tombol cabut (khusus admin).
class _EditorsCard extends StatelessWidget {
  final List<RabEditRequest> editors;
  final bool Function(RabEditRequest) busyOf;
  final ValueChanged<RabEditRequest> onRevoke;

  const _EditorsCard({
    required this.editors,
    required this.busyOf,
    required this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    return GfCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          for (var i = 0; i < editors.length; i++) ...[
            ListTile(
              dense: true,
              leading: GfAvatar(initials: editors[i].initials, size: 32),
              title: Text(editors[i].requesterName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                      color: context.colors.textPrimary, fontSize: 13)),
              subtitle: Text('Boleh edit live',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.primaryText, fontSize: 11)),
              trailing: busyOf(editors[i])
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: context.colors.negative))
                  : TextButton(
                      onPressed: () => onRevoke(editors[i]),
                      child: Text('Cabut',
                          style: TextStyle(
                              color: context.colors.negative,
                              fontWeight: FontWeight.w700)),
                    ),
            ),
            if (i != editors.length - 1)
              Divider(height: 1, color: context.colors.border),
          ],
        ],
      ),
    );
  }
}

class _RabTable extends StatelessWidget {
  final List<_LiveRow> rows;
  final bool editable;
  final ValueChanged<_LiveRow> onEdited;
  final ValueChanged<_LiveRow> onSubmitted;
  final ValueChanged<_LiveRow> onRemove;

  const _RabTable({
    required this.rows,
    required this.editable,
    required this.onEdited,
    required this.onSubmitted,
    required this.onRemove,
  });

  static const _headers = [
    'No',
    'Nama Item',
    'Kategori',
    'Qty',
    'Satuan',
    'Harga Satuan',
    'Subtotal',
    'Catatan',
    'Diubah oleh',
  ];
  static const _widths = <double>[40, 160, 120, 60, 76, 120, 120, 150, 104];

  @override
  Widget build(BuildContext context) {
    final widths = [..._widths, if (editable) 44.0];
    final headerStyle = AppTextStyles.footnote.copyWith(
      color: context.colors.textPrimary,
      fontWeight: FontWeight.w700,
      fontSize: 11.5,
    );
    final cellStyle = AppTextStyles.footnote.copyWith(
      color: context.colors.textPrimary,
      fontSize: 12,
    );
    final now = DateTime.now();

    Widget cell(Widget child, double w,
            {Alignment align = Alignment.centerLeft}) =>
        Container(
          width: w,
          constraints: const BoxConstraints(minHeight: 44),
          alignment: align,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: child,
        );

    Widget input(_LiveRow row, TextEditingController c, FocusNode f, double w,
        {bool number = false,
        bool money = false,
        TextAlign align = TextAlign.left}) {
      if (!editable) {
        return cell(
          Text(c.text.isEmpty ? '-' : (money ? 'Rp ${c.text}' : c.text),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: align,
              style: cellStyle),
          w,
          align: align == TextAlign.right
              ? Alignment.centerRight
              : Alignment.centerLeft,
        );
      }
      final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(
            color: row.error != null
                ? context.colors.negative
                : context.colors.border),
      );
      return cell(
        TextField(
          controller: c,
          focusNode: f,
          onChanged: (_) => onEdited(row),
          onSubmitted: (_) => onSubmitted(row),
          onTapOutside: (_) {
            if (f.hasFocus) {
              f.unfocus();
              onSubmitted(row);
            }
          },
          textAlign: align,
          style: cellStyle,
          keyboardType: number || money
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          inputFormatters: money
              ? [RupiahInputFormatter()]
              : number
                  ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
                  : null,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: context.colors.canvas,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            border: border,
            enabledBorder: border,
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: context.colors.primary),
            ),
          ),
        ),
        w,
      );
    }

    Widget statusCell(_LiveRow r) {
      if (r.error != null) {
        return Tooltip(
          message: r.error!,
          child: InkWell(
            onTap: () => onSubmitted(r),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh_rounded,
                    size: 14, color: context.colors.negative),
                const SizedBox(width: 2),
                Text('Ulangi',
                    style: cellStyle.copyWith(
                        color: context.colors.negative,
                        fontWeight: FontWeight.w700,
                        fontSize: 11)),
              ],
            ),
          ),
        );
      }
      if (r.saving || r.dirty) {
        return Text(r.id == null && r.isBlankNew ? 'Isi nama item' : 'Menyimpan…',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: cellStyle.copyWith(
                color: context.colors.warningText, fontSize: 11));
      }
      return Text(r.updatedByName.isEmpty ? '-' : r.updatedByName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: cellStyle.copyWith(
              color: context.colors.mutedText, fontSize: 11));
    }

    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: context.colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              color: context.colors.softSurface,
              child: Row(
                children: [
                  for (var i = 0; i < _headers.length; i++)
                    cell(
                      Text(_headers[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: headerStyle),
                      widths[i],
                      align: (i == 3 || i == 5 || i == 6)
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                    ),
                  if (editable) cell(const SizedBox.shrink(), widths.last),
                ],
              ),
            ),
            if (rows.isEmpty)
              SizedBox(
                width: widths.fold<double>(0, (a, b) => a + b),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    editable
                        ? 'Belum ada item. Ketuk "Tambah Baris" untuk mulai.'
                        : 'Belum ada item anggaran.',
                    style: AppTextStyles.footnote
                        .copyWith(color: context.colors.mutedText),
                  ),
                ),
              ),
            for (var r = 0; r < rows.length; r++)
              AnimatedContainer(
                key: rows[r].key,
                duration: const Duration(milliseconds: 400),
                decoration: BoxDecoration(
                  color: (rows[r].remoteFlashUntil?.isAfter(now) ?? false)
                      ? context.colors.softSurface
                      : Colors.transparent,
                  border: Border(
                      top: BorderSide(
                          color: context.colors.border, width: 0.8)),
                ),
                child: Row(
                  children: [
                    cell(Text('${r + 1}', style: cellStyle), widths[0]),
                    input(rows[r], rows[r].name, rows[r].focus[0], widths[1]),
                    input(rows[r], rows[r].category, rows[r].focus[1],
                        widths[2]),
                    input(rows[r], rows[r].qty, rows[r].focus[2], widths[3],
                        number: true, align: TextAlign.right),
                    input(rows[r], rows[r].unit, rows[r].focus[3], widths[4]),
                    input(rows[r], rows[r].price, rows[r].focus[4], widths[5],
                        money: true, align: TextAlign.right),
                    cell(
                      Text(
                        formatRupiah(rows[r].toItem().subtotal),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: cellStyle.copyWith(fontWeight: FontWeight.w700),
                      ),
                      widths[6],
                      align: Alignment.centerRight,
                    ),
                    input(rows[r], rows[r].notes, rows[r].focus[5], widths[7]),
                    cell(statusCell(rows[r]), widths[8]),
                    if (editable)
                      cell(
                        IconButton(
                          tooltip: 'Hapus baris',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 18, color: context.colors.negative),
                          onPressed: () => onRemove(rows[r]),
                        ),
                        widths.last,
                        align: Alignment.center,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RabSelector extends StatelessWidget {
  final RabModel current;
  final List<RabModel> rabs;
  final ValueChanged<String> onSelected;

  const _RabSelector({
    required this.current,
    required this.rabs,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return GfCard(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: PopupMenuButton<String>(
        enabled: rabs.length > 1,
        onSelected: onSelected,
        color: context.colors.surface,
        itemBuilder: (_) => rabs
            .map((r) => PopupMenuItem<String>(
                  value: r.id,
                  child: Text(r.eventName,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: context.colors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    current.eventName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.billName.copyWith(
                        color: context.colors.textPrimary, fontSize: 14),
                  ),
                  Text(
                    formatGfDate(current.eventDate),
                    style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText, fontSize: 11),
                  ),
                ],
              ),
            ),
            GfStatusBadge(
              label: current.isFinalized ? 'FINAL' : 'DRAFT',
              tone: current.isFinalized ? GfTone.success : GfTone.warning,
            ),
            if (rabs.length > 1)
              Icon(Icons.keyboard_arrow_down_rounded,
                  color: context.colors.mutedText),
          ],
        ),
      ),
    );
  }
}

class _EditRequestCard extends StatelessWidget {
  final RabEditRequest request;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _EditRequestCard({
    required this.request,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return GfCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: context.colors.warning.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GfAvatar(initials: request.initials, size: 34),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(request.requesterName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.billName.copyWith(
                            color: context.colors.textPrimary, fontSize: 13)),
                    Text(formatGfDate(request.createdAt, withTime: true),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText, fontSize: 10.5)),
                  ],
                ),
              ),
              const GfStatusBadge(
                  label: 'PENDING_PERMISSION', tone: GfTone.warning),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            request.reason.isEmpty ? '-' : request.reason,
            style: AppTextStyles.footnote.copyWith(
                color: context.colors.textPrimary, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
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
                  label: 'Izinkan Edit',
                  height: 36,
                  loading: busy,
                  onPressed: onApprove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// BottomSheet "Minta Izin Edit RAB" (desain A11).
class _EditRequestSheet extends StatefulWidget {
  final String orgId;
  final RabModel rab;
  final String orgName;

  const _EditRequestSheet({
    required this.orgId,
    required this.rab,
    required this.orgName,
  });

  @override
  State<_EditRequestSheet> createState() => _EditRequestSheetState();
}

class _EditRequestSheetState extends State<_EditRequestSheet> {
  final _reasonCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || _reasonCtrl.text.trim().isEmpty) return;
    setState(() => _isSubmitting = true);
    final p = context.read<OrganizationProvider>();
    final ok = await p.requestRabEdit(
      orgId: widget.orgId,
      rabId: widget.rab.id,
      reason: _reasonCtrl.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      showGfSnack(context, p.error ?? 'Gagal mengirim permintaan.',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
              Row(
                children: [
                  Expanded(
                    child: Text('Minta Izin Edit RAB',
                        style: AppTextStyles.sheetTitle
                            .copyWith(color: context.colors.textPrimary)),
                  ),
                  Flexible(
                    child: GfStatusBadge(
                        label: widget.rab.eventName, tone: GfTone.success),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Permintaan akan dikirim ke Group Admin${widget.orgName.isNotEmpty ? ' ${widget.orgName}' : ''}.',
                style: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText, fontSize: 12),
              ),
              const GfFieldLabel('Alasan Kebutuhan Edit', required: true),
              GfTextField(
                controller: _reasonCtrl,
                hint:
                    'Contoh: Perlu memperbarui rincian harga satuan konsumsi peserta.',
                maxLines: 4,
                maxLength: 300,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.xs),
              const GfInfoBanner(
                text:
                    'Setelah disetujui Admin, kamu bisa mengedit RAB secara live bersama anggota lain sampai izin dicabut atau RAB difinalisasi.',
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    flex: 2,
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
                    flex: 3,
                    child: GfButton(
                      label: 'Kirim Permintaan Izin',
                      loading: _isSubmitting,
                      onPressed:
                          _reasonCtrl.text.trim().isEmpty ? null : _submit,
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
