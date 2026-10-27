import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/financial_target_model.dart';
import '../../../../core/models/planned_expense_model.dart';
import '../../../../core/services/spending_planner_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import 'bill_payment_modal.dart';
import 'inflow_claim_modal.dart';

/// Layanan state in-memory untuk menyimpan daftar pengingat yang ditunda ("Nanti") pada sesi aktif
class DueBillReminderService {
  static final Set<String> _dismissedIdsThisSession = {};

  /// Menandai item sebagai ditunda untuk sesi aplikasi saat ini
  static void dismissForSession(String id) {
    _dismissedIdsThisSession.add(id);
  }

  /// Memeriksa apakah item telah ditunda pada sesi saat ini
  static bool isDismissed(String id) {
    return _dismissedIdsThisSession.contains(id);
  }

  /// Menghapus seluruh penundaan sesi (misal saat restart/logout)
  static void resetSession() {
    _dismissedIdsThisSession.clear();
  }
}

/// Tipe pengingat Runway Kas
enum DueRunwayItemType {
  inflow,
  bill,
}

/// Model pembungkus seragam untuk pengingat hari-H (pemasukan atau tagihan)
class DueRunwayItem {
  final String id;
  final DueRunwayItemType type;
  final String title;
  final double amount;
  final PlannedExpense? bill;
  final FinancialTarget? inflow;

  DueRunwayItem.fromBill(PlannedExpense b)
      : id = b.id,
        type = DueRunwayItemType.bill,
        title = b.title,
        amount = b.amount,
        bill = b,
        inflow = null;

  DueRunwayItem.fromInflow(FinancialTarget inf)
      : id = inf.id,
        type = DueRunwayItemType.inflow,
        title = inf.title,
        amount = inf.amount,
        bill = null,
        inflow = inf;

  bool get isInflow => type == DueRunwayItemType.inflow;
  bool get isBill => type == DueRunwayItemType.bill;
}

/// Floating Top Banner kompak dan elegan yang muncul di bagian atas layar saat ada pemasukan (gajian)
/// atau tagihan yang jatuh tempo hari ini.
class DueBillReminderBanner extends StatefulWidget {
  final VoidCallback? onBillPaid;

  const DueBillReminderBanner({super.key, this.onBillPaid});

  @override
  State<DueBillReminderBanner> createState() => DueBillReminderBannerState();
}

class DueBillReminderBannerState extends State<DueBillReminderBanner>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  List<DueRunwayItem> _dueItems = [];
  bool _isLoading = true;
  late final AnimationController _animController;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(parent: _animController, curve: Curves.easeIn);

    _checkDueItems();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkDueItems();
    }
  }

  /// Memeriksa ulang keberadaan item jatuh tempo hari ini
  Future<void> refresh() async {
    await _checkDueItems();
  }

  Future<void> _checkDueItems() async {
    final allDueBills = await SpendingPlannerService.getBillsDueToday();
    final allDueInflows = await SpendingPlannerService.getInflowsDueToday();

    final pendingBills = allDueBills
        .where((b) => !DueBillReminderService.isDismissed(b.id))
        .map((b) => DueRunwayItem.fromBill(b))
        .toList();

    final pendingInflows = allDueInflows
        .where((i) => !DueBillReminderService.isDismissed(i.id))
        .map((i) => DueRunwayItem.fromInflow(i))
        .toList();

    // Prioritas: Tampilkan pemasukan terlebih dahulu, kemudian tagihan
    final combined = [...pendingInflows, ...pendingBills];

    if (mounted) {
      setState(() {
        _dueItems = combined;
        _isLoading = false;
      });

      if (combined.isNotEmpty) {
        _animController.forward();
      } else {
        _animController.reverse();
      }
    }
  }

  Future<void> _dismissCurrent(DueRunwayItem item) async {
    DueBillReminderService.dismissForSession(item.id);
    await _animController.reverse();
    await _checkDueItems();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _dueItems.isEmpty) {
      return const SizedBox.shrink();
    }

    final item = _dueItems.first;
    final otherCount = _dueItems.length - 1;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;
    final formattedAmount = CurrencyFormatter.format(item.amount.toStringAsFixed(0));

    // Skema warna adaptif: Hijau untuk Pemasukan, Oranye/Amber untuk Tagihan
    final Color accentColor = item.isInflow
        ? const Color(0xFF10B981) // Emerald Green
        : const Color(0xFFF59E0B); // Amber Orange

    final Color badgeTextColor = item.isInflow
        ? const Color(0xFF059669)
        : const Color(0xFFD97706);

    final String badgeLabel = item.isInflow
        ? (l10n.isIndonesian ? 'Pemasukan Hari Ini' : 'Income Due Today')
        : (l10n.isIndonesian ? 'Jatuh Tempo Hari Ini' : 'Due Today');

    final String titleWithAmount = item.isInflow
        ? '${item.title} • +Rp $formattedAmount'
        : '${item.title} • -Rp $formattedAmount';

    final String actionButtonLabel = item.isInflow
        ? (l10n.isIndonesian ? 'Terima' : 'Claim')
        : (l10n.isIndonesian ? 'Bayar' : 'Pay');

    final IconData iconData = item.isInflow
        ? Icons.payments_rounded
        : Icons.receipt_long_rounded;

    return SafeArea(
      top: true,
      bottom: false,
      child: SlideTransition(
        position: _slideAnimation,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
            child: Dismissible(
              key: ValueKey('due_${item.type.name}_${item.id}'),
              direction: DismissDirection.up,
              onDismissed: (_) {
                _dismissCurrent(item);
              },
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16.r),
                    border: Border.all(
                      color: accentColor.withValues(alpha: isDark ? 0.4 : 0.35),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Ikon Hari-H
                      Container(
                        width: 36.w,
                        height: 36.w,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          iconData,
                          color: accentColor,
                          size: 19.sp,
                        ),
                      ),
                      SizedBox(width: 10.w),

                      // Rincian Informasi
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Text(
                                  badgeLabel,
                                  style: TextStyle(
                                    fontSize: 10.5.sp,
                                    fontWeight: FontWeight.bold,
                                    color: badgeTextColor,
                                  ),
                                ),
                                if (otherCount > 0) ...[
                                  SizedBox(width: 4.w),
                                  Container(
                                    padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.h),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(4.r),
                                    ),
                                    child: Text(
                                      '+$otherCount',
                                      style: TextStyle(
                                        fontSize: 9.sp,
                                        fontWeight: FontWeight.bold,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            SizedBox(height: 2.h),
                            Text(
                              titleWithAmount,
                              style: TextStyle(
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.bold,
                                color: cs.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),

                      // Tombol Aksi "Nanti" & Aksi Utama
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => _dismissCurrent(item),
                            borderRadius: BorderRadius.circular(8.r),
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
                              child: Text(
                                l10n.isIndonesian ? 'Nanti' : 'Later',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 4.w),
                          ElevatedButton(
                            onPressed: () async {
                              if (item.isInflow && item.inflow != null) {
                                final claimed = await InflowClaimModal.show(context, item.inflow!);
                                if (claimed) {
                                  widget.onBillPaid?.call();
                                  await _checkDueItems();
                                }
                              } else if (item.isBill && item.bill != null) {
                                final paid = await BillPaymentModal.show(context, item.bill!);
                                if (paid) {
                                  widget.onBillPaid?.call();
                                  await _checkDueItems();
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: Size.zero,
                              padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 7.h),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9.r),
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              actionButtonLabel,
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
