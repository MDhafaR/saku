import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/injection.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/financial_target_model.dart';
import '../../../../core/models/planned_expense_model.dart';
import '../../../../core/presentation/components/saku_card.dart';
import '../../../../core/services/spending_planner_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';
import '../widgets/bill_payment_modal.dart';
import '../widgets/inflow_claim_modal.dart';

class FinancialPlannerPage extends StatefulWidget {
  const FinancialPlannerPage({super.key});

  @override
  State<FinancialPlannerPage> createState() => _FinancialPlannerPageState();
}

class _FinancialPlannerPageState extends State<FinancialPlannerPage> with SingleTickerProviderStateMixin {
  late final Stream<List<Wallet>> _walletsStream;
  late final TabController _tabController;

  List<FinancialTarget> _targets = [];
  List<PlannedExpense> _plannedExpenses = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _walletsStream = locator<AppDatabase>().walletDao.watchAllWallets();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final targets = await SpendingPlannerService.getTargets();
    final expenses = await SpendingPlannerService.getPlannedExpenses(targets: targets);
    if (mounted) {
      setState(() {
        _targets = targets;
        _plannedExpenses = expenses;
        _isLoading = false;
      });
    }
  }

  DateTime get _currentCycleStart =>
      SpendingPlannerService.resolveCycleWindow(_targets).cycleStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          l10n.isIndonesian ? 'Runway Kas & Siklus' : 'Cash Runway & Cycle',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.info_outline_rounded, color: cs.onSurfaceVariant, size: 22.sp),
            tooltip: l10n.isIndonesian ? 'Panduan & Cara Penggunaan' : 'Guide & How to use',
            onPressed: () => _showExplanationBottomSheet(context),
          ),
          SizedBox(width: 6.w),
        ],
      ),
      body: StreamBuilder<List<Wallet>>(
        stream: _walletsStream,
        builder: (context, snapshot) {
          if (_isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final wallets = snapshot.data ?? [];
          final totalBalance = wallets.fold<double>(
            0.0,
            (sum, w) => sum + (w.isHidden ? 0.0 : w.currentBalance),
          );

          final calculation = SpendingPlannerService.calculateRunway(
            _targets,
            totalBalance,
            plannedExpenses: _plannedExpenses,
            isIndonesian: l10n.isIndonesian,
          );

          return RefreshIndicator(
            onRefresh: _loadData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 150.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Hero Daily Safe Allowance Card
                  _buildHeroAllowanceCard(context, calculation, totalBalance),
                  SizedBox(height: 12.h),

                  // 2. Breakdown Matrix Card
                  _buildBreakdownMatrixCard(context, calculation, totalBalance),
                  SizedBox(height: 12.h),

                  // 3. Smart Advice Card
                  _buildSmartAdviceCard(context, calculation),
                  SizedBox(height: 16.h),

                  // 4. Tab Navigation Header
                  _buildSegmentedTabHeader(context),
                  SizedBox(height: 14.h),

                  // 5. Active Tab Content
                  AnimatedBuilder(
                    animation: _tabController,
                    builder: (context, _) {
                      switch (_tabController.index) {
                        case 0:
                          return _buildInflowsTab(context);
                        case 1:
                          return _buildOutflowsTab(context);
                        case 2:
                          return _buildTimelineTab(context, calculation);
                        default:
                          return const SizedBox.shrink();
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Hero & Metric Cards
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildHeroAllowanceCard(
    BuildContext context,
    RunwayCalculationResult calculation,
    double totalBalance,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;

    Color statusColor;
    Color statusBgColor;
    IconData statusIcon;
    String statusLabel;

    switch (calculation.status) {
      case RunwayStatus.safe:
        statusColor = const Color(0xFF10B981);
        statusBgColor = const Color(0xFF10B981).withValues(alpha: 0.12);
        statusIcon = Icons.verified_rounded;
        statusLabel = l10n.isIndonesian ? 'Kondisi Aman' : 'Safe Runway';
        break;
      case RunwayStatus.moderate:
        statusColor = const Color(0xFF3B82F6);
        statusBgColor = const Color(0xFF3B82F6).withValues(alpha: 0.12);
        statusIcon = Icons.shield_outlined;
        statusLabel = l10n.isIndonesian ? 'Terkendali' : 'Moderate';
        break;
      case RunwayStatus.tight:
        statusColor = const Color(0xFFF59E0B);
        statusBgColor = const Color(0xFFF59E0B).withValues(alpha: 0.12);
        statusIcon = Icons.warning_amber_rounded;
        statusLabel = l10n.isIndonesian ? 'Anggaran Ketat' : 'Tight Budget';
        break;
      case RunwayStatus.reachedToday:
        statusColor = const Color(0xFF8B5CF6);
        statusBgColor = const Color(0xFF8B5CF6).withValues(alpha: 0.12);
        statusIcon = Icons.event_available_rounded;
        statusLabel = l10n.isIndonesian ? 'Hari Gajian Tiba' : 'Payday Today';
        break;
      case RunwayStatus.noTarget:
        statusColor = cs.primary;
        statusBgColor = cs.primary.withValues(alpha: 0.12);
        statusIcon = Icons.calendar_month_rounded;
        statusLabel = l10n.isIndonesian ? 'Belum Ada Target' : 'No Target';
        break;
    }

    final formattedDaily = CurrencyFormatter.format(calculation.dailyAllowance.toStringAsFixed(0));
    final formattedDate = calculation.targetDate != null
        ? DateFormat('d MMM yyyy', l10n.dateLocaleCode).format(calculation.targetDate!)
        : '-';

    return SakuCard(
      padding: EdgeInsets.all(16.w),
      margin: EdgeInsets.only(bottom: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Status Badge & Remaining Days
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.5.h),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(10.r),
                  border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, color: statusColor, size: 14.sp),
                    SizedBox(width: 6.w),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (calculation.status != RunwayStatus.noTarget && calculation.status != RunwayStatus.reachedToday)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.5.h),
                  decoration: BoxDecoration(
                    color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.4) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
                  ),
                  child: Text(
                    l10n.daysLeftCount(calculation.daysRemaining),
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 14.h),

          // Main Header Text
          Text(
            l10n.isIndonesian ? 'MAKSIMAL PENGELUARAN HARIAN AMAN' : 'SAFE DAILY SPENDING LIMIT',
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant.withValues(alpha: 0.75),
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(height: 4.h),

          // Big Allowance Amount
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Rp $formattedDaily',
                style: TextStyle(
                  fontSize: 26.sp,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(width: 6.w),
              Text(
                l10n.perDay,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),

          // Horizon Target Subtitle Pill
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.flag_rounded, color: Colors.amber[700] ?? Colors.amber, size: 15.sp),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    calculation.nextTarget != null
                        ? '${calculation.nextTarget!.title} • $formattedDate'
                        : (l10n.isIndonesian ? 'Belum menentukan target utama' : 'No primary target set'),
                    style: TextStyle(
                      fontSize: 11.5.sp,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownMatrixCard(
    BuildContext context,
    RunwayCalculationResult calculation,
    double totalBalance,
  ) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    final formattedReal = CurrencyFormatter.format(totalBalance.toStringAsFixed(0));
    final formattedInflow = CurrencyFormatter.format(calculation.totalUpcomingInflows.toStringAsFixed(0));
    final formattedOutflow = CurrencyFormatter.format(calculation.totalUpcomingOutflows.toStringAsFixed(0));
    final formattedEffective = CurrencyFormatter.format(calculation.effectivePool.toStringAsFixed(0));

    return SakuCard(
      padding: EdgeInsets.all(16.w),
      margin: EdgeInsets.only(bottom: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(5.w),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Icon(Icons.grid_view_rounded, size: 14.sp, color: cs.primary),
              ),
              SizedBox(width: 8.w),
              Text(
                l10n.isIndonesian ? 'Matriks Perhitungan Kas' : 'Cash Calculation Matrix',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          Row(
            children: [
              Expanded(
                child: _buildMatrixItem(
                  title: l10n.isIndonesian ? 'Saldo Dompet Riil' : 'Current Balance',
                  amount: 'Rp $formattedReal',
                  color: cs.onSurface,
                  subtitle: l10n.isIndonesian ? 'Kas aktif saat ini' : 'Available cash',
                ),
              ),
              Container(width: 1, height: 40.h, color: cs.outlineVariant.withValues(alpha: 0.25)),
              Expanded(
                child: _buildMatrixItem(
                  title: l10n.isIndonesian ? '(+) Pemasukan Masuk' : '(+) Future Inflow',
                  amount: '+Rp $formattedInflow',
                  color: const Color(0xFF10B981),
                  subtitle: l10n.isIndonesian ? '${calculation.intermediateInflows.length} rencana masuk' : '${calculation.intermediateInflows.length} scheduled',
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10.h),
            child: Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.2)),
          ),
          Row(
            children: [
              Expanded(
                child: _buildMatrixItem(
                  title: l10n.isIndonesian ? '(-) Tagihan & Rencana' : '(-) Commitments',
                  amount: '-Rp $formattedOutflow',
                  color: const Color(0xFFEF4444),
                  subtitle: l10n.isIndonesian ? '${calculation.intermediateOutflows.length} komitmen' : '${calculation.intermediateOutflows.length} planned',
                ),
              ),
              Container(width: 1, height: 40.h, color: cs.outlineVariant.withValues(alpha: 0.25)),
              Expanded(
                child: _buildMatrixItem(
                  title: l10n.isIndonesian ? '(=) Dana Fleksibel' : '(=) Net Spending Pool',
                  amount: 'Rp $formattedEffective',
                  color: cs.primary,
                  subtitle: l10n.isIndonesian
                      ? 'Dibagi ${calculation.daysRemaining} hari'
                      : 'Across ${calculation.daysRemaining} days',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMatrixItem({
    required String title,
    required String amount,
    required Color color,
    required String subtitle,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 6.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: FontWeight.w500,
              color: cs.onSurfaceVariant.withValues(alpha: 0.8),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: 2.h),
          Text(
            amount,
            style: TextStyle(
              fontSize: 13.5.sp,
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: -0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: 1.h),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 9.5.sp,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSmartAdviceCard(BuildContext context, RunwayCalculationResult calculation) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(7.w),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(9.r),
            ),
            child: Icon(Icons.lightbulb_outline_rounded, color: cs.primary, size: 16.sp),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.isIndonesian ? 'Saran Alokasi Harian' : 'Daily Allocation Advice',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                SizedBox(height: 3.h),
                Text(
                  calculation.adviceMessage,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: cs.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Segmented Tabs Navigation
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildSegmentedTabHeader(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Container(
      height: 44.h,
      padding: EdgeInsets.all(3.w),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
          width: 0.5,
        ),
      ),
      child: TabBar(
        controller: _tabController,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: isDark ? cs.surfaceContainerHigh : Colors.white,
          borderRadius: BorderRadius.circular(11.r),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.2) : const Color(0xFF1A1A1A).withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        labelColor: cs.onSurface,
        unselectedLabelColor: cs.onSurfaceVariant.withValues(alpha: 0.7),
        labelStyle: TextStyle(fontSize: 11.5.sp, fontWeight: FontWeight.bold),
        unselectedLabelStyle: TextStyle(fontSize: 11.5.sp, fontWeight: FontWeight.w500),
        tabs: [
          Tab(text: l10n.isIndonesian ? '1. Pemasukan' : '1. Inflows'),
          Tab(text: l10n.isIndonesian ? '2. Tagihan' : '2. Bills'),
          Tab(text: l10n.isIndonesian ? '3. Simulasi' : '3. Timeline'),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Tab 1: Pemasukan & Target Gajian (Inflows)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildInflowsTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Helper explanation banner
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          margin: EdgeInsets.only(bottom: 10.h),
          decoration: BoxDecoration(
            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 14.sp, color: cs.primary),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  l10n.isIndonesian
                      ? 'Catat siklus gajian utama (Anchor) & pemasukan tambahan agar pagu harian dihitung proporsional.'
                      : 'Record your primary anchor payday & intermediate inflows for smart daily limit.',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: cs.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.isIndonesian ? 'Daftar Gajian & Target Masuk' : 'Payday & Income Targets',
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.bold,
                color: cs.onSurface,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddEditTargetModal(context),
              icon: Icon(Icons.add_circle_outline_rounded, size: 16.sp),
              label: Text(
                l10n.isIndonesian ? 'Tambah' : 'Add',
                style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w600),
              ),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        SizedBox(height: 8.h),
        if (_targets.isEmpty)
          _buildEmptyTabState(
            icon: Icons.payments_outlined,
            title: l10n.isIndonesian ? 'Belum ada target pemasukan' : 'No income targets yet',
            subtitle: l10n.isIndonesian
                ? 'Tambahkan tanggal gajian kantor atau proyekan freelance Anda.'
                : 'Add your payday or freelance milestones.',
            buttonText: l10n.isIndonesian ? '+ Tambah Pemasukan' : '+ Add Income',
            onTap: () => _showAddEditTargetModal(context),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _targets.length,
            separatorBuilder: (_, __) => SizedBox(height: 8.h),
            itemBuilder: (context, index) {
              final target = _targets[index];
              return _buildTargetItemCard(context, target);
            },
          ),
      ],
    );
  }

  Widget _buildTargetItemCard(BuildContext context, FinancialTarget target) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    final now = DateTime.now();
    final isReceived = target.isReceivedInCycle(
      cycleStart: _currentCycleStart,
      referenceDate: now,
    );
    final nextOccur = SpendingPlannerService.getEffectiveTargetNextOccurrence(
      target,
      _targets,
      currentDate: now,
    );
    final formattedNext = nextOccur != null
        ? DateFormat('d MMM yyyy', l10n.dateLocaleCode).format(nextOccur)
        : (l10n.isIndonesian ? 'Sudah lewat' : 'Passed');
    final formattedAmount = CurrencyFormatter.format(target.amount.toStringAsFixed(0));

    final String scheduleText = target.isRepeat
        ? (l10n.isIndonesian ? 'Tiap tgl ${target.dayOfMonth} • $formattedNext' : 'Every ${target.dayOfMonth}th • $formattedNext')
        : target.isInterval
            ? (l10n.isIndonesian ? 'Tiap ${target.intervalDays ?? 28} hr • $formattedNext' : 'Every ${target.intervalDays ?? 28} d • $formattedNext')
            : (l10n.isIndonesian ? 'Sekali: $formattedNext' : 'Once: $formattedNext');

    return SakuCard(
      margin: EdgeInsets.zero,
      borderRadius: 16,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      onTap: () => _showTargetOptionsBottomSheet(context, target),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Checkbox / Received Indicator Button
          InkWell(
            onTap: () => _handleToggleReceivedTarget(context, target),
            borderRadius: BorderRadius.circular(10.r),
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: isReceived
                    ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.2 : 0.1)
                    : (isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(
                  color: isReceived
                      ? const Color(0xFF10B981).withValues(alpha: 0.3)
                      : cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.3),
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                isReceived ? Icons.check_circle_rounded : Icons.payments_outlined,
                color: isReceived ? const Color(0xFF10B981) : const Color(0xFF059669),
                size: 19.sp,
              ),
            ),
          ),
          SizedBox(width: 8.w),

          // 2. Middle Content (Title & Schedule)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Line 1: Title with Status Badges (Anchor / Diterima)
                Wrap(
                  spacing: 5.w,
                  runSpacing: 2.h,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      target.title,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: target.isEnabled ? cs.onSurface : cs.onSurfaceVariant.withValues(alpha: 0.5),
                        letterSpacing: -0.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (target.isPrimaryAnchor)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.amber[950]!.withValues(alpha: 0.5) : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(4.r),
                          border: Border.all(
                            color: isDark ? Colors.amber[700]!.withValues(alpha: 0.3) : const Color(0xFFFDE68A),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          l10n.isIndonesian ? 'Utama' : 'Anchor',
                          style: TextStyle(
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.amber[300] : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    if (isReceived)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.12),
                          borderRadius: BorderRadius.circular(4.r),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.3),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          target.receivedDate != null
                              ? '${l10n.isIndonesian ? 'Diterima' : 'Received'} • ${DateFormat('d MMM', l10n.dateLocaleCode).format(target.receivedDate!)}'
                              : (l10n.isIndonesian ? 'Diterima' : 'Received'),
                          style: TextStyle(
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 3.h),
                // Line 2: Schedule & Date (Full width, zero truncation)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.event_repeat_rounded,
                      size: 11.5.sp,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                    SizedBox(width: 4.w),
                    Expanded(
                      child: Text(
                        scheduleText,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w500,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                        ),
                        softWrap: true,
                        maxLines: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: 6.w),

          // 3. Trailing (Amount & Quick Actions)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (target.amount > 0)
                Text(
                  '+Rp $formattedAmount',
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w800,
                    color: target.isEnabled ? const Color(0xFF059669) : cs.onSurfaceVariant.withValues(alpha: 0.45),
                    letterSpacing: -0.2,
                  ),
                )
              else if (target.isPrimaryAnchor)
                Text(
                  l10n.isIndonesian ? 'Siklus Utama' : 'Primary Anchor',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w700,
                    color: target.isEnabled
                        ? (isDark ? Colors.amber[300] : const Color(0xFFD97706))
                        : cs.onSurfaceVariant.withValues(alpha: 0.45),
                  ),
                )
              else
                Text(
                  l10n.isIndonesian ? 'Target Siklus' : 'Cycle Target',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.45),
                  ),
                ),
              SizedBox(height: 2.h),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 22.h,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Switch.adaptive(
                        value: target.isEnabled,
                        activeThumbColor: cs.primary,
                        activeTrackColor: cs.primary.withValues(alpha: 0.4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (val) async {
                          await SpendingPlannerService.toggleTarget(target.id, val);
                          _loadData();
                        },
                      ),
                    ),
                  ),
                  SizedBox(width: 4.w),
                  InkWell(
                    onTap: () => _showTargetOptionsBottomSheet(context, target),
                    borderRadius: BorderRadius.circular(6.r),
                    child: Padding(
                      padding: EdgeInsets.all(4.w),
                      child: Icon(
                        Icons.more_horiz_rounded,
                        size: 18.sp,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showTargetOptionsBottomSheet(BuildContext context, FinancialTarget target) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final isReceived = target.isReceivedInCycle(
      cycleStart: _currentCycleStart,
      referenceDate: DateTime.now(),
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 20.h),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                target.title,
                style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                softWrap: true,
              ),
              SizedBox(height: 12.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.check_circle_outline_rounded,
                iconColor: const Color(0xFF10B981),
                iconBgColor: const Color(0xFF10B981).withValues(alpha: 0.15),
                title: isReceived
                    ? (l10n.isIndonesian ? 'Batalkan Status Diterima' : 'Cancel Received Status')
                    : (l10n.isIndonesian ? 'Terima & Masukkan Saldo' : 'Receive & Deposit Income'),
                subtitle: isReceived
                    ? (l10n.isIndonesian ? 'Hapus transaksi pemasukan & kurangi saldo dompet' : 'Delete income transaction & revert wallet balance')
                    : (l10n.isIndonesian ? 'Pilih dompet tujuan & catat pemasukan riil' : 'Select wallet & record actual income'),
                onTap: () {
                  Navigator.pop(ctx);
                  _handleToggleReceivedTarget(context, target);
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.star_rounded,
                iconColor: Colors.amber[700]!,
                iconBgColor: Colors.amber.withValues(alpha: 0.15),
                title: target.isPrimaryAnchor
                    ? (l10n.isIndonesian ? 'Batalkan Siklus Utama' : 'Unset Primary Anchor')
                    : (l10n.isIndonesian ? 'Jadikan Siklus Utama (Anchor)' : 'Set as Primary Anchor'),
                subtitle: l10n.isIndonesian
                    ? 'Patokan horizon batas belanja harian'
                    : 'Primary daily allowance horizon',
                onTap: () async {
                  Navigator.pop(ctx);
                  await SpendingPlannerService.setPrimaryAnchor(target.id);
                  _loadData();
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.edit_outlined,
                iconColor: cs.primary,
                iconBgColor: cs.primary.withValues(alpha: 0.12),
                title: l10n.isIndonesian ? 'Ubah Target' : 'Edit Target',
                subtitle: l10n.isIndonesian ? 'Ubah nama, estimasi nominal & tanggal' : 'Edit name, amount & date',
                onTap: () {
                  Navigator.pop(ctx);
                  _showAddEditTargetModal(context, targetToEdit: target);
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.delete_outline_rounded,
                iconColor: const Color(0xFFEF4444),
                iconBgColor: const Color(0xFFEF4444).withValues(alpha: 0.12),
                title: l10n.isIndonesian ? 'Hapus Target' : 'Delete Target',
                titleColor: const Color(0xFFEF4444),
                subtitle: l10n.isIndonesian ? 'Hapus target pemasukan ini dari siklus' : 'Remove income target from cycle',
                onTap: () async {
                  Navigator.pop(ctx);
                  await SpendingPlannerService.deleteTarget(target.id);
                  _loadData();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(14.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(7.w),
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(9.r),
              ),
              child: Icon(icon, color: iconColor, size: 18.sp),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                      color: titleColor ?? cs.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...[
                    SizedBox(height: 2.h),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 10.5.sp,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18.sp, color: cs.onSurfaceVariant.withValues(alpha: 0.35)),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Tab 2: Komitmen & Tagihan (Outflows)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildOutflowsTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Helper explanation banner
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          margin: EdgeInsets.only(bottom: 10.h),
          decoration: BoxDecoration(
            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, size: 14.sp, color: const Color(0xFFEF4444)),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  l10n.isIndonesian
                      ? 'Tagihan aktif otomatis dipotong dari dana fleksibel agar uang pembayaran tidak terpakai belanja.'
                      : 'Planned bills are protected and deducted upfront from your daily allowance pool.',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: cs.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.isIndonesian ? 'Daftar Tagihan & Komitmen' : 'Scheduled Bills & Commitments',
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.bold,
                color: cs.onSurface,
              ),
            ),
            TextButton.icon(
              onPressed: () => _showAddEditExpenseModal(context),
              icon: Icon(Icons.add_circle_outline_rounded, size: 16.sp),
              label: Text(
                l10n.isIndonesian ? 'Tambah' : 'Add',
                style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w600),
              ),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        SizedBox(height: 8.h),
        if (_plannedExpenses.isEmpty)
          _buildEmptyTabState(
            icon: Icons.receipt_long_outlined,
            title: l10n.isIndonesian ? 'Belum ada tagihan terencana' : 'No planned commitments yet',
            subtitle: l10n.isIndonesian
                ? 'Catat tagihan rutin (Wifi, Kost, Listrik) atau rencana belanja agar tidak mengganggu jatah harian.'
                : 'Track upcoming bills (Wifi, Rent, Utility) to protect your daily allowance.',
            buttonText: l10n.isIndonesian ? '+ Tambah Tagihan' : '+ Add Bill',
            onTap: () => _showAddEditExpenseModal(context),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _plannedExpenses.length,
            separatorBuilder: (_, __) => SizedBox(height: 8.h),
            itemBuilder: (context, index) {
              final expense = _plannedExpenses[index];
              return _buildExpenseItemCard(context, expense);
            },
          ),
      ],
    );
  }

  Widget _buildExpenseItemCard(BuildContext context, PlannedExpense expense) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    final now = DateTime.now();
    final cycleStart = _currentCycleStart;
    final isPaid = expense.isPaidInCycle(
      cycleStart: cycleStart,
      referenceDate: now,
    );
    final nextOccur = expense.getNextOccurrenceInCycle(
      now,
      cycleStart: cycleStart,
    );
    final formattedNext = nextOccur != null
        ? DateFormat('d MMM yyyy', l10n.dateLocaleCode).format(nextOccur)
        : (l10n.isIndonesian ? 'Sudah lewat' : 'Passed');
    final formattedAmount = CurrencyFormatter.format(expense.amount.toStringAsFixed(0));

    final String scheduleText = expense.isRepeat
        ? (l10n.isIndonesian ? 'Tiap tgl ${expense.dayOfMonth} • $formattedNext' : 'Monthly ${expense.dayOfMonth}th • $formattedNext')
        : expense.isInterval
            ? (l10n.isIndonesian ? 'Tiap ${expense.intervalDays ?? 28} hr • $formattedNext' : 'Every ${expense.intervalDays ?? 28} d • $formattedNext')
            : (l10n.isIndonesian ? 'Tempo: $formattedNext' : 'Due: $formattedNext');

    return SakuCard(
      margin: EdgeInsets.zero,
      borderRadius: 16,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      onTap: () => _showExpenseOptionsBottomSheet(context, expense),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Checkbox / Paid Indicator Button
          InkWell(
            onTap: () => _handleTogglePaidExpense(context, expense),
            borderRadius: BorderRadius.circular(10.r),
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: isPaid
                    ? const Color(0xFF10B981).withValues(alpha: isDark ? 0.2 : 0.1)
                    : (isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(
                  color: isPaid
                      ? const Color(0xFF10B981).withValues(alpha: 0.3)
                      : cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.3),
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                isPaid ? Icons.check_circle_rounded : Icons.receipt_long_outlined,
                color: isPaid ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                size: 19.sp,
              ),
            ),
          ),
          SizedBox(width: 8.w),

          // 2. Main Details (Title & Schedule)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Line 1: Title with Status Badges (Notification / Lunas)
                Wrap(
                  spacing: 5.w,
                  runSpacing: 2.h,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      expense.title,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: expense.isEnabled
                            ? (isPaid ? cs.onSurfaceVariant : cs.onSurface)
                            : cs.onSurfaceVariant.withValues(alpha: 0.5),
                        decoration: isPaid ? TextDecoration.lineThrough : null,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (expense.remindNotification)
                      Icon(
                        Icons.notifications_active_outlined,
                        size: 11.5.sp,
                        color: cs.primary.withValues(alpha: 0.85),
                      ),
                    if (isPaid)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(4.r),
                        ),
                        child: Text(
                          expense.paidDate != null
                              ? '${l10n.isIndonesian ? 'Lunas' : 'Paid'} • ${DateFormat('d MMM', l10n.dateLocaleCode).format(expense.paidDate!)}'
                              : (l10n.isIndonesian ? 'Lunas' : 'Paid'),
                          style: TextStyle(
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 3.h),
                // Line 2: Schedule & Date (Full width, zero truncation)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 10.5.sp,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                    SizedBox(width: 4.w),
                    Expanded(
                      child: Text(
                        scheduleText,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w500,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                        ),
                        softWrap: true,
                        maxLines: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: 6.w),

          // 3. Trailing (Amount & Quick Actions)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '-Rp $formattedAmount',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w800,
                  color: expense.isEnabled
                      ? (isPaid ? cs.onSurfaceVariant.withValues(alpha: 0.5) : const Color(0xFFDC2626))
                      : cs.onSurfaceVariant.withValues(alpha: 0.4),
                  letterSpacing: -0.2,
                ),
              ),
              SizedBox(height: 2.h),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 22.h,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Switch.adaptive(
                        value: expense.isEnabled,
                        activeThumbColor: const Color(0xFFEF4444),
                        activeTrackColor: const Color(0xFFEF4444).withValues(alpha: 0.4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (val) async {
                          await SpendingPlannerService.togglePlannedExpense(expense.id, val);
                          _loadData();
                        },
                      ),
                    ),
                  ),
                  SizedBox(width: 4.w),
                  InkWell(
                    onTap: () => _showExpenseOptionsBottomSheet(context, expense),
                    borderRadius: BorderRadius.circular(6.r),
                    child: Padding(
                      padding: EdgeInsets.all(4.w),
                      child: Icon(
                        Icons.more_horiz_rounded,
                        size: 18.sp,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showExpenseOptionsBottomSheet(BuildContext context, PlannedExpense expense) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final isPaid = expense.isPaidInCycle(
      cycleStart: _currentCycleStart,
      referenceDate: DateTime.now(),
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 20.h),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                expense.title,
                style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                softWrap: true,
              ),
              SizedBox(height: 12.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.check_circle_outline_rounded,
                iconColor: const Color(0xFF10B981),
                iconBgColor: const Color(0xFF10B981).withValues(alpha: 0.15),
                title: isPaid
                    ? (l10n.isIndonesian ? 'Batalkan Status Lunas' : 'Cancel Paid Status')
                    : (l10n.isIndonesian ? 'Bayar & Tandai Lunas' : 'Pay & Mark as Paid'),
                subtitle: isPaid
                    ? (l10n.isIndonesian ? 'Hapus transaksi pengeluaran & pulihkan saldo dompet' : 'Delete expense transaction & restore wallet balance')
                    : (l10n.isIndonesian ? 'Pilih dompet & catat transaksi pengeluaran' : 'Select wallet & record expense transaction'),
                onTap: () {
                  Navigator.pop(ctx);
                  _handleTogglePaidExpense(context, expense);
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: expense.remindNotification ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
                iconColor: cs.primary,
                iconBgColor: cs.primary.withValues(alpha: 0.12),
                title: expense.remindNotification
                    ? (l10n.isIndonesian ? 'Matikan Notifikasi' : 'Turn Off Reminder')
                    : (l10n.isIndonesian ? 'Aktifkan Notifikasi' : 'Turn On Reminder'),
                subtitle: expense.remindNotification
                    ? (l10n.isIndonesian ? 'Jangan kirim notifikasi saat jatuh tempo' : 'Do not send notification on due date')
                    : (l10n.isIndonesian ? 'Kirim notifikasi pengingat saat jatuh tempo' : 'Send reminder notification on due date'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final updated = expense.copyWith(remindNotification: !expense.remindNotification);
                  await SpendingPlannerService.savePlannedExpense(updated);
                  _loadData();
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.edit_outlined,
                iconColor: cs.primary,
                iconBgColor: cs.primary.withValues(alpha: 0.12),
                title: l10n.isIndonesian ? 'Ubah Tagihan' : 'Edit Bill',
                subtitle: l10n.isIndonesian ? 'Ubah nama, nominal & tanggal jatuh tempo' : 'Edit name, amount & due date',
                onTap: () {
                  Navigator.pop(ctx);
                  _showAddEditExpenseModal(context, expenseToEdit: expense);
                },
              ),
              SizedBox(height: 8.h),
              _buildOptionTile(
                context: ctx,
                icon: Icons.delete_outline_rounded,
                iconColor: const Color(0xFFEF4444),
                iconBgColor: const Color(0xFFEF4444).withValues(alpha: 0.12),
                title: l10n.isIndonesian ? 'Hapus Tagihan' : 'Delete Bill',
                titleColor: const Color(0xFFEF4444),
                subtitle: l10n.isIndonesian ? 'Hapus komitmen tagihan ini' : 'Remove this planned commitment',
                onTap: () async {
                  Navigator.pop(ctx);
                  await SpendingPlannerService.deletePlannedExpense(expense.id);
                  _loadData();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Inflow Claim & Transaction Tracking Engine
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _handleToggleReceivedTarget(BuildContext context, FinancialTarget target) async {
    final isReceived = target.isReceivedInCycle(
      cycleStart: _currentCycleStart,
      referenceDate: DateTime.now(),
    );
    final bool success;
    if (!isReceived) {
      success = await InflowClaimModal.show(context, target);
    } else {
      success = await InflowClaimModal.showUnclaimConfirmation(context, target);
    }
    if (success && mounted) {
      await _loadData();
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Bill Payment & Transaction Tracking Engine
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _handleTogglePaidExpense(BuildContext context, PlannedExpense expense) async {
    final isPaid = expense.isPaidInCycle(
      cycleStart: _currentCycleStart,
      referenceDate: DateTime.now(),
    );
    final bool success;
    if (!isPaid) {
      success = await BillPaymentModal.show(context, expense);
    } else {
      success = await BillPaymentModal.showUnmarkConfirmation(context, expense);
    }
    if (success && mounted) {
      await _loadData();
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Tab 3: Timeline Simulasi Arus Kas
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildTimelineTab(BuildContext context, RunwayCalculationResult calculation) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    if (calculation.timelineEvents.isEmpty) {
      return _buildEmptyTabState(
        icon: Icons.timeline_rounded,
        title: l10n.isIndonesian ? 'Simulasi belum aktif' : 'Simulation not active',
        subtitle: l10n.isIndonesian
            ? 'Atur target pemasukan untuk melihat proyeksi pergerakan saldo.'
            : 'Set targets to view cashflow projection.',
        buttonText: l10n.isIndonesian ? '+ Atur Target' : '+ Set Target',
        onTap: () => _showAddEditTargetModal(context),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Helper explanation banner
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          margin: EdgeInsets.only(bottom: 10.h),
          decoration: BoxDecoration(
            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.timeline_rounded, size: 14.sp, color: cs.primary),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  l10n.isIndonesian
                      ? 'Simulasi perkiraan sisa saldo Anda dari hari ke hari setelah dikurangi jatah harian & tagihan.'
                      : 'Daily projected cash balance progression until your next cycle payday.',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: cs.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        Text(
          l10n.isIndonesian ? 'Proyeksi Alur Kas Siklus Ini' : 'Cycle Cashflow Projection',
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.bold,
            color: cs.onSurface,
          ),
        ),
        SizedBox(height: 10.h),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: calculation.timelineEvents.length,
          itemBuilder: (context, index) {
            final ev = calculation.timelineEvents[index];
            final isLast = index == calculation.timelineEvents.length - 1;
            return _buildTimelineItem(context, ev, isLast);
          },
        ),
      ],
    );
  }

  Widget _buildTimelineItem(BuildContext context, RunwayTimelineEvent ev, bool isLast) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    final formattedDate = DateFormat('d MMM', l10n.dateLocaleCode).format(ev.date);
    final formattedAmt = CurrencyFormatter.format(ev.amount.toStringAsFixed(0));
    final formattedProj = CurrencyFormatter.format(ev.projectedBalance.toStringAsFixed(0));

    Color nodeColor;
    IconData nodeIcon;

    if (ev.isAnchor) {
      nodeColor = Colors.amber;
      nodeIcon = Icons.flag_rounded;
    } else if (ev.isIncome) {
      nodeColor = const Color(0xFF10B981);
      nodeIcon = Icons.arrow_downward_rounded;
    } else {
      nodeColor = const Color(0xFFEF4444);
      nodeIcon = Icons.arrow_upward_rounded;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date Column
          SizedBox(
            width: 48.w,
            child: Text(
              formattedDate,
              style: TextStyle(
                fontSize: 11.5.sp,
                fontWeight: FontWeight.bold,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          // Node & Line
          Column(
            children: [
              Container(
                width: 24.w,
                height: 24.w,
                decoration: BoxDecoration(
                  color: nodeColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(color: nodeColor, width: 2),
                ),
                alignment: Alignment.center,
                child: Icon(nodeIcon, size: 12.sp, color: nodeColor),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
          SizedBox(width: 12.w),
          // Details Card
          Expanded(
            child: Container(
              margin: EdgeInsets.only(bottom: 12.h),
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(
                  color: ev.isAnchor ? Colors.amber.withValues(alpha: 0.3) : cs.outlineVariant.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Left column: Title & Note
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          ev.title,
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          ev.note,
                          style: TextStyle(
                            fontSize: 10.sp,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),
                  // Right column: Amount Mutation & Projected Balance Badge
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (ev.amount > 0) ...[
                        Text(
                          ev.isIncome ? '+Rp $formattedAmt' : '-Rp $formattedAmt',
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.bold,
                            color: nodeColor,
                          ),
                          maxLines: 1,
                        ),
                        SizedBox(height: 2.h),
                      ],
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(6.r),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: 0.3),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          'Saldo: Rp $formattedProj',
                          style: TextStyle(
                            fontSize: 9.5.sp,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTabState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonText,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 24.h, horizontal: 16.w),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36.sp, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
          SizedBox(height: 10.h),
          Text(
            title,
            style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
          ),
          SizedBox(height: 4.h),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.sp,
              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
              height: 1.3,
            ),
          ),
          SizedBox(height: 12.h),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: cs.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.r)),
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
            ),
            child: Text(buttonText, style: TextStyle(fontSize: 11.5.sp, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 7-Column Day Picker Bottom Sheet (1..31 with quick select chips)
  // ═══════════════════════════════════════════════════════════════════════════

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

          final quickDays = [1, 10, 15, 20, 25, 27, 30];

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
                          } else if (d == 25 || d == 27) {
                            label = l10n.isIndonesian ? 'Tgl $d (Gajian)' : 'Day $d (Payday)';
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
                                color: cs.onSurfaceVariant,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Confirm Button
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
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                        ),
                        child: Text(
                          l10n.confirmDaySelection(tempDay),
                          style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // Add / Edit Target Bottom Sheet (Income / Payday)
  // ═══════════════════════════════════════════════════════════════════════════

  void _showAddEditTargetModal(BuildContext context, {FinancialTarget? targetToEdit}) {
    final isEditing = targetToEdit != null;
    final titleController = TextEditingController(text: targetToEdit?.title ?? '');
    final initialAmountStr = targetToEdit != null && targetToEdit.amount > 0
        ? CurrencyFormatter.format(targetToEdit.amount.toStringAsFixed(0))
        : '';
    final amountController = TextEditingController(text: initialAmountStr);
    FinancialTargetType selectedType = targetToEdit?.type ?? FinancialTargetType.repeat;
    int selectedDayOfMonth = targetToEdit?.dayOfMonth ?? 27;
    final intervalDaysController = TextEditingController(
      text: (targetToEdit?.intervalDays ?? 28).toString(),
    );
    DateTime selectedIntervalStartDate = targetToEdit?.startDate ?? DateTime.now();
    DateTime selectedSpecificDate = targetToEdit?.specificDate ?? DateTime.now().add(const Duration(days: 14));
    bool isAnchor = targetToEdit?.isPrimaryAnchor ?? (_targets.isEmpty);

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
                        width: 40.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          child: Icon(
                            isEditing ? Icons.edit_calendar_rounded : Icons.add_alarm_rounded,
                            color: cs.primary,
                            size: 20.sp,
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEditing
                                    ? (l10n.isIndonesian ? 'Ubah Target Pemasukan' : 'Edit Income Target')
                                    : (l10n.isIndonesian ? 'Tambah Target Pemasukan' : 'Add Income Target'),
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 1.h),
                              Text(
                                l10n.targetScheduleSub,
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 20.sp, color: cs.onSurfaceVariant),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    SizedBox(height: 14.h),

                    // Title Field
                    Text(
                      l10n.isIndonesian ? 'Nama Target / Sumber Pemasukan' : 'Target / Source Name',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 5.h),
                    TextField(
                      controller: titleController,
                      style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: l10n.isIndonesian ? 'Misal: Akhir Bulan / Gajian, Bonus' : 'e.g. Salary, Freelance',
                        hintStyle: TextStyle(
                          fontSize: 12.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                          fontWeight: FontWeight.normal,
                        ),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(left: 12.w, right: 8.w),
                          child: Icon(
                            Icons.label_outline_rounded,
                            size: 19.sp,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Amount Field
                    Text(
                      l10n.isIndonesian ? 'Estimasi Nominal (Opsional)' : 'Estimated Amount (Optional)',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 5.h),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (val) {
                        final clean = val.replaceAll('.', '').replaceAll(',', '');
                        if (clean.isNotEmpty) {
                          final formatted = CurrencyFormatter.format(clean);
                          if (formatted != val) {
                            amountController.value = TextEditingValue(
                              text: formatted,
                              selection: TextSelection.collapsed(offset: formatted.length),
                            );
                          }
                        }
                      },
                      style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: '1.000.000',
                        hintStyle: TextStyle(
                          fontSize: 12.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                          fontWeight: FontWeight.normal,
                        ),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(left: 10.w, right: 8.w),
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                            decoration: BoxDecoration(
                              color: isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Text(
                              'Rp',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.bold,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Type Selector Cards (Bulanan vs Tiap N Hari vs Satu Kali)
                    Text(
                      l10n.selectCycleType,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 6.h),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCycleOptionCard(
                            isSelected: selectedType == FinancialTargetType.repeat,
                            icon: Icons.repeat_rounded,
                            title: l10n.isIndonesian ? 'Rutin Bulanan' : 'Monthly',
                            subtitle: l10n.isIndonesian ? 'Tgl tetap' : 'Fixed date',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = FinancialTargetType.repeat),
                            isDark: isDark,
                            cs: cs,
                          ),
                          SizedBox(width: 8.w),
                          _buildCycleOptionCard(
                            isSelected: selectedType == FinancialTargetType.interval,
                            icon: Icons.timelapse_rounded,
                            title: l10n.isIndonesian ? 'Tiap N Hari' : 'Interval Days',
                            subtitle: l10n.isIndonesian ? 'Siklus hari' : 'Day interval',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = FinancialTargetType.interval),
                            isDark: isDark,
                            cs: cs,
                          ),
                          SizedBox(width: 8.w),
                          _buildCycleOptionCard(
                            isSelected: selectedType == FinancialTargetType.once,
                            icon: Icons.event_available_rounded,
                            title: l10n.isIndonesian ? 'Sekali Saja' : 'One Time',
                            subtitle: l10n.isIndonesian ? '1x terjadwal' : 'Single event',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = FinancialTargetType.once),
                            isDark: isDark,
                            cs: cs,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Date / Day / Interval Selector
                    if (selectedType == FinancialTargetType.repeat) ...[
                      Text(
                        l10n.selectMonthlyDateTitle,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      InkWell(
                        onTap: () {
                          _showDayPickerBottomSheet(
                            ctx,
                            selectedDayOfMonth,
                            (newDay) => setSheetState(() => selectedDayOfMonth = newDay),
                          );
                        },
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.event_repeat_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.everyMonthDay(selectedDayOfMonth),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ] else if (selectedType == FinancialTargetType.interval) ...[
                      // Custom Interval Days Field
                      Text(
                        l10n.isIndonesian ? 'Jarak Siklus (Jumlah Hari)' : 'Cycle Interval (Number of Days)',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      TextField(
                        controller: intervalDaysController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                        decoration: InputDecoration(
                          hintText: l10n.isIndonesian ? 'Ketik jumlah hari (misal 10, 14, 28, 45)' : 'Enter number of days (e.g. 10, 14, 28, 45)',
                          hintStyle: TextStyle(
                            fontSize: 12.5.sp,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                            fontWeight: FontWeight.normal,
                          ),
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 12.w, right: 8.w),
                            child: Icon(
                              Icons.timelapse_rounded,
                              size: 19.sp,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                          suffixIcon: Padding(
                            padding: EdgeInsets.only(right: 12.w),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                              decoration: BoxDecoration(
                                color: isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6.r),
                              ),
                              child: Text(
                                l10n.isIndonesian ? 'Hari' : 'Days',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                          filled: true,
                          fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: cs.primary, width: 1.5),
                          ),
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        l10n.isIndonesian ? 'Tanggal Awal Siklus Terakhir' : 'Base/Start Date for Cycle',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedIntervalStartDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                            locale: Locale(l10n.dateLocaleCode),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedIntervalStartDate = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.start_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEEE, d MMMM yyyy', l10n.dateLocaleCode).format(selectedIntervalStartDate),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Text(
                        l10n.selectScheduledDate,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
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
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.event_note_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEEE, d MMMM yyyy', l10n.dateLocaleCode).format(selectedSpecificDate),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: 12.h),

                    // Primary Anchor Switch
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                      ),
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          l10n.isIndonesian ? 'Jadikan Siklus Utama (Anchor)' : 'Set as Primary Cycle Anchor',
                          style: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                        ),
                        subtitle: Text(
                          l10n.isIndonesian
                              ? 'Patokan horizon batas belanja harian aman.'
                              : 'Daily allowance calculates survival until this date.',
                          style: TextStyle(fontSize: 10.sp, color: cs.onSurfaceVariant.withValues(alpha: 0.75)),
                        ),
                        value: isAnchor,
                        activeThumbColor: cs.primary,
                        activeTrackColor: cs.primary.withValues(alpha: 0.4),
                        onChanged: (val) => setSheetState(() => isAnchor = val),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              side: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.4) : const Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            ),
                            child: Text(
                              l10n.cancel,
                              style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              final title = titleController.text.trim();
                              if (title.isEmpty) return;
                              final parsedAmount = double.tryParse(amountController.text.replaceAll('.', '').replaceAll(',', '')) ?? 0.0;
                              final parsedInterval = int.tryParse(intervalDaysController.text.trim()) ?? 28;
                              final validIntervalDays = parsedInterval > 0 ? parsedInterval : 28;

                              final newTarget = FinancialTarget(
                                id: isEditing ? targetToEdit.id : DateTime.now().millisecondsSinceEpoch.toString(),
                                title: title,
                                amount: parsedAmount,
                                type: selectedType,
                                dayOfMonth: selectedType == FinancialTargetType.repeat ? selectedDayOfMonth : null,
                                specificDate: selectedType == FinancialTargetType.once ? selectedSpecificDate : null,
                                intervalDays: selectedType == FinancialTargetType.interval ? validIntervalDays : null,
                                startDate: selectedType == FinancialTargetType.interval ? selectedIntervalStartDate : null,
                                isPrimaryAnchor: isAnchor,
                                isEnabled: isEditing ? targetToEdit.isEnabled : true,
                                isReceived: isEditing ? targetToEdit.isReceived : false,
                                receivedTransactionId: isEditing ? targetToEdit.receivedTransactionId : null,
                                receivedWalletId: isEditing ? targetToEdit.receivedWalletId : null,
                                receivedDate: isEditing ? targetToEdit.receivedDate : null,
                                createdAt: isEditing ? targetToEdit.createdAt : DateTime.now(),
                              );

                              await SpendingPlannerService.saveTarget(newTarget);
                              if (ctx.mounted) {
                                Navigator.pop(sheetCtx);
                                _loadData();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              elevation: 0,
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            ),
                            child: Text(
                              isEditing
                                  ? (l10n.isIndonesian ? 'Simpan Perubahan' : 'Save Changes')
                                  : (l10n.isIndonesian ? 'Tambah Target' : 'Add Target'),
                              style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.bold),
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

  Widget _buildCycleOptionCard({
    required bool isSelected,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color activeColor,
    required VoidCallback onTap,
    required bool isDark,
    required ColorScheme cs,
  }) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12.r),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 6.w),
          decoration: BoxDecoration(
            color: isSelected
                ? activeColor.withValues(alpha: isDark ? 0.2 : 0.08)
                : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: isSelected
                  ? activeColor
                  : (isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20.sp,
                color: isSelected ? activeColor : cs.onSurfaceVariant,
              ),
              SizedBox(height: 4.h),
              Text(
                title,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? activeColor : cs.onSurface,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: 1.h),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 9.sp,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Add / Edit Expense Bottom Sheet (Bills / Commitments)
  // ═══════════════════════════════════════════════════════════════════════════

  void _showAddEditExpenseModal(BuildContext context, {PlannedExpense? expenseToEdit}) {
    final isEditing = expenseToEdit != null;
    final titleController = TextEditingController(text: expenseToEdit?.title ?? '');
    final initialAmountStr = expenseToEdit != null && expenseToEdit.amount > 0
        ? CurrencyFormatter.format(expenseToEdit.amount.toStringAsFixed(0))
        : '';
    final amountController = TextEditingController(text: initialAmountStr);
    PlannedExpenseType selectedType = expenseToEdit?.type ?? PlannedExpenseType.repeat;
    int selectedDayOfMonth = expenseToEdit?.dayOfMonth ?? 10;
    final intervalDaysController = TextEditingController(
      text: (expenseToEdit?.intervalDays ?? 28).toString(),
    );
    DateTime selectedIntervalStartDate = expenseToEdit?.startDate ?? DateTime.now();
    DateTime selectedSpecificDate = expenseToEdit?.specificDate ?? DateTime.now().add(const Duration(days: 7));
    bool remindNotification = expenseToEdit?.remindNotification ?? false;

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
                        width: 40.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.r),
                          ),
                          child: Icon(
                            isEditing ? Icons.edit_note_rounded : Icons.receipt_long_rounded,
                            color: cs.primary,
                            size: 20.sp,
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEditing
                                    ? (l10n.isIndonesian ? 'Ubah Tagihan Terjadwal' : 'Edit Scheduled Bill')
                                    : (l10n.isIndonesian ? 'Tambah Tagihan Terjadwal' : 'Add Scheduled Bill'),
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 1.h),
                              Text(
                                l10n.isIndonesian
                                    ? 'Tagihan akan mengurangi dana belanja fleksibel harian.'
                                    : 'Bills will be deducted to protect your daily limit.',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 20.sp, color: cs.onSurfaceVariant),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    SizedBox(height: 14.h),

                    // Title Field
                    Text(
                      l10n.isIndonesian ? 'Nama Tagihan / Rencana Belanja' : 'Bill Name / Planned Purchase',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 5.h),
                    TextField(
                      controller: titleController,
                      style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: l10n.isIndonesian ? 'Misal: Wifi Indihome, Kost, Listrik' : 'e.g. Wifi, Rent, Electricity',
                        hintStyle: TextStyle(
                          fontSize: 12.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                          fontWeight: FontWeight.normal,
                        ),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(left: 12.w, right: 8.w),
                          child: Icon(
                            Icons.receipt_outlined,
                            size: 19.sp,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Amount Field
                    Text(
                      l10n.isIndonesian ? 'Nominal Tagihan' : 'Bill Amount',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 5.h),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (val) {
                        final clean = val.replaceAll('.', '').replaceAll(',', '');
                        if (clean.isNotEmpty) {
                          final formatted = CurrencyFormatter.format(clean);
                          if (formatted != val) {
                            amountController.value = TextEditingValue(
                              text: formatted,
                              selection: TextSelection.collapsed(offset: formatted.length),
                            );
                          }
                        }
                      },
                      style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: '350.000',
                        hintStyle: TextStyle(
                          fontSize: 12.5.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                          fontWeight: FontWeight.normal,
                        ),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(left: 10.w, right: 8.w),
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                            decoration: BoxDecoration(
                              color: isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Text(
                              'Rp',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.bold,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Type Selector Cards (Bulanan vs Tiap N Hari vs Satu Kali)
                    Text(
                      l10n.selectCycleType,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                    SizedBox(height: 6.h),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCycleOptionCard(
                            isSelected: selectedType == PlannedExpenseType.repeat,
                            icon: Icons.repeat_rounded,
                            title: l10n.isIndonesian ? 'Rutin Bulanan' : 'Monthly Bill',
                            subtitle: l10n.isIndonesian ? 'Tgl tetap' : 'Fixed date',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = PlannedExpenseType.repeat),
                            isDark: isDark,
                            cs: cs,
                          ),
                          SizedBox(width: 8.w),
                          _buildCycleOptionCard(
                            isSelected: selectedType == PlannedExpenseType.interval,
                            icon: Icons.timelapse_rounded,
                            title: l10n.isIndonesian ? 'Tiap N Hari' : 'Interval Days',
                            subtitle: l10n.isIndonesian ? 'Siklus hari' : 'Day interval',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = PlannedExpenseType.interval),
                            isDark: isDark,
                            cs: cs,
                          ),
                          SizedBox(width: 8.w),
                          _buildCycleOptionCard(
                            isSelected: selectedType == PlannedExpenseType.once,
                            icon: Icons.shopping_bag_outlined,
                            title: l10n.isIndonesian ? 'Sekali Saja' : 'One Time',
                            subtitle: l10n.isIndonesian ? '1x belanja' : 'Single buy',
                            activeColor: cs.primary,
                            onTap: () => setSheetState(() => selectedType = PlannedExpenseType.once),
                            isDark: isDark,
                            cs: cs,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // Date / Day / Interval Selector
                    if (selectedType == PlannedExpenseType.repeat) ...[
                      Text(
                        l10n.selectMonthlyDateTitle,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      InkWell(
                        onTap: () {
                          _showDayPickerBottomSheet(
                            ctx,
                            selectedDayOfMonth,
                            (newDay) => setSheetState(() => selectedDayOfMonth = newDay),
                          );
                        },
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.event_repeat_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.everyMonthDay(selectedDayOfMonth),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ] else if (selectedType == PlannedExpenseType.interval) ...[
                      // Custom Interval Days Field
                      Text(
                        l10n.isIndonesian ? 'Jarak Siklus (Jumlah Hari)' : 'Cycle Interval (Number of Days)',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      TextField(
                        controller: intervalDaysController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                        decoration: InputDecoration(
                          hintText: l10n.isIndonesian ? 'Ketik jumlah hari (misal 7, 14, 28, 45)' : 'Enter number of days (e.g. 7, 14, 28, 45)',
                          hintStyle: TextStyle(
                            fontSize: 12.5.sp,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                            fontWeight: FontWeight.normal,
                          ),
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 12.w, right: 8.w),
                            child: Icon(
                              Icons.timelapse_rounded,
                              size: 19.sp,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                          suffixIcon: Padding(
                            padding: EdgeInsets.only(right: 12.w),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                              decoration: BoxDecoration(
                                color: isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6.r),
                              ),
                              child: Text(
                                l10n.isIndonesian ? 'Hari' : 'Days',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                          filled: true,
                          fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(color: cs.primary, width: 1.5),
                          ),
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        l10n.isIndonesian ? 'Tanggal Awal Siklus Terakhir' : 'Base/Start Date for Cycle',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedIntervalStartDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                            locale: Locale(l10n.dateLocaleCode),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedIntervalStartDate = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.start_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEEE, d MMMM yyyy', l10n.dateLocaleCode).format(selectedIntervalStartDate),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Text(
                        l10n.selectScheduledDate,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                      SizedBox(height: 5.h),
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
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                          decoration: BoxDecoration(
                            color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(Icons.event_note_rounded, size: 18.sp, color: cs.primary),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('EEEE, d MMMM yyyy', l10n.dateLocaleCode).format(selectedSpecificDate),
                                      style: TextStyle(
                                        fontSize: 13.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    Text(
                                      l10n.tapToChangeDate,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.calendar_month_rounded, size: 18.sp, color: cs.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: 14.h),

                    // Reminder Notification Option Card
                    InkWell(
                      onTap: () {
                        setSheetState(() => remindNotification = !remindNotification);
                      },
                      borderRadius: BorderRadius.circular(14.r),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
                        decoration: BoxDecoration(
                          color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: remindNotification
                                ? cs.primary.withValues(alpha: 0.35)
                                : (isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE2E8F0)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(7.w),
                              decoration: BoxDecoration(
                                color: remindNotification
                                    ? cs.primary.withValues(alpha: 0.12)
                                    : (isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(9.r),
                              ),
                              child: Icon(
                                remindNotification ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                                size: 19.sp,
                                color: remindNotification ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.6),
                              ),
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.isIndonesian ? 'Pengingat Notifikasi' : 'Reminder Notification',
                                    style: TextStyle(
                                      fontSize: 13.sp,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: 1.h),
                                  Text(
                                    remindNotification
                                        ? (l10n.isIndonesian
                                            ? 'Kirim notifikasi saat tanggal jatuh tempo'
                                            : 'Alert on scheduled due date')
                                        : (l10n.isIndonesian
                                            ? 'Tanpa notifikasi pengingat'
                                            : 'No reminder notification'),
                                    style: TextStyle(
                                      fontSize: 10.5.sp,
                                      color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 24.h,
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: Switch.adaptive(
                                  value: remindNotification,
                                  activeThumbColor: cs.primary,
                                  activeTrackColor: cs.primary.withValues(alpha: 0.4),
                                  onChanged: (val) {
                                    setSheetState(() => remindNotification = val);
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              side: BorderSide(color: isDark ? cs.outlineVariant.withValues(alpha: 0.4) : const Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            ),
                            child: Text(
                              l10n.cancel,
                              style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.w600, color: cs.onSurface),
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              final title = titleController.text.trim();
                              if (title.isEmpty) return;
                              final parsedAmount = double.tryParse(amountController.text.replaceAll('.', '').replaceAll(',', '')) ?? 0.0;
                              final parsedInterval = int.tryParse(intervalDaysController.text.trim()) ?? 28;
                              final validIntervalDays = parsedInterval > 0 ? parsedInterval : 28;

                              final exp = PlannedExpense(
                                id: isEditing ? expenseToEdit.id : DateTime.now().millisecondsSinceEpoch.toString(),
                                title: title,
                                amount: parsedAmount,
                                type: selectedType,
                                dayOfMonth: selectedType == PlannedExpenseType.repeat ? selectedDayOfMonth : null,
                                specificDate: selectedType == PlannedExpenseType.once ? selectedSpecificDate : null,
                                intervalDays: selectedType == PlannedExpenseType.interval ? validIntervalDays : null,
                                startDate: selectedType == PlannedExpenseType.interval ? selectedIntervalStartDate : null,
                                isPaid: expenseToEdit?.isPaid ?? false,
                                isEnabled: expenseToEdit?.isEnabled ?? true,
                                remindNotification: remindNotification,
                                paidTransactionId: expenseToEdit?.paidTransactionId,
                                paidWalletId: expenseToEdit?.paidWalletId,
                                paidDate: expenseToEdit?.paidDate,
                                createdAt: expenseToEdit?.createdAt ?? DateTime.now(),
                              );

                              await SpendingPlannerService.savePlannedExpense(exp);
                              if (ctx.mounted) {
                                Navigator.pop(sheetCtx);
                                _loadData();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              elevation: 0,
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                            ),
                            child: Text(
                              isEditing
                                  ? (l10n.isIndonesian ? 'Simpan Perubahan' : 'Save Changes')
                                  : (l10n.isIndonesian ? 'Simpan Tagihan' : 'Save Bill'),
                              style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.bold),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // Comprehensive Guide & Explanation Bottom Sheet
  // ═══════════════════════════════════════════════════════════════════════════

  void _showExplanationBottomSheet(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20.w, 14.h, 20.w, 8.h),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 44.w,
                      height: 4.h,
                      decoration: BoxDecoration(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  ),
                  SizedBox(height: 14.h),
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Icon(Icons.menu_book_rounded, color: cs.primary, size: 20.sp),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.isIndonesian ? 'Panduan Runway Kas & Siklus' : 'Cash Runway & Cycle Guide',
                              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                            ),
                            Text(
                              l10n.isIndonesian ? 'Cara kerja, penjelasan tab, & tips penggunaan' : 'How it works, tab breakdown & tips',
                              style: TextStyle(fontSize: 11.sp, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.2)),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 24.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Section 1: Konsep Utama
                    _buildGuideSection(
                      context,
                      icon: Icons.verified_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: l10n.isIndonesian ? 'Batas Belanja Harian Aman' : 'Safe Daily Spending Limit',
                      content: l10n.isIndonesian
                          ? 'Batas belanja harian dihitung secara otomatis agar saldo kas Anda bertahan cukup sampai tanggal gajian utama (Anchor) berikutnya tiba, tanpa mengalami defisit di akhir bulan.'
                          : 'Daily allowance is computed automatically so your available cash lasts until your next primary anchor payday.',
                    ),
                    SizedBox(height: 14.h),

                    // Section 2: Tab Inflows
                    _buildGuideSection(
                      context,
                      icon: Icons.calendar_today_rounded,
                      iconColor: cs.primary,
                      title: l10n.isIndonesian ? '1. Pemasukan (Inflows) & Anchor Utama' : '1. Inflows & Primary Anchor',
                      content: l10n.isIndonesian
                          ? '• Siklus Utama (Anchor): Patokan batas akhir siklus Anda (misal gajian tgl 27).\n'
                            '• Multi-Pemasukan: Jika Anda memiliki gajian kedua (misal proyekan tgl 10 sebesar 500k), sistem secara cerdas menggabungkan uang tersebut ke dalam kolam kas siklus hingga tgl 27, sehingga Anda tahu persis batas belanja harian yang proporsional.'
                          : '• Primary Anchor: The milestone date for your cycle horizon (e.g. 27th).\n'
                            '• Multi-Inflows: Intermediate paydays (e.g. 10th) are blended across the full cycle horizon.',
                    ),
                    SizedBox(height: 14.h),

                    // Section 3: Tab Outflows (Bills)
                    _buildGuideSection(
                      context,
                      icon: Icons.shield_outlined,
                      iconColor: const Color(0xFFEF4444),
                      title: l10n.isIndonesian ? '2. Tagihan & Komitmen (Bills)' : '2. Bills & Commitments',
                      content: l10n.isIndonesian
                          ? '• Catat seluruh tagihan rutin (seperti Wifi, Kost, Listrik) atau rencana belanja khusus.\n'
                            '• Seluruh tagihan aktif yang belum dibayar akan otomatis dipotong dari dana fleksibel, sehingga uang pembayaran Anda tetap aman dan tidak terpakai belanja harian.\n'
                            '• Tandai "Lunas" saat Anda sudah membayarnya di transaksi nyata agar tidak terjadi pemotongan saldo ganda.'
                          : '• Record all planned commitments (Rent, Utilities, Subscriptions).\n'
                            '• Unpaid bills are deducted upfront from your daily allowance pool so funds remain safe.',
                    ),
                    SizedBox(height: 14.h),

                    // Section 4: Tab Timeline
                    _buildGuideSection(
                      context,
                      icon: Icons.timeline_rounded,
                      iconColor: const Color(0xFF3B82F6),
                      title: l10n.isIndonesian ? '3. Timeline Simulasi Arus Kas' : '3. Cashflow Timeline',
                      content: l10n.isIndonesian
                          ? 'Menyajikan proyeksi garis waktu kronologis perkiraan saldo Anda dari hari ke hari setelah dikurangi jatah belanja harian dan tagihan terjadwal hingga hari gajian berikutnya.'
                          : 'Provides daily cash balance projection until your next cycle payday.',
                    ),
                    SizedBox(height: 18.h),

                    // Formula Card
                    Container(
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.isIndonesian ? '📐 Rumus Perhitungan Cerdas:' : '📐 Smart Formula:',
                            style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
                          ),
                          SizedBox(height: 6.h),
                          Text(
                            l10n.isIndonesian
                                ? '1. Dana Bersih = Saldo Dompet + Pemasukan Antara - Tagihan Rencana\n'
                                  '2. Jatah Harian = Dana Bersih ÷ Sisa Hari Menuju Anchor Utama'
                                : '1. Net Pool = Current Balance + Upcoming Inflows - Planned Bills\n'
                                  '2. Daily Limit = Net Pool ÷ Days to Primary Anchor',
                            style: TextStyle(fontSize: 11.5.sp, height: 1.45, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 20.h),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: cs.primary,
                          foregroundColor: cs.onPrimary,
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
                        ),
                        child: Text(
                          l10n.understood,
                          style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.bold),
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
    );
  }

  Widget _buildGuideSection(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String content,
  }) {
    final cs = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(8.w),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10.r),
          ),
          child: Icon(icon, color: iconColor, size: 18.sp),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold, color: cs.onSurface),
              ),
              SizedBox(height: 3.h),
              Text(
                content,
                style: TextStyle(fontSize: 11.5.sp, color: cs.onSurfaceVariant, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
