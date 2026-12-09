import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';

/// Fungsi upload yang dapat diganti (mis. pada pengujian).
typedef ProofUploader = Future<String> Function(
    Uint8List bytes, String folder, String contentType);

/// Widget reusable untuk memilih foto bukti dari Kamera/Galeri, menampilkan
/// pratinjau, lalu mengunggahnya ke S3 via presigned URL.
///
/// [onChanged] dipanggil dengan `s3_key` setelah upload sukses, atau `null`
/// ketika bukti dihapus / upload gagal.
class ProofImagePicker extends StatefulWidget {
  final String folder;
  final String title;
  final String subtitle;
  final ValueChanged<String?> onChanged;
  final ValueChanged<bool>? onUploadingChanged;
  final ProofUploader? uploader;
  final int maxBytes;

  const ProofImagePicker({
    super.key,
    required this.folder,
    required this.onChanged,
    this.title = 'Ketuk untuk Unggah Bukti',
    this.subtitle = 'Format JPG atau PNG, maks. 5MB',
    this.onUploadingChanged,
    this.uploader,
    this.maxBytes = 5 * 1024 * 1024,
  });

  @override
  State<ProofImagePicker> createState() => _ProofImagePickerState();
}

class _ProofImagePickerState extends State<ProofImagePicker> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _bytes;
  String _fileName = '';
  bool _uploading = false;
  String? _error;
  String? _s3Key;

  Future<void> _chooseSource() async {
    if (_uploading) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusSheet)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: ctx.colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Icon(Icons.photo_camera_outlined,
                    color: ctx.colors.primaryText),
                title: Text('Ambil dari Kamera',
                    style: AppTextStyles.billName
                        .copyWith(color: ctx.colors.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: Icon(Icons.photo_library_outlined,
                    color: ctx.colors.primaryText),
                title: Text('Pilih dari Galeri',
                    style: AppTextStyles.billName
                        .copyWith(color: ctx.colors.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    await _pick(source);
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1800,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > widget.maxBytes) {
        setState(() => _error =
            'Ukuran file melebihi ${(widget.maxBytes / (1024 * 1024)).round()}MB.');
        return;
      }
      final lower = file.name.toLowerCase();
      final contentType = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
      setState(() {
        _bytes = bytes;
        _fileName = file.name;
        _error = null;
      });
      await _upload(bytes, contentType);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal membuka gambar: $e');
    }
  }

  Future<void> _upload(Uint8List bytes, String contentType) async {
    setState(() {
      _uploading = true;
      _s3Key = null;
    });
    widget.onUploadingChanged?.call(true);
    widget.onChanged(null);
    try {
      final uploader = widget.uploader ??
          (b, f, c) => AwsApiService.instance
              .uploadProofImage(bytes: b, folder: f, contentType: c);
      final key = await uploader(bytes, widget.folder, contentType);
      if (!mounted) return;
      setState(() => _s3Key = key);
      widget.onChanged(key);
    } catch (e) {
      if (!mounted) return;
      setState(() =>
          _error = e.toString().replaceFirst('Exception: ', 'Upload gagal: '));
      widget.onChanged(null);
    } finally {
      if (mounted) setState(() => _uploading = false);
      widget.onUploadingChanged?.call(false);
    }
  }

  void _clear() {
    setState(() {
      _bytes = null;
      _fileName = '';
      _s3Key = null;
      _error = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_bytes == null) _buildEmpty(context) else _buildPreview(context),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 14, color: context.colors.negative),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote
                      .copyWith(color: context.colors.negative, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return InkWell(
      onTap: _chooseSource,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: CustomPaint(
        painter: _DashedBorderPainter(color: context.colors.primary),
        child: Container(
          padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.xl, horizontal: AppSpacing.lg),
          decoration: BoxDecoration(
            color: context.colors.softSurface.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: context.colors.border),
                ),
                child: Icon(Icons.file_upload_outlined,
                    color: context.colors.primaryText, size: 20),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: AppTextStyles.billName.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.subtitle,
                textAlign: TextAlign.center,
                style: AppTextStyles.footnote.copyWith(
                  color: context.colors.mutedText,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final done = _s3Key != null && !_uploading;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: done
              ? context.colors.primary.withValues(alpha: 0.5)
              : context.colors.border,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            child: Stack(
              children: [
                Image.memory(_bytes!,
                    width: 64, height: 64, fit: BoxFit.cover),
                if (_uploading)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black38,
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fileName.isEmpty ? 'bukti.jpg' : _fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.billName.copyWith(
                    color: context.colors.textPrimary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _uploading
                      ? 'Mengunggah ke server…'
                      : done
                          ? 'Terunggah • siap dikirim'
                          : 'Belum terunggah',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.footnote.copyWith(
                    color: done
                        ? context.colors.primaryText
                        : context.colors.mutedText,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (!_uploading && !done)
            IconButton(
              tooltip: 'Coba lagi',
              icon: Icon(Icons.refresh_rounded,
                  color: context.colors.primaryText, size: 20),
              onPressed: _chooseSource,
            ),
          IconButton(
            tooltip: 'Hapus bukti',
            icon: Icon(Icons.close_rounded,
                color: context.colors.mutedText, size: 20),
            onPressed: _uploading ? null : _clear,
          ),
        ],
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(AppSpacing.radiusMd),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
