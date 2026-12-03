import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/features/social/models/friend_models.dart';
import 'package:go_finance/features/social/providers/social_provider.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';

/// Halaman detail + kontribusi Tabungan Bersama.
class SharedSavingsDetailPage extends StatelessWidget {
  final SharedSavingModel saving;
  const SharedSavingsDetailPage({super.key, required this.saving});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern('id');
    final pct = (saving.progress * 100).toStringAsFixed(1);
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded,
              color: context.colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Tabungan Bersama',
            style: AppTextStyles.sectionTitle
                .copyWith(color: context.colors.textPrimary)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: context.colors.border),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusCard),
                border: Border.all(
                    color: context.colors.border,
                    width: AppSpacing.borderThin),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.colors.softSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.savings_rounded,
                          color: context.colors.primaryText, size: 22),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        saving.title,
                        style: AppTextStyles.pageTitle.copyWith(
                            color: context.colors.textPrimary,
                            fontSize: 18),
                      ),
                    ),
                    if (saving.isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: context.colors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('Selesai! 🎉',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12)),
                      ),
                  ]),
                  const SizedBox(height: AppSpacing.lg),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: saving.progress,
                      backgroundColor: context.colors.border,
                      color: context.colors.primary,
                      minHeight: 10,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Rp ${fmt.format(saving.currentAmount.round())}',
                        style: AppTextStyles.billAmount.copyWith(
                            color: context.colors.primaryText,
                            fontSize: 20),
                      ),
                      Text(
                        '$pct% dari Rp ${fmt.format(saving.targetAmount.round())}',
                        style: AppTextStyles.footnote
                            .copyWith(color: context.colors.mutedText),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Target: ${DateFormat('d MMM yyyy', 'id').format(saving.targetDate)}',
                      style: AppTextStyles.billMeta
                          .copyWith(color: context.colors.mutedText)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Anggota',
                style: AppTextStyles.sectionTitle
                    .copyWith(color: context.colors.textPrimary)),
            const SizedBox(height: AppSpacing.sm),
            ...saving.members.map((m) => _MemberTile(
                member: m,
                totalTarget: saving.targetAmount)),
            if (!saving.isCompleted) ...[
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: AppSpacing.buttonHeight,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                            AppSpacing.radiusMd)),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Setor Kontribusi',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => _showContributeSheet(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showContributeSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ContributeSheet(saving: saving),
    );
  }
}

class _MemberTile extends StatelessWidget {
  final SharedSavingMember member;
  final double totalTarget;
  const _MemberTile({required this.member, required this.totalTarget});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern('id');
    final pct = totalTarget > 0
        ? (member.contributedAmount / totalTarget * 100)
            .toStringAsFixed(1)
        : '0';
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(
            color: context.colors.border, width: AppSpacing.borderThin),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: context.colors.brandBg,
                shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(
              member.name.isNotEmpty
                  ? member.name[0].toUpperCase()
                  : '?',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: context.colors.primaryText),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name,
                    style: AppTextStyles.billName
                        .copyWith(color: context.colors.textPrimary)),
                Text('Rp ${fmt.format(member.contributedAmount.round())}  •  $pct%',
                    style: AppTextStyles.footnote
                        .copyWith(color: context.colors.mutedText)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContributeSheet extends StatefulWidget {
  final SharedSavingModel saving;
  const _ContributeSheet({required this.saving});

  @override
  State<_ContributeSheet> createState() => _ContributeSheetState();
}

class _ContributeSheetState extends State<_ContributeSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _contribute() async {
    final amount = double.tryParse(
        _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Nominal harus lebih dari Rp 0');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      TransactionProvider? txProvider;
      try {
        txProvider = context.read<TransactionProvider>();
      } catch (_) {
        txProvider = null;
      }
      await context.read<SocialProvider>().contributeToSharedSaving(
        savingId: widget.saving.id,
        amount: amount,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        txProvider: txProvider,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining =
        widget.saving.targetAmount - widget.saving.currentAmount;
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppSpacing.radiusSheet)),
        ),
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Setor Kontribusi',
                style: AppTextStyles.pageTitle.copyWith(
                    color: context.colors.textPrimary, fontSize: 18)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Sisa target: Rp ${NumberFormat.decimalPattern('id').format(remaining.round())}',
              style: AppTextStyles.footnote
                  .copyWith(color: context.colors.mutedText),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              style: AppTextStyles.inputText
                  .copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Nominal (Rp)',
                labelStyle: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
                prefixText: 'Rp ',
                filled: true,
                fillColor: context.colors.canvas,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _noteCtrl,
              style: AppTextStyles.inputText
                  .copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Catatan (opsional)',
                labelStyle: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
                filled: true,
                fillColor: context.colors.canvas,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!,
                  style: AppTextStyles.footnote
                      .copyWith(color: context.colors.negative)),
            ],
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              height: AppSpacing.buttonHeight,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd)),
                ),
                onPressed: _loading ? null : _contribute,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Setor',
                        style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

/// Halaman buat Tabungan Bersama baru.
class CreateSharedSavingPage extends StatefulWidget {
  final AppUserProfile friend;
  const CreateSharedSavingPage({super.key, required this.friend});

  @override
  State<CreateSharedSavingPage> createState() =>
      _CreateSharedSavingPageState();
}

class _CreateSharedSavingPageState
    extends State<CreateSharedSavingPage> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  DateTime? _targetDate;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  Future<void> _create() async {
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(
        _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (title.isEmpty) {
      setState(() => _error = 'Nama tabungan wajib diisi');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Target nominal harus > 0');
      return;
    }
    if (_targetDate == null) {
      setState(() => _error = 'Pilih tanggal target');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await context.read<SocialProvider>().createSharedSaving(
        title: title,
        targetAmount: amount,
        targetDate: _targetDate!,
        friendUserId: widget.friend.id,
      );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Tabungan Bersama "${title}" berhasil dibuat!'),
          backgroundColor: context.colors.primary,
        ));
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded,
              color: context.colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Tabungan Bersama',
            style: AppTextStyles.sectionTitle
                .copyWith(color: context.colors.textPrimary)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: context.colors.border),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.colors.softSurface,
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(children: [
                Icon(Icons.people_rounded,
                    color: context.colors.primaryText, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Bersama ${widget.friend.name}',
                  style: AppTextStyles.footnote.copyWith(
                      color: context.colors.primaryText,
                      fontWeight: FontWeight.w600),
                ),
              ]),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _titleCtrl,
              style: AppTextStyles.inputText
                  .copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Nama Tabungan',
                hintText: 'Mis. Liburan Bali, Laptop Baru…',
                labelStyle: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
                filled: true,
                fillColor: context.colors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              style: AppTextStyles.inputText
                  .copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Target Nominal',
                prefixText: 'Rp ',
                labelStyle: AppTextStyles.footnote
                    .copyWith(color: context.colors.mutedText),
                filled: true,
                fillColor: context.colors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  borderSide: BorderSide(color: context.colors.border),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                width: double.infinity,
                height: AppSpacing.inputHeight,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                      color: context.colors.border,
                      width: AppSpacing.borderThin),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_rounded,
                        color: context.colors.mutedText, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      _targetDate != null
                          ? DateFormat('d MMMM yyyy', 'id')
                              .format(_targetDate!)
                          : 'Pilih Tanggal Target',
                      style: AppTextStyles.inputText.copyWith(
                          color: _targetDate != null
                              ? context.colors.textPrimary
                              : context.colors.mutedText),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!,
                  style: AppTextStyles.footnote
                      .copyWith(color: context.colors.negative)),
            ],
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              height: AppSpacing.buttonHeight,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd)),
                ),
                onPressed: _loading ? null : _create,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Buat Tabungan Bersama',
                        style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
