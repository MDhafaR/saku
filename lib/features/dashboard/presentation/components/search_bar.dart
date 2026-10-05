import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/localization/app_localizations.dart';

class SearchBar extends StatefulWidget {
  final String? hintText;
  final TextEditingController? controller;
  final VoidCallback? onFilterTap;
  final ValueChanged<String>? onChanged;
  final bool hasActiveFilter;

  const SearchBar({
    super.key,
    this.hintText,
    this.controller,
    this.onFilterTap,
    this.onChanged,
    this.hasActiveFilter = false,
  });

  @override
  State<SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<SearchBar> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _isInternalController = false;
  bool _isFocused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _controller = TextEditingController();
      _isInternalController = true;
    }
    _hasText = _controller.text.isNotEmpty;
    _controller.addListener(_onTextChanged);

    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onTextChanged() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _hasText) {
      setState(() {
        _hasText = hasText;
      });
    }
  }

  void _onFocusChanged() {
    setState(() {
      _isFocused = _focusNode.hasFocus;
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    if (_isInternalController) {
      _controller.dispose();
    }
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleClear() {
    _controller.clear();
    widget.onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;

    final bgColor = _isFocused
        ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white)
        : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC));

    final borderColor = _isFocused
        ? (isDark ? cs.primary.withValues(alpha: 0.85) : cs.primary)
        : (isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0));

    final activeFilterColor = isDark
        ? Colors.white.withValues(alpha: 0.9)
        : cs.primary;

    final activeDotColor = isDark
        ? const Color(0xFF94A3B8)
        : cs.primary;

    final defaultHint = l10n.isIndonesian ? 'Cari transaksi...' : 'Search transactions...';
    final effectiveHint = widget.hintText ?? defaultHint;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      height: 42.h,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: borderColor,
          width: _isFocused ? 1.3 : 1.0,
        ),
        boxShadow: _isFocused
            ? [
                BoxShadow(
                  color: cs.primary.withValues(alpha: isDark ? 0.2 : 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(width: 12.w),
          Icon(
            Icons.search_rounded,
            color: _isFocused
                ? cs.primary
                : cs.onSurface.withValues(alpha: 0.4),
            size: 19.sp,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: widget.onChanged,
              cursorColor: cs.primary,
              cursorWidth: 1.8,
              cursorRadius: const Radius.circular(2),
              style: TextStyle(
                fontSize: 13.5.sp,
                color: cs.onSurface,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: effectiveHint,
                hintStyle: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.38),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.normal,
                ),
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 10.h),
                isDense: true,
                filled: false,
              ),
            ),
          ),
          if (_hasText)
            GestureDetector(
              onTap: _handleClear,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6.w),
                child: Container(
                  padding: EdgeInsets.all(3.5.w),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: isDark ? 0.15 : 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 12.sp,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (widget.onFilterTap != null) ...[
            Container(
              height: 18.h,
              width: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0),
            ),
            InkWell(
              onTap: widget.onFilterTap,
              borderRadius: BorderRadius.horizontal(right: Radius.circular(12.r)),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: widget.hasActiveFilter
                          ? activeFilterColor
                          : cs.onSurface.withValues(alpha: 0.4),
                      size: 18.sp,
                    ),
                    if (widget.hasActiveFilter)
                      Positioned(
                        right: -2.w,
                        top: -2.h,
                        child: Container(
                          width: 6.5.w,
                          height: 6.5.h,
                          decoration: BoxDecoration(
                            color: activeDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ] else
            SizedBox(width: 6.w),
        ],
      ),
    );
  }
}
