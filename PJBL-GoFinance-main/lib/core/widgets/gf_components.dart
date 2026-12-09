import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/theme/app_spacing.dart';
import 'package:go_finance/core/theme/app_text_styles.dart';

/// Komponen UI bersama untuk fitur Organisasi & Governance (desain hijau Go Finance).

final NumberFormat _rupiahFmt = NumberFormat.decimalPattern('id');

String formatRupiah(num amount, {bool signed = false, bool positive = true}) {
  final text = 'Rp ${_rupiahFmt.format(amount.abs().round())}';
  if (!signed) return amount < 0 ? '-$text' : text;
  return positive ? '+$text' : '-$text';
}

double parseRupiah(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  return double.tryParse(digits) ?? 0;
}

String formatGfDate(DateTime? d, {bool withTime = false}) {
  if (d == null) return '-';
  final local = d.toLocal();
  return withTime
      ? '${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(local)} WIB'
      : DateFormat('d MMM yyyy', 'id_ID').format(local);
}

/// Formatter ribuan untuk input nominal Rupiah (5000000 -> 5.000.000).
class RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final trimmed = digits.length > 13 ? digits.substring(0, 13) : digits;
    final formatted = _rupiahFmt.format(int.parse(trimmed));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

enum GfTone { success, warning, danger, info, neutral }

extension _GfToneColor on GfTone {
  Color fg(BuildContext context) => switch (this) {
        GfTone.success => context.colors.primaryText,
        GfTone.warning => context.colors.warningText,
        GfTone.danger => context.colors.negative,
        GfTone.info => context.colors.info,
        GfTone.neutral => context.colors.mutedText,
      };
  Color bg(BuildContext context) => switch (this) {
        GfTone.success => context.colors.softSurface,
        GfTone.warning => context.colors.warning.withValues(alpha: 0.16),
        GfTone.danger => context.colors.negative.withValues(alpha: 0.12),
        GfTone.info => context.colors.info.withValues(alpha: 0.12),
        GfTone.neutral => context.colors.disabledSurface,
      };
}

void showGfSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? context.colors.negative : context.colors.primary,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ));
}

/// AppBar seragam: tombol kembali, judul tebal & badge status opsional.
PreferredSizeWidget gfAppBar(
  BuildContext context, {
  required String title,
  Widget? badge,
  List<Widget>? actions,
  bool showBack = true,
}) {
  return AppBar(
    backgroundColor: context.colors.canvas,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    automaticallyImplyLeading: false,
    titleSpacing: showBack ? 0 : AppSpacing.pageHorizontal,
    leading: showBack
        ? IconButton(
            tooltip: 'Kembali',
            icon: Icon(Icons.chevron_left_rounded,
                color: context.colors.textPrimary, size: 30),
            onPressed: () => Navigator.of(context).maybePop(),
          )
        : null,
    title: Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.pageTitle.copyWith(
              color: context.colors.textPrimary,
              fontSize: 22,
            ),
          ),
        ),
        if (badge != null) ...[const SizedBox(width: AppSpacing.sm), badge],
      ],
    ),
    actions: [...?actions, const SizedBox(width: AppSpacing.sm)],
  );
}

class GfCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  const GfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppSpacing.radiusCard);
    return Material(
      color: color ?? context.colors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: borderColor ?? context.colors.border,
              width: AppSpacing.borderThin,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GfStatusBadge extends StatelessWidget {
  final String label;
  final GfTone tone;
  final bool dense;

  const GfStatusBadge({
    super.key,
    required this.label,
    this.tone = GfTone.neutral,
    this.dense = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: tone.bg(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.badgeStatus(tone.fg(context)).copyWith(
          fontSize: dense ? 9.5 : 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class GfAvatar extends StatelessWidget {
  final String initials;
  final double size;
  final Color? background;
  final Color? foreground;

  const GfAvatar({
    super.key,
    required this.initials,
    this.size = 40,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? context.colors.softSurface,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: AppTextStyles.billName.copyWith(
          color: foreground ?? context.colors.primaryText,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class GfSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const GfSectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(
                color: context.colors.mutedText,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class GfFieldLabel extends StatelessWidget {
  final String text;
  final bool required;
  const GfFieldLabel(this.text, {super.key, this.required = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: AppSpacing.md),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: text),
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: context.colors.negative),
            ),
        ]),
        style: AppTextStyles.fieldLabel.copyWith(
          color: context.colors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

InputDecoration gfInputDecoration(
  BuildContext context, {
  String? hint,
  Widget? suffix,
  Widget? prefix,
}) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.inputText.copyWith(
      color: context.colors.mutedText,
      fontSize: 13,
    ),
    isDense: true,
    filled: true,
    fillColor: context.colors.surface,
    suffixIcon: suffix,
    prefixIcon: prefix,
    contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 14),
    border: border(context.colors.border),
    enabledBorder: border(context.colors.border),
    focusedBorder: border(context.colors.primary, 1.5),
  );
}

class GfTextField extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final TextStyle? style;

  const GfTextField({
    super.key,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.inputFormatters,
    this.suffix,
    this.onChanged,
    this.enabled = true,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      minLines: maxLines > 1 ? 3 : 1,
      maxLength: maxLength,
      enabled: enabled,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      style: style ??
          AppTextStyles.inputText.copyWith(
            color: context.colors.textPrimary,
            fontSize: 14,
          ),
      decoration: gfInputDecoration(context, hint: hint, suffix: suffix),
    );
  }
}

class GfDropdown<T> extends StatelessWidget {
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  const GfDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      icon: Icon(Icons.keyboard_arrow_down_rounded,
          color: context.colors.mutedText),
      dropdownColor: context.colors.surface,
      decoration: gfInputDecoration(context),
      style: AppTextStyles.inputText.copyWith(
        color: context.colors.textPrimary,
        fontSize: 14,
      ),
      items: items
          .map((i) => DropdownMenuItem<T>(
                value: i,
                child: Text(labelOf(i),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ))
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

class GfInfoBanner extends StatelessWidget {
  final String text;
  final GfTone tone;
  final IconData icon;
  final Widget? action;

  const GfInfoBanner({
    super.key,
    required this.text,
    this.tone = GfTone.success,
    this.icon = Icons.info_outline_rounded,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tone.bg(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: tone.fg(context).withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: tone.fg(context)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.footnote.copyWith(
                color: context.colors.textPrimary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Flexible(child: action!),
          ],
        ],
      ),
    );
  }
}

enum GfButtonStyle { primary, outlined, danger, dangerOutlined }

/// Tombol dengan state loading bawaan (anti double-submit).
class GfButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final GfButtonStyle style;
  final double height;

  const GfButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.style = GfButtonStyle.primary,
    this.height = AppSpacing.buttonHeight,
  });

  @override
  Widget build(BuildContext context) {
    final isOutlined = style == GfButtonStyle.outlined ||
        style == GfButtonStyle.dangerOutlined;
    final accent = (style == GfButtonStyle.danger ||
            style == GfButtonStyle.dangerOutlined)
        ? context.colors.negative
        : context.colors.primary;
    final fg = isOutlined
        ? (style == GfButtonStyle.dangerOutlined
            ? context.colors.negative
            : context.colors.primaryText)
        : Colors.white;
    final disabled = onPressed == null || loading;
    final content = loading
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.primaryButton.copyWith(
                    color: fg,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
    );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: isOutlined
          ? OutlinedButton(
              onPressed: disabled ? null : onPressed,
              style: OutlinedButton.styleFrom(
                shape: shape,
                backgroundColor: style == GfButtonStyle.dangerOutlined
                    ? context.colors.negative.withValues(alpha: 0.06)
                    : context.colors.surface,
                side: BorderSide(
                  color: disabled
                      ? context.colors.border
                      : accent.withValues(alpha: 0.7),
                ),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              child: content,
            )
          : ElevatedButton(
              onPressed: disabled ? null : onPressed,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                shape: shape,
                backgroundColor: accent,
                disabledBackgroundColor: accent.withValues(alpha: 0.45),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              child: content,
            ),
    );
  }
}

/// Area tombol aksi di bawah layar (aman dari notch & keyboard).
class GfBottomBar extends StatelessWidget {
  final Widget child;
  const GfBottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.canvas,
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.pageHorizontal,
              AppSpacing.md, AppSpacing.pageHorizontal, AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
}

class GfKeyValueRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool boldValue;

  const GfKeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.boldValue = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(
                color: context.colors.mutedText,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.footnote.copyWith(
                color: valueColor ?? context.colors.textPrimary,
                fontSize: 12,
                fontWeight: boldValue ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GfEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const GfEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xxl, vertical: AppSpacing.section),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.colors.softSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: context.colors.primaryText, size: 30),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.billName.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: AppTextStyles.footnote.copyWith(
                color: context.colors.mutedText,
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Dialog input alasan (mis. alasan tolak / undo). Mengembalikan teks atau null.
Future<String?> showGfReasonDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirmLabel,
  bool required = true,
  bool danger = false,
}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard)),
        title: Text(title,
            style: AppTextStyles.sheetTitle
                .copyWith(color: ctx.colors.textPrimary)),
        content: SingleChildScrollView(
          child: GfTextField(
            controller: ctrl,
            hint: hint,
            maxLines: 4,
            onChanged: (_) => setLocal(() {}),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal',
                style: TextStyle(color: ctx.colors.mutedText)),
          ),
          TextButton(
            onPressed: (required && ctrl.text.trim().isEmpty)
                ? null
                : () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(
              confirmLabel,
              style: TextStyle(
                color: (required && ctrl.text.trim().isEmpty)
                    ? ctx.colors.mutedText
                    : danger
                        ? ctx.colors.negative
                        : ctx.colors.primaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  ).whenComplete(ctrl.dispose);
}

/// Dialog konfirmasi ya/tidak.
Future<bool> showGfConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ctx.colors.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard)),
      title: Text(title,
          style:
              AppTextStyles.sheetTitle.copyWith(color: ctx.colors.textPrimary)),
      content: Text(message,
          style: AppTextStyles.footnote
              .copyWith(color: ctx.colors.mutedText, fontSize: 13)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Batal', style: TextStyle(color: ctx.colors.mutedText)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            confirmLabel,
            style: TextStyle(
              color: danger ? ctx.colors.negative : ctx.colors.primaryText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
  return res ?? false;
}
