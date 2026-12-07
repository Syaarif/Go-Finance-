import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/features/receipts/models/receipt_analysis_model.dart';
import 'package:go_finance/features/receipts/services/receipt_analysis_service.dart';
import 'package:go_finance/features/receipts/widgets/receipt_result_dialog.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

class AnalysisProgressPage extends StatefulWidget {
  final String photoPath;
  final NavTab currentIndex;
  final ReceiptAnalysisService? analysisService;

  const AnalysisProgressPage({
    super.key,
    required this.photoPath,
    this.currentIndex = NavTab.home,
    this.analysisService,
  });

  @override
  State<AnalysisProgressPage> createState() => _AnalysisProgressPageState();
}

class _AnalysisProgressPageState extends State<AnalysisProgressPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  late final ReceiptAnalysisService _service;
  ReceiptAnalysisModel? _result;
  String? _error;
  bool _popupShown = false;

  @override
  void initState() {
    super.initState();
    _service = widget.analysisService ?? ReceiptAnalysisService();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _progressController.forward();
    _analyze();
  }

  Future<void> _analyze() async {
    try {
      final result = await _service.analyze(
        filePath: widget.photoPath,
      );
      if (!mounted) return;

      _deletePhoto();
      setState(() => _result = result);

      await _progressController.animateTo(
        1,
        duration: const Duration(milliseconds: 250),
      );
      if (!mounted) return;

      // Pastikan pop-up langsung muncul setelah frame selesai dirender
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_popupShown) {
          _showResultPopup(result);
        }
      });
    } on ReceiptAnalysisException catch (error) {
      _deletePhoto();
      if (!mounted) return;
      _progressController.stop();
      setState(() => _error = error.message);
    } catch (_) {
      _deletePhoto();
      if (!mounted) return;
      _progressController.stop();
      setState(() => _error = 'Gagal memindai struk dengan Gemini AI.');
    }
  }

  void _deletePhoto() {
    try {
      final file = File(widget.photoPath);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  Future<void> _showResultPopup(ReceiptAnalysisModel result) async {
    if (!mounted || _popupShown) return;
    _popupShown = true;
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReceiptResultDialog(result: result),
    );
    _popupShown = false;
    // Jika user memilih "Tidak", kembali ke halaman kamera
    if (added == false && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _deletePhoto();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(33, 22, 33, 20),
          child: AnimatedBuilder(
            animation: _progressController,
            builder: (context, _) {
              final progress = (_progressController.value * 100).floor();
              final isComplete = _progressController.isCompleted;

              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          Image.asset(
                            'assets/images/piggy_icon.png',
                            width: 40,
                            height: 40,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error != null
                                ? 'Pemindaian gagal'
                                : (isComplete
                                    ? l10n.analysisComplete
                                    : l10n.processingReceipt),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.sectionTitle.copyWith(
                              color: _error != null
                                  ? context.colors.negative
                                  : context.colors.deepGreen,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _error != null
                                ? 'Silakan kembali dan foto ulang struk dengan jelas.'
                                : (isComplete
                                    ? 'Menampilkan hasil scan...'
                                    : 'Membaca total Rupiah struk...'),
                            textAlign: TextAlign.center,
                            style: AppTextStyles.footnote.copyWith(
                              color: context.colors.mutedText,
                              fontSize: 9,
                            ),
                          ),
                          const SizedBox(height: 36),
                          SizedBox(
                            width: 118,
                            height: 118,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    key: const Key('analysis_circular_progress'),
                                    value: progress / 100,
                                    strokeWidth: 9,
                                    backgroundColor:
                                        context.colors.softSurface,
                                    color: context.colors.primary,
                                  ),
                                ),
                                Text(
                                  '$progress%',
                                  key: const Key('analysis_progress_value'),
                                  style: AppTextStyles.pageTitle.copyWith(
                                    color: context.colors.primaryText,
                                    fontSize: 17,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 28),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              key: const Key('analysis_linear_progress'),
                              value: progress / 100,
                              minHeight: 8,
                              backgroundColor: context.colors.softSurface,
                              color: context.colors.primary,
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: AppTextStyles.footnote.copyWith(
                                color: context.colors.negative,
                                fontSize: 10,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          _AnalysisStep(
                            label: l10n.uploadingPhoto,
                            isComplete: progress >= 30,
                            isActive: progress < 30,
                          ),
                          const SizedBox(height: 10),
                          _AnalysisStep(
                            label: l10n.readingMerchantDate,
                            isComplete: progress >= 65,
                            isActive: progress >= 30 && progress < 65,
                          ),
                          const SizedBox(height: 10),
                          _AnalysisStep(
                            label: l10n.calculatingItems,
                            isComplete: isComplete,
                            isActive: progress >= 65 && !isComplete,
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_error != null)
                    SizedBox(
                      width: double.infinity,
                      height: 38,
                      child: OutlinedButton(
                        key: const Key('btn_analysis_progress_bottom'),
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: context.colors.surface,
                          foregroundColor: context.colors.primaryText,
                          side: BorderSide(color: context.colors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText,
                            fontSize: 9,
                          ),
                        ),
                        child: Text(l10n.backToUpload),
                      ),
                    )
                  else if (_result != null)
                    SizedBox(
                      width: double.infinity,
                      height: 40,
                      child: ElevatedButton(
                        key: const Key('btn_show_scan_popup'),
                        onPressed: () => _showResultPopup(_result!),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.colors.primary,
                          foregroundColor:
                              Theme.of(context).colorScheme.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: AppTextStyles.primaryButton.copyWith(
                            fontSize: 12,
                          ),
                        ),
                        child: const Text('Lihat Hasil Scan'),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 38,
                      child: OutlinedButton(
                        key: const Key('btn_analysis_progress_bottom'),
                        onPressed: null,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: context.colors.surface,
                          disabledForegroundColor: context.colors.mutedText,
                          side: BorderSide(color: context.colors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: AppTextStyles.footnote.copyWith(
                            color: context.colors.mutedText,
                            fontSize: 9,
                          ),
                        ),
                        child: Text(l10n.doNotCloseApp),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(currentIndex: widget.currentIndex),
    );
  }
}

class _AnalysisStep extends StatelessWidget {
  final String label;
  final bool isComplete;
  final bool isActive;

  const _AnalysisStep({
    required this.label,
    required this.isComplete,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.footnote.copyWith(
      color: isActive ? context.colors.deepGreen : context.colors.secondary,
      fontSize: 9,
      fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
    );

    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        if (isComplete)
          Icon(Icons.check_rounded, color: context.colors.primaryText, size: 15)
        else if (isActive)
          Text(
            '...',
            style: AppTextStyles.billMeta.copyWith(
              color: context.colors.primaryText,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}
