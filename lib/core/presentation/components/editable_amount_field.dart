import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// An interactive currency amount field that supports touch-to-position cursor
/// while keeping the custom numpad active without opening the system soft keyboard.
class EditableAmountField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final Color? color;
  final Color? prefixColor;
  final double? fontSize;
  final double? prefixFontSize;
  final FontWeight fontWeight;
  final bool showClearButton;
  final VoidCallback? onClear;
  final String prefix;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? padding;

  const EditableAmountField({
    super.key,
    required this.controller,
    this.onTap,
    this.focusNode,
    this.color,
    this.prefixColor,
    this.fontSize,
    this.prefixFontSize,
    this.fontWeight = FontWeight.bold,
    this.showClearButton = true,
    this.onClear,
    this.prefix = 'Rp',
    this.textAlign = TextAlign.start,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final effectiveColor = color ?? cs.onSurface;
    final effectivePrefixColor = prefixColor ?? effectiveColor.withValues(alpha: 0.5);
    final effectiveFontSize = fontSize ?? 24.sp;
    final effectivePrefixFontSize = prefixFontSize ?? 18.sp;

    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (prefix.isNotEmpty) ...[
            Text(
              prefix.endsWith(' ') ? prefix : '$prefix ',
              style: TextStyle(
                fontSize: effectivePrefixFontSize,
                fontWeight: fontWeight,
                color: effectivePrefixColor,
              ),
            ),
          ],
          Flexible(
            child: IntrinsicWidth(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                readOnly: true,
                showCursor: true,
                enableInteractiveSelection: true,
                autofocus: false,
                textAlign: textAlign,
                cursorColor: effectiveColor,
                cursorWidth: 2.2.w,
                cursorRadius: Radius.circular(2.r),
                style: TextStyle(
                  fontSize: effectiveFontSize,
                  fontWeight: fontWeight,
                  color: effectiveColor,
                  letterSpacing: -0.5,
                ),
                decoration: const InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onTap: onTap,
              ),
            ),
          ),
          if (showClearButton &&
              controller.text.isNotEmpty &&
              controller.text != '0') ...[
            SizedBox(width: 8.w),
            GestureDetector(
              onTap: onClear,
              child: Container(
                padding: EdgeInsets.all(4.w),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  color: cs.onSurfaceVariant,
                  size: 15.sp,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
