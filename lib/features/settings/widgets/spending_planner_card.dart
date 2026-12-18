import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/financial_target_model.dart';
import '../../../../core/models/planned_expense_model.dart';
import '../../../../core/presentation/components/saku_card.dart';
import '../../../../core/services/spending_planner_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import 'financial_targets_bottom_sheet.dart';

class SpendingPlannerCard extends StatefulWidget {
  final double totalBalance;
  final VoidCallback? onTargetUpdated;

  const SpendingPlannerCard({
    super.key,
    required this.totalBalance,
    this.onTargetUpdated,
  });

  @override
  State<SpendingPlannerCard> createState() => _SpendingPlannerCardState();
}

class _SpendingPlannerCardState extends State<SpendingPlannerCard> {
  List<FinancialTarget> _targets = [];
  List<PlannedExpense> _expenses = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTargets();
  }

  Future<void> _loadTargets() async {
    final targets = await SpendingPlannerService.getTargets();
    final expenses = await SpendingPlannerService.getPlannedExpenses(targets: targets);
    if (mounted) {
      setState(() {
        _targets = targets;
        _expenses = expenses;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;

    if (_isLoading) {
      return const SizedBox.shrink();
    }

    final calculation = SpendingPlannerService.calculateRunway(
      _targets,
      widget.totalBalance,
      plannedExpenses: _expenses,
    );

    // Color theme based on calculation status
    Color statusColor;
    Color statusBgColor;
    IconData statusIcon;

    switch (calculation.status) {
      case RunwayStatus.safe:
        statusColor = const Color(0xFF10B981); // Emerald Green
        statusBgColor = const Color(0xFF10B981).withValues(alpha: 0.12);
        statusIcon = Icons.savings_rounded;
        break;
      case RunwayStatus.moderate:
        statusColor = const Color(0xFF3B82F6); // Blue
        statusBgColor = const Color(0xFF3B82F6).withValues(alpha: 0.12);
        statusIcon = Icons.account_balance_wallet_rounded;
        break;
      case RunwayStatus.tight:
        statusColor = const Color(0xFFF59E0B); // Amber / Orange
        statusBgColor = const Color(0xFFF59E0B).withValues(alpha: 0.12);
        statusIcon = Icons.warning_amber_rounded;
        break;
      case RunwayStatus.reachedToday:
        statusColor = const Color(0xFF8B5CF6); // Purple
        statusBgColor = const Color(0xFF8B5CF6).withValues(alpha: 0.12);
        statusIcon = Icons.celebration_rounded;
        break;
      case RunwayStatus.noTarget:
        statusColor = cs.primary;
        statusBgColor = cs.primary.withValues(alpha: 0.1);
        statusIcon = Icons.calendar_month_rounded;
        break;
    }

    String countdownBadge;
    if (calculation.status == RunwayStatus.noTarget) {
      countdownBadge = l10n.isIndonesian ? 'Belum Ada' : 'None';
    } else if (calculation.status == RunwayStatus.reachedToday) {
      countdownBadge = l10n.isIndonesian ? 'Hari Ini 🎉' : 'Today 🎉';
    } else {
      countdownBadge = l10n.daysLeftCount(calculation.daysRemaining);
    }

    final formattedDaily = CurrencyFormatter.format(calculation.dailyAllowance.toStringAsFixed(0));
    final formattedTotal = CurrencyFormatter.format(widget.totalBalance.toStringAsFixed(0));

    return SakuCard(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Top Row: Icon + Title/Target Date + Compact Badge & Settings Button
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36.w,
                height: 36.w,
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                alignment: Alignment.center,
                child: Icon(statusIcon, color: statusColor, size: 18.sp),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      calculation.nextTarget != null
                          ? calculation.nextTarget!.title
                          : l10n.dailySpendingAllocation,
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      calculation.targetDate != null
                          ? 'Target: ${DateFormat('d MMM yyyy', l10n.dateLocaleCode).format(calculation.targetDate!)}'
                          : l10n.noActiveTarget,
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                    decoration: BoxDecoration(
                      color: statusBgColor,
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      countdownBadge,
                      style: TextStyle(
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                  SizedBox(width: 5.w),
                  InkWell(
                    onTap: () => FinancialTargetsBottomSheet.show(
                      context,
                      initialTargets: _targets,
                      onTargetsChanged: () {
                        _loadTargets();
                        widget.onTargetUpdated?.call();
                      },
                    ),
                    borderRadius: BorderRadius.circular(8.r),
                    child: Container(
                      padding: EdgeInsets.all(5.5.w),
                      decoration: BoxDecoration(
                        color: isDark
                            ? cs.surfaceContainerHighest.withValues(alpha: 0.5)
                            : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 15.sp,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 10.h),

          // 2. Financial Metrics Row
          if (calculation.status == RunwayStatus.reachedToday) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.isIndonesian ? 'Status Target' : 'Target Status',
                        style: TextStyle(
                          fontSize: 10.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Row(
                        children: [
                          Icon(Icons.check_circle_rounded, size: 16.sp, color: statusColor),
                          SizedBox(width: 5.w),
                          Flexible(
                            child: Text(
                              l10n.targetIncomeDay,
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w800,
                                color: statusColor,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: isDark ? cs.surfaceContainerLow : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.isIndonesian ? 'Sisa Saldo' : 'Remaining Balance',
                        style: TextStyle(
                          fontSize: 9.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 1.h),
                      Text(
                        'Rp $formattedTotal',
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ] else if (calculation.status != RunwayStatus.noTarget) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.isIndonesian ? 'Jatah Belanja Aman' : 'Safe Daily Allowance',
                        style: TextStyle(
                          fontSize: 10.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 1.h),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            'Rp $formattedDaily',
                            style: TextStyle(
                              fontSize: 19.sp,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                              letterSpacing: -0.5,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            l10n.perDay,
                            style: TextStyle(
                              fontSize: 11.5.sp,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: isDark ? cs.surfaceContainerLow : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.isIndonesian ? 'Total Saldo' : 'Total Balance',
                        style: TextStyle(
                          fontSize: 9.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 1.h),
                      Text(
                        'Rp $formattedTotal',
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ] else ...[
            InkWell(
              onTap: () => FinancialTargetsBottomSheet.show(
                context,
                initialTargets: _targets,
                onTargetsChanged: () {
                  _loadTargets();
                  widget.onTargetUpdated?.call();
                },
              ),
              borderRadius: BorderRadius.circular(9.r),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(9.r),
                  border: Border.all(
                    color: cs.primary.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_circle_outline_rounded, size: 14.sp, color: cs.primary),
                    SizedBox(width: 6.w),
                    Text(
                      l10n.addNewTarget,
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          SizedBox(height: 8.h),

          // 3. Smart Advice Box
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.5.h),
            decoration: BoxDecoration(
              color: statusBgColor.withValues(alpha: isDark ? 0.2 : 0.5),
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.15),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 1.5.h),
                  child: Icon(Icons.auto_awesome_rounded, size: 13.sp, color: statusColor),
                ),
                SizedBox(width: 7.w),
                Expanded(
                  child: Text(
                    calculation.adviceMessage,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: isDark ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF1E293B),
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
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
