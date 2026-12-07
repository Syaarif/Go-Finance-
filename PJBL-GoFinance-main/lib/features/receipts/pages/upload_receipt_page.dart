import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';
import 'package:go_finance/core/widgets/bottom_nav_bar.dart';
import 'package:go_finance/features/receipts/pages/analysis_progress_page.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

class UploadReceiptPage extends StatefulWidget {
  final NavTab currentIndex;
  final bool autoLaunchCamera;

  const UploadReceiptPage({
    super.key,
    this.currentIndex = NavTab.home,
    this.autoLaunchCamera = false,
  });

  @override
  State<UploadReceiptPage> createState() => _UploadReceiptPageState();
}

class _UploadReceiptPageState extends State<UploadReceiptPage> {
  final _picker = ImagePicker();
  bool _isTakingPhoto = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoLaunchCamera) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _takePhotoAndScan();
        }
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: AppTextStyles.primaryButton),
        backgroundColor: context.colors.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
    );
  }

  Future<void> _takePhotoAndScan() async {
    if (_isTakingPhoto) return;
    setState(() => _isTakingPhoto = true);

    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1800,
        maxHeight: 2400,
        imageQuality: 88,
      );

      if (!mounted) return;
      if (photo == null) {
        setState(() => _isTakingPhoto = false);
        return;
      }

      final file = File(photo.path);
      final size = await file.length();

      if (!mounted) return;
      if (size > 10 * 1024 * 1024) {
        _showMessage(AppLocalizations.of(context)!.maxFileSize);
        try {
          await file.delete();
        } catch (_) {}
        setState(() => _isTakingPhoto = false);
        return;
      }

      setState(() => _isTakingPhoto = false);

      // Langsung scan otomatis setelah foto diambil
      HapticFeedback.mediumImpact();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AnalysisProgressPage(
            photoPath: file.path,
            currentIndex: widget.currentIndex,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage(AppLocalizations.of(context)!.cameraUnavailable);
      setState(() => _isTakingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 20, 8),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('btn_back_upload_receipt'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: l10n.back,
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                  Text(
                    l10n.receiptAnalysisTitle,
                    style: AppTextStyles.pageTitle.copyWith(
                      color: context.colors.deepGreen,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.captureReceiptTitle,
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: context.colors.deepGreen,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Foto struk lewat kamera, lalu AI otomatis membaca dan menguraikan datanya.',
                      style: AppTextStyles.footnote.copyWith(
                        color: context.colors.mutedText,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _CameraCaptureZone(
                      isTakingPhoto: _isTakingPhoto,
                      onCapture: () {
                        HapticFeedback.lightImpact();
                        _takePhotoAndScan();
                      },
                    ),
                    const SizedBox(height: 18),
                    const _PhotoTip(),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        l10n.photoNotSavedNotice,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.footnote.copyWith(
                          color: context.colors.mutedText,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomNav(currentIndex: widget.currentIndex),
    );
  }
}

class _CameraCaptureZone extends StatelessWidget {
  final bool isTakingPhoto;
  final VoidCallback onCapture;

  const _CameraCaptureZone({
    required this.isTakingPhoto,
    required this.onCapture,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CustomPaint(
      painter: _DashedBorderPainter(color: context.colors.brandBg),
      child: Material(
        color: context.colors.softSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        child: InkWell(
          key: const Key('btn_open_camera_scan'),
          onTap: isTakingPhoto ? null : onCapture,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 220,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: context.colors.billHighlight,
                    shape: BoxShape.circle,
                  ),
                  child: isTakingPhoto
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.colors.primaryText,
                          ),
                        )
                      : Icon(
                          Icons.camera_alt_rounded,
                          size: 34,
                          color: context.colors.primaryText,
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  isTakingPhoto ? l10n.openingCamera : l10n.tapToOpenCamera,
                  style: AppTextStyles.fieldLabel.copyWith(
                    color: context.colors.deepGreen,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Habis foto langsung scan otomatis',
                  style: AppTextStyles.footnote.copyWith(
                    color: context.colors.mutedText,
                    fontSize: 11,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoTip extends StatelessWidget {
  const _PhotoTip();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: colors.softSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 19,
            height: 19,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.billHighlight,
              shape: BoxShape.circle,
            ),
            child: Text(
              '!',
              style: TextStyle(
                color: colors.primaryText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.receiptPhotoTipTitle,
                  style: AppTextStyles.fieldLabel.copyWith(
                    color: colors.deepGreen,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.receiptPhotoTipBody,
                  style: AppTextStyles.footnote.copyWith(
                    color: colors.mutedText,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;

  const _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppSpacing.radiusCard),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + 7).clamp(0.0, metric.length).toDouble();
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + 5;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color;
}
