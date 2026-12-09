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

/// Controller satu baris tabel RAB.
class _RowCtrl {
  final TextEditingController name;
  final TextEditingController category;
  final TextEditingController qty;
  final TextEditingController unit;
  final TextEditingController price;
  final TextEditingController notes;

  _RowCtrl(RabItem item)
      : name = TextEditingController(text: item.itemName),
        category = TextEditingController(text: item.category),
        qty = TextEditingController(
            text: item.qty == item.qty.roundToDouble()
                ? item.qty.toInt().toString()
                : item.qty.toString()),
        unit = TextEditingController(text: item.unit),
        price = TextEditingController(
            text: item.unitPrice > 0
                ? formatRupiah(item.unitPrice).replaceFirst('Rp ', '')
                : ''),
        notes = TextEditingController(text: item.notes);

  RabItem toItem() => RabItem(
        itemName: name.text.trim(),
        category: category.text.trim(),
        qty: double.tryParse(qty.text.replaceAll(',', '.')) ?? 0,
        unit: unit.text.trim().isEmpty ? 'pcs' : unit.text.trim(),
        unitPrice: parseRupiah(price.text),
        notes: notes.text.trim(),
      );

  void dispose() {
    for (final c in [name, category, qty, unit, price, notes]) {
      c.dispose();
    }
  }
}

/// Editor RAB Kegiatan ala spreadsheet (desain A10) dengan mekanisme
/// kunci izin edit: Member wajib minta izin ke Group Admin (desain A11).
class RabEditorPage extends StatefulWidget {
  final String orgId;
  final String rabId;

  const RabEditorPage({super.key, required this.orgId, required this.rabId});

  @override
  State<RabEditorPage> createState() => _RabEditorPageState();
}

class _RabEditorPageState extends State<RabEditorPage> {
  late String _rabId;
  final List<_RowCtrl> _rows = [];
  bool _loading = true;
  bool _dirty = false;
  bool _finalize = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _rabId = widget.rabId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final p = context.read<OrganizationProvider>();
    final futures = <Future<void>>[
      if (p.rabsOf(widget.orgId).isEmpty) p.loadRabs(widget.orgId),
      if (p.detailOf(widget.orgId) == null) p.loadDetail(widget.orgId),
    ];
    final detail = await p.loadRabDetail(orgId: widget.orgId, rabId: _rabId);
    await Future.wait(futures);
    if (!mounted) return;
    _resetRows(detail?.items ?? const []);
    setState(() {
      _loading = false;
      _finalize = detail?.rab.isFinalized ?? false;
    });
  }

  void _resetRows(List<RabItem> items) {
    for (final r in _rows) {
      r.dispose();
    }
    _rows
      ..clear()
      ..addAll(items.map(_RowCtrl.new));
    _dirty = false;
  }

  void _addRow() {
    setState(() {
      _rows.add(_RowCtrl(const RabItem(itemName: '', unit: 'pcs')));
      _dirty = true;
    });
  }

  void _removeRow(int i) {
    setState(() {
      _rows.removeAt(i).dispose();
      _dirty = true;
    });
  }

  Future<void> _save(RabDetail d) async {
    if (_isSaving) return;
    final items = _rows.map((r) => r.toItem()).toList();
    if (items.any((i) => i.itemName.isEmpty && (i.unitPrice > 0))) {
      showGfSnack(context, 'Nama item wajib diisi untuk setiap baris berharga.',
          error: true);
      return;
    }
    if (!d.isGroupAdmin) {
      final ok = await showGfConfirmDialog(
        context,
        title: 'Simpan Perubahan RAB?',
        message:
            'Izin edit kamu berlaku 1x simpan. Setelah disimpan, RAB akan terkunci kembali.',
        confirmLabel: 'Simpan',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _isSaving = true);
    final p = context.read<OrganizationProvider>();
    final ok = await p.saveRabItems(
      orgId: widget.orgId,
      rabId: _rabId,
      items: items,
      finalize: d.isGroupAdmin && _finalize,
    );
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (ok) {
      _resetRows(p.rabDetailOf(_rabId)?.items ?? items);
      setState(() {});
      showGfSnack(context, 'RAB berhasil disimpan.');
    } else {
      showGfSnack(context, p.error ?? 'Gagal menyimpan RAB.', error: true);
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
        orgName:
            context.read<OrganizationProvider>().detailOf(widget.orgId)?.organization.name ??
                '',
      ),
    );
    if (ok == true && mounted) {
      showGfSnack(context, 'Permintaan izin edit dikirim ke Admin Grup.');
    }
  }

  Future<void> _respondEdit(RabEditRequest r, bool approve) async {
    final p = context.read<OrganizationProvider>();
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
              ? '${r.requesterName} diizinkan mengedit RAB (1x simpan).'
              : 'Permintaan izin ditolak.')
          : (p.error ?? 'Gagal memproses izin.'),
      error: !ok,
    );
  }

  Future<void> _switchRab(String id) async {
    if (id == _rabId) return;
    if (_dirty) {
      final discard = await showGfConfirmDialog(
        context,
        title: 'Buang perubahan?',
        message: 'Perubahan yang belum disimpan akan hilang.',
        confirmLabel: 'Buang',
        danger: true,
      );
      if (!discard) return;
    }
    setState(() => _rabId = id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<OrganizationProvider>();
    final d = p.rabDetailOf(_rabId);
    final rabs = p.rabsOf(widget.orgId);
    final balance = p.detailOf(widget.orgId)?.organization.treasuryBalance ?? 0;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showGfConfirmDialog(
          context,
          title: 'Keluar tanpa menyimpan?',
          message: 'Perubahan RAB yang belum disimpan akan hilang.',
          confirmLabel: 'Keluar',
          danger: true,
        );
        if (discard && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: context.colors.canvas,
        appBar: gfAppBar(
          context,
          title: 'RAB Kegiatan',
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              icon: Icon(Icons.refresh_rounded,
                  color: context.colors.primaryText),
              onPressed: _isSaving ? null : _load,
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
        bottomNavigationBar: d != null &&
                OrgPermissions.canEditRab(d.myRole, canEditNow: d.canEditNow)
            ? GfBottomBar(
                child: GfButton(
                  label: 'Simpan Perubahan RAB',
                  icon: Icons.save_outlined,
                  loading: _isSaving,
                  onPressed: () => _save(d),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildBody(BuildContext context, OrganizationProvider p, RabDetail d,
      List<RabModel> rabs, double balance) {
    final editable = OrgPermissions.canEditRab(d.myRole, canEditNow: d.canEditNow);
    final liveTotal = RabItem.totalOf(_rows.map((r) => r.toItem()));
    final remaining = balance - liveTotal;

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
          AppSpacing.sm, AppSpacing.pageHorizontal, AppSpacing.xxl),
      children: [
        _RabSelector(
          current: d.rab,
          rabs: rabs,
          onSelected: _switchRab,
        ),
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
        if (d.isGroupAdmin && d.pendingEditRequests.isNotEmpty) ...[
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
          const SizedBox(height: AppSpacing.xs),
        ],
        if (!editable)
          GfInfoBanner(
            tone: GfTone.warning,
            icon: Icons.lock_outline_rounded,
            text: d.hasPendingEditRequest
                ? 'RAB terkunci. Permintaan izin edit kamu sedang ditinjau Admin Grup.'
                : 'RAB sedang dikunci oleh Group Admin. Minta izin untuk mengedit.',
            action: d.hasPendingEditRequest
                ? const GfStatusBadge(
                    label: 'Menunggu Persetujuan Admin',
                    tone: GfTone.warning,
                  )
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
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm)),
                      ),
                      child: const Text('Minta Izin Edit ke Admin',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
          )
        else if (!d.isGroupAdmin)
          const GfInfoBanner(
            icon: Icons.lock_open_rounded,
            text:
                'Izin edit aktif. Izin berlaku 1x simpan dan RAB akan terkunci otomatis setelah disimpan.',
          ),
        const SizedBox(height: AppSpacing.md),
        _RabTable(
          rows: _rows,
          editable: editable,
          onChanged: () => setState(() => _dirty = true),
          onRemove: _removeRow,
        ),
        if (editable) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              TextButton.icon(
                onPressed: _addRow,
                icon: Icon(Icons.add_rounded,
                    size: 18, color: context.colors.primaryText),
                label: Text('Tambah Baris',
                    style: TextStyle(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w700)),
              ),
              const Spacer(),
              if (_dirty)
                const GfStatusBadge(
                    label: 'Belum disimpan', tone: GfTone.warning),
            ],
          ),
          if (OrgPermissions.canFinalizeRab(d.myRole))
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _finalize,
              activeColor: context.colors.primary,
              onChanged: (v) => setState(() {
                _finalize = v ?? false;
                _dirty = true;
              }),
              title: Text('Finalisasi RAB (status FINAL)',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.textPrimary, fontSize: 13)),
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
      ],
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

class _RabTable extends StatelessWidget {
  final List<_RowCtrl> rows;
  final bool editable;
  final VoidCallback onChanged;
  final ValueChanged<int> onRemove;

  const _RabTable({
    required this.rows,
    required this.editable,
    required this.onChanged,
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
  ];
  static const _widths = <double>[40, 160, 120, 60, 76, 120, 120, 150];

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

    Widget cell(Widget child, double w, {Alignment align = Alignment.centerLeft}) =>
        Container(
          width: w,
          constraints: const BoxConstraints(minHeight: 44),
          alignment: align,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: child,
        );

    Widget input(TextEditingController c, double w,
        {bool number = false, bool money = false, TextAlign align = TextAlign.left}) {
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
      return cell(
        TextField(
          controller: c,
          onChanged: (_) => onChanged(),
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
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: context.colors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: context.colors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: context.colors.primary),
            ),
          ),
        ),
        w,
      );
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
              Container(
                decoration: BoxDecoration(
                  border: Border(
                      top: BorderSide(color: context.colors.border, width: 0.8)),
                ),
                child: Row(
                  children: [
                    cell(Text('${r + 1}', style: cellStyle), widths[0]),
                    input(rows[r].name, widths[1]),
                    input(rows[r].category, widths[2]),
                    input(rows[r].qty, widths[3],
                        number: true, align: TextAlign.right),
                    input(rows[r].unit, widths[4]),
                    input(rows[r].price, widths[5],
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
                    input(rows[r].notes, widths[7]),
                    if (editable)
                      cell(
                        IconButton(
                          tooltip: 'Hapus baris',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 18, color: context.colors.negative),
                          onPressed: () => onRemove(r),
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
                    'Status akan menjadi PENDING_PERMISSION hingga disetujui Admin.',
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
