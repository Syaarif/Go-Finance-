import 'package:flutter/material.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';

/// Layar penuh untuk memperbesar (pinch-to-zoom) foto bukti dari `proof_url`
/// (URL S3 yang sudah ditandatangani oleh backend).
class FullScreenProofViewer extends StatelessWidget {
  final String imageUrl;
  final String title;

  const FullScreenProofViewer({
    super.key,
    required this.imageUrl,
    this.title = 'Bukti',
  });

  static Future<void> show(
    BuildContext context, {
    required String? url,
    String title = 'Bukti',
  }) async {
    if (url == null || url.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Bukti foto tidak tersedia.'),
        backgroundColor: context.colors.negative,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FullScreenProofViewer(imageUrl: url, title: title),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.sheetTitle.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 5,
          child: Center(
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const CircularProgressIndicator(color: Colors.white);
              },
              errorBuilder: (context, error, stack) => Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.broken_image_outlined,
                        color: Colors.white54, size: 48),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Gagal memuat gambar. Tautan bukti mungkin sudah kedaluwarsa, muat ulang halaman sebelumnya.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.footnote
                          .copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu kecil "Bukti" berisi thumbnail + nama file, tap untuk memperbesar.
class ProofThumbnailTile extends StatelessWidget {
  final String? url;
  final String label;
  final String fileName;
  final String actionLabel;

  const ProofThumbnailTile({
    super.key,
    required this.url,
    this.label = 'Bukti',
    this.fileName = '',
    this.actionLabel = 'Lihat Bukti',
  });

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.trim().isNotEmpty;
    final name = fileName.isNotEmpty
        ? fileName
        : hasUrl
            ? (Uri.tryParse(url!)?.pathSegments.lastOrNull ?? 'bukti.jpg')
            : 'Tidak ada lampiran';
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: hasUrl
          ? () => FullScreenProofViewer.show(context, url: url, title: label)
          : null,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.canvas,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: context.colors.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: SizedBox(
                width: 48,
                height: 48,
                child: hasUrl
                    ? Image.network(
                        url!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholder(context),
                      )
                    : _placeholder(context),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                Uri.decodeComponent(name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.billName.copyWith(
                  color: context.colors.textPrimary,
                  fontSize: 13,
                ),
              ),
            ),
            if (hasUrl) ...[
              const SizedBox(width: AppSpacing.sm),
              Text(
                actionLabel,
                style: AppTextStyles.footnote.copyWith(
                  color: context.colors.primaryText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) => Container(
        color: context.colors.softSurface,
        child: Icon(Icons.receipt_long_outlined,
            color: context.colors.primaryText, size: 22),
      );
}
