import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/financial_target_model.dart';
import '../../../../core/services/spending_planner_service.dart';

class FinancialTargetsBottomSheet extends StatefulWidget {
  final List<FinancialTarget> initialTargets;
  final VoidCallback onTargetsChanged;

  const FinancialTargetsBottomSheet({
    super.key,
    required this.initialTargets,
    required this.onTargetsChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required List<FinancialTarget> initialTargets,
    required VoidCallback onTargetsChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FinancialTargetsBottomSheet(
        initialTargets: initialTargets,
        onTargetsChanged: onTargetsChanged,
      ),
    );
  }

  @override
  State<FinancialTargetsBottomSheet> createState() => _FinancialTargetsBottomSheetState();
}

class _FinancialTargetsBottomSheetState extends State<FinancialTargetsBottomSheet> {
  late List<FinancialTarget> _targets;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _targets = List.from(widget.initialTargets);
  }

  Future<void> _refreshTargets() async {
    setState(() => _isLoading = true);
    final updated = await SpendingPlannerService.getTargets();
    if (mounted) {
      setState(() {
        _targets = updated;
        _isLoading = false;
      });
      widget.onTargetsChanged();
    }
  }

  void _showAddEditBottomSheet([FinancialTarget? targetToEdit]) {
    final isEditing = targetToEdit != null;
    final titleController = TextEditingController(text: targetToEdit?.title ?? '');
    FinancialTargetType selectedType = targetToEdit?.type ?? FinancialTargetType.repeat;
    int selectedDayOfMonth = targetToEdit?.dayOfMonth ?? 25;
    DateTime selectedSpecificDate = targetToEdit?.specificDate ?? DateTime.now().add(const Duration(days: 14));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          final l10n = ctx.l10n;

          return Container(
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            ),
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag Handle
                    Center(
                      child: Container(
                        width: 44.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(10.w),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Icon(
                            isEditing ? Icons.edit_calendar_rounded : Icons.add_alarm_rounded,
                            color: cs.primary,
                            size: 22.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEditing ? l10n.editTargetTitle : l10n.addNewTarget,
                                style: TextStyle(
                                  fontSize: 17.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                l10n.targetScheduleSub,
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    SizedBox(height: 20.h),

                    // Title Field
                    Text(
                      l10n.targetNameLabel,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.8),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    TextField(
                      controller: titleController,
                      style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: l10n.targetNameHint,
                        hintStyle: TextStyle(
                          fontSize: 13.sp,
                          color: cs.onSurface.withValues(alpha: 0.35),
                          fontWeight: FontWeight.normal,
                        ),
                        prefixIcon: Icon(Icons.label_outline_rounded, size: 20.sp, color: cs.primary),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : const Color(0xFFF9FAFB),
                        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: BorderSide(color: cs.outline.withValues(alpha: 0.2)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: BorderSide(color: cs.outline.withValues(alpha: 0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: 20.h),

                    // Type Selector Cards (Repeat vs Once)
                    Text(
                      l10n.selectCycleType,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.8),
                      ),
                    ),
                    SizedBox(height: 10.h),
                    Row(
                      children: [
                        // Repeat Card
                        Expanded(
                          child: InkWell(
                            onTap: () => setSheetState(() => selectedType = FinancialTargetType.repeat),
                            borderRadius: BorderRadius.circular(14.r),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                              decoration: BoxDecoration(
                                color: selectedType == FinancialTargetType.repeat
                                    ? cs.primary.withValues(alpha: 0.1)
                                    : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF9FAFB)),
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: selectedType == FinancialTargetType.repeat ? cs.primary : cs.outline.withValues(alpha: 0.2),
                                  width: selectedType == FinancialTargetType.repeat ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.repeat_rounded,
                                        size: 20.sp,
                                        color: selectedType == FinancialTargetType.repeat ? cs.primary : cs.onSurface.withValues(alpha: 0.6),
                                      ),
                                      const Spacer(),
                                      if (selectedType == FinancialTargetType.repeat)
                                        Icon(Icons.check_circle_rounded, size: 18.sp, color: cs.primary),
                                    ],
                                  ),
                                  SizedBox(height: 10.h),
                                  Text(
                                    l10n.monthlyRoutine,
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.bold,
                                      color: selectedType == FinancialTargetType.repeat ? cs.primary : cs.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    l10n.monthlyRoutineDesc,
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      color: cs.onSurface.withValues(alpha: 0.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 12.w),

                        // Once Card
                        Expanded(
                          child: InkWell(
                            onTap: () => setSheetState(() => selectedType = FinancialTargetType.once),
                            borderRadius: BorderRadius.circular(14.r),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                              decoration: BoxDecoration(
                                color: selectedType == FinancialTargetType.once
                                    ? const Color(0xFFF97316).withValues(alpha: 0.1)
                                    : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF9FAFB)),
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: selectedType == FinancialTargetType.once ? const Color(0xFFF97316) : cs.outline.withValues(alpha: 0.2),
                                  width: selectedType == FinancialTargetType.once ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.event_available_rounded,
                                        size: 20.sp,
                                        color: selectedType == FinancialTargetType.once ? const Color(0xFFF97316) : cs.onSurface.withValues(alpha: 0.6),
                                      ),
                                      const Spacer(),
                                      if (selectedType == FinancialTargetType.once)
                                        Icon(Icons.check_circle_rounded, size: 18.sp, color: const Color(0xFFF97316)),
                                    ],
                                  ),
                                  SizedBox(height: 10.h),
                                  Text(
                                    l10n.oneTimeTarget,
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.bold,
                                      color: selectedType == FinancialTargetType.once ? const Color(0xFFF97316) : cs.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: 2.h),
                                  Text(
                                    l10n.oneTimeTargetDesc,
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      color: cs.onSurface.withValues(alpha: 0.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 20.h),

                    // Date Selection Form
                    if (selectedType == FinancialTargetType.repeat) ...[
                      Text(
                        l10n.selectPayDate,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      SizedBox(height: 8.h),
                      InkWell(
                        onTap: () {
                          _showDayPickerBottomSheet(
                            ctx,
                            selectedDayOfMonth,
                            (newDay) => setSheetState(() => selectedDayOfMonth = newDay),
                          );
                        },
                        borderRadius: BorderRadius.circular(14.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(color: cs.outline.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(8.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10.r),
                                ),
                                child: Icon(Icons.event_repeat_rounded, size: 20.sp, color: cs.primary),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.everyMonthDay(selectedDayOfMonth),
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    SizedBox(height: 1.h),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurface.withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 20.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Text(
                        l10n.selectScheduledDate,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      SizedBox(height: 8.h),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedSpecificDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                            locale: Locale(l10n.dateLocaleCode),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedSpecificDate = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(14.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(color: cs.outline.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.event_note_rounded, size: 20.sp, color: const Color(0xFFF97316)),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEEE, d MMMM yyyy', l10n.dateLocaleCode).format(selectedSpecificDate),
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    SizedBox(height: 1.h),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurface.withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 20.sp, color: const Color(0xFFF97316)),
                            ],
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: 28.h),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 14.h),
                              side: BorderSide(color: cs.outline.withValues(alpha: 0.3)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                            ),
                            child: Text(
                              l10n.cancel,
                              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                            ),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              final title = titleController.text.trim();
                              if (title.isEmpty) return;

                              final newTarget = FinancialTarget(
                                id: isEditing ? targetToEdit.id : 'target_${DateTime.now().millisecondsSinceEpoch}',
                                title: title,
                                type: selectedType,
                                dayOfMonth: selectedType == FinancialTargetType.repeat ? selectedDayOfMonth : null,
                                specificDate: selectedType == FinancialTargetType.once ? selectedSpecificDate : null,
                                isEnabled: isEditing ? targetToEdit.isEnabled : true,
                                createdAt: isEditing ? targetToEdit.createdAt : DateTime.now(),
                              );

                              await SpendingPlannerService.saveTarget(newTarget);
                              if (ctx.mounted) {
                                Navigator.pop(sheetCtx);
                                _refreshTargets();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              elevation: 0,
                              padding: EdgeInsets.symmetric(vertical: 14.h),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                            ),
                            child: Text(
                              isEditing ? l10n.saveChanges : l10n.addNewTarget,
                              style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showDayPickerBottomSheet(
    BuildContext parentCtx,
    int initialDay,
    ValueChanged<int> onDaySelected,
  ) {
    int tempDay = initialDay;

    showModalBottomSheet(
      context: parentCtx,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setPickerState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final l10n = ctx.l10n;

          final quickDays = [1, 10, 15, 20, 25, 30];

          return Container(
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 20.h),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag Handle
                    Center(
                      child: Container(
                        width: 44.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(10.w),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Icon(
                            Icons.calendar_month_rounded,
                            color: cs.primary,
                            size: 22.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.selectMonthlyDateTitle,
                                style: TextStyle(
                                  fontSize: 17.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                l10n.selectMonthlyDateSubtitle,
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    SizedBox(height: 16.h),

                    // Quick Selection Chips
                    Text(
                      l10n.quickSelect,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: quickDays.map((d) {
                          final isSelected = tempDay == d;
                          String label;
                          if (d == 1) {
                            label = l10n.isIndonesian ? 'Tgl 1 (Awal)' : 'Day 1';
                          } else if (d == 15) {
                            label = l10n.isIndonesian ? 'Tgl 15 (Tengah)' : 'Day 15';
                          } else if (d == 25) {
                            label = l10n.isIndonesian ? 'Tgl 25 (Gajian)' : 'Day 25 (Payday)';
                          } else if (d == 30) {
                            label = l10n.isIndonesian ? 'Tgl 30 (Akhir)' : 'Day 30';
                          } else {
                            label = l10n.isIndonesian ? 'Tgl $d' : 'Day $d';
                          }

                          return Padding(
                            padding: EdgeInsets.only(right: 8.w),
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setPickerState(() => tempDay = d);
                              },
                              borderRadius: BorderRadius.circular(10.r),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? cs.primary
                                      : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF3F4F6)),
                                  borderRadius: BorderRadius.circular(10.r),
                                  border: Border.all(
                                    color: isSelected ? cs.primary : cs.outline.withValues(alpha: 0.15),
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                    color: isSelected ? cs.onPrimary : cs.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Calendar Days Grid (7 columns, 1..31)
                    Container(
                      padding: EdgeInsets.all(12.w),
                      decoration: BoxDecoration(
                        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.2) : const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(color: cs.outline.withValues(alpha: 0.12)),
                      ),
                      child: GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        shrinkWrap: true,
                        itemCount: 31,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          mainAxisSpacing: 8.h,
                          crossAxisSpacing: 6.w,
                          childAspectRatio: 1.0,
                        ),
                        itemBuilder: (gridCtx, idx) {
                          final day = idx + 1;
                          final isSelected = tempDay == day;

                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setPickerState(() => tempDay = day);
                            },
                            borderRadius: BorderRadius.circular(10.r),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? cs.primary
                                    : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : Colors.white),
                                borderRadius: BorderRadius.circular(10.r),
                                border: Border.all(
                                  color: isSelected ? cs.primary : cs.outline.withValues(alpha: 0.15),
                                  width: isSelected ? 1.5 : 1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: cs.primary.withValues(alpha: 0.35),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$day',
                                style: TextStyle(
                                  fontSize: 14.sp,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                  color: isSelected ? cs.onPrimary : cs.onSurface,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(height: 14.h),

                    // Information Banner
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 18.sp, color: cs.primary),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Text(
                              l10n.targetRepeatInfo(tempDay),
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                color: cs.onSurface.withValues(alpha: 0.8),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Confirm Selection Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          onDaySelected(tempDay);
                          Navigator.pop(sheetContext);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: cs.primary,
                          foregroundColor: cs.onPrimary,
                          elevation: 0,
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                        ),
                        child: Text(
                          l10n.selectThisDate,
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmDelete(FinancialTarget target) {
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteTargetTitle),
        content: Text(l10n.deleteTargetConfirm(target.title)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await SpendingPlannerService.deleteTarget(target.id);
              _refreshTargets();
            },
            child: Text(l10n.delete, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final now = DateTime.now();
    final l10n = context.l10n;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag Handle
          SizedBox(height: 12.h),
          Container(
            width: 44.w,
            height: 4.h,
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(2.r),
            ),
          ),
          SizedBox(height: 12.h),

          // Header
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.financialTargetsTitle,
                      style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      l10n.financialTargetsSubtitle,
                      style: TextStyle(fontSize: 11.sp, color: cs.onSurface.withValues(alpha: 0.6)),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Target List
          Flexible(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _targets.isEmpty
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(24.w),
                          child: Text(
                            l10n.noTargetsYet,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13.sp, color: Colors.grey),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
                        itemCount: _targets.length,
                        separatorBuilder: (_, __) => SizedBox(height: 10.h),
                        itemBuilder: (ctx, idx) {
                          final item = _targets[idx];
                          final nextOccur = item.getNextOccurrence(now);
                          final diffDays = nextOccur?.difference(DateTime(now.year, now.month, now.day)).inDays;

                          String scheduleInfo;
                          if (item.type == FinancialTargetType.repeat) {
                            scheduleInfo = l10n.routineScheduleDay(item.dayOfMonth ?? 1);
                          } else {
                            final dateStr = item.specificDate != null ? DateFormat('d MMM yyyy', l10n.dateLocaleCode).format(item.specificDate!) : '-';
                            scheduleInfo = l10n.oneTimeScheduleDate(dateStr);
                          }

                          String statusCountdown;
                          if (!item.isEnabled) {
                            statusCountdown = l10n.inactiveStatus;
                          } else if (diffDays == null) {
                            statusCountdown = l10n.passedStatus;
                          } else if (diffDays == 0) {
                            statusCountdown = l10n.todayStatus;
                          } else {
                            statusCountdown = l10n.daysLeftCount(diffDays);
                          }

                          return Container(
                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                            decoration: BoxDecoration(
                              color: item.isEnabled ? cs.surface : cs.surfaceContainerHighest.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12.r),
                              border: Border.all(
                                color: item.isEnabled ? cs.outline.withValues(alpha: 0.2) : cs.outline.withValues(alpha: 0.1),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Icon
                                Container(
                                  width: 36.w,
                                  height: 36.w,
                                  decoration: BoxDecoration(
                                    color: (item.type == FinancialTargetType.repeat ? const Color(0xFF10B981) : const Color(0xFFF97316)).withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    item.type == FinancialTargetType.repeat ? Icons.repeat_rounded : Icons.event_available_rounded,
                                    color: item.type == FinancialTargetType.repeat ? const Color(0xFF10B981) : const Color(0xFFF97316),
                                    size: 18.sp,
                                  ),
                                ),
                                SizedBox(width: 10.w),

                                // Title & Subtitle (Badge placed under title, title wraps naturally)
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        item.title,
                                        style: TextStyle(
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w700,
                                          color: item.isEnabled ? cs.onSurface : cs.onSurface.withValues(alpha: 0.45),
                                          height: 1.25,
                                        ),
                                        softWrap: true,
                                      ),
                                      SizedBox(height: 4.h),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.5.h),
                                            decoration: BoxDecoration(
                                              color: (item.isEnabled ? (diffDays == 0 ? const Color(0xFF10B981) : cs.primary) : Colors.grey).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(5.r),
                                            ),
                                            child: Text(
                                              statusCountdown,
                                              style: TextStyle(
                                                fontSize: 10.sp,
                                                fontWeight: FontWeight.bold,
                                                color: item.isEnabled ? (diffDays == 0 ? const Color(0xFF10B981) : cs.primary) : Colors.grey,
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: 6.w),
                                          Flexible(
                                            child: Text(
                                              scheduleInfo,
                                              style: TextStyle(
                                                fontSize: 11.sp,
                                                color: cs.onSurface.withValues(alpha: 0.6),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(width: 4.w),

                                // Actions (Switch & 3-dots closely coupled)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Transform.scale(
                                      scale: 0.75,
                                      child: Switch(
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        value: item.isEnabled,
                                        onChanged: (val) async {
                                          await SpendingPlannerService.toggleTarget(item.id, val);
                                          _refreshTargets();
                                        },
                                      ),
                                    ),
                                    SizedBox(
                                      width: 24.w,
                                      child: PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        icon: Icon(Icons.more_vert_rounded, size: 18.sp, color: cs.onSurface.withValues(alpha: 0.6)),
                                        onSelected: (action) {
                                          if (action == 'edit') {
                                            _showAddEditBottomSheet(item);
                                          } else if (action == 'delete') {
                                            _confirmDelete(item);
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.edit_rounded, size: 16),
                                                const SizedBox(width: 8),
                                                Text(l10n.editCategoryTitle.replaceAll(' Kategori', '').replaceAll(' Category', '')),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                                                const SizedBox(width: 8),
                                                Text(l10n.delete, style: const TextStyle(color: Colors.red)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),

          // Add Target Button
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showAddEditBottomSheet(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.addNewTarget),
                style: ElevatedButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  padding: EdgeInsets.symmetric(vertical: 14.h),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
