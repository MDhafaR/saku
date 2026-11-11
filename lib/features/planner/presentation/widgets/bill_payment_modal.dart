import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/injection.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/planned_expense_model.dart';
import '../../../../core/presentation/components/category_icon.dart';
import '../../../../core/presentation/components/saku_toast.dart';
import '../../../../core/services/saku_home_widget_service.dart';
import '../../../../core/services/spending_planner_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';

/// Helper terpusat untuk menampilkan modal pembayaran tagihan & konfirmasi pembatalan lunas
class BillPaymentModal {
  /// Membuka modal konfirmasi pembayaran tagihan dengan seleksi dompet sumber dana.
  /// Mengembalikan `true` jika tagihan berhasil dibayar dan dicatat ke database.
  static Future<bool> show(BuildContext context, PlannedExpense expense) async {
    final l10n = context.l10n;
    final db = locator<AppDatabase>();
    final visibleWallets = await db.walletDao.getVisibleWallets();
    final allWallets = visibleWallets.isNotEmpty ? visibleWallets : await db.walletDao.getAllWallets();

    if (!context.mounted) return false;

    if (allWallets.isEmpty) {
      SakuToast.showError(
        context,
        l10n.isIndonesian
            ? 'Belum ada dompet aktif. Silakan buat dompet terlebih dahulu.'
            : 'No active wallets found. Please create a wallet first.',
      );
      return false;
    }

    Wallet selectedWallet = allWallets.first;
    DateTime paymentDate = DateTime.now();
    bool isSubmitting = false;
    final noteController = TextEditingController(
      text: l10n.isIndonesian
          ? 'Pembayaran tagihan ${expense.title}'
          : 'Bill payment: ${expense.title}',
    );

    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final sheetL10n = ctx.l10n;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          final formattedAmount = CurrencyFormatter.format(expense.amount.toStringAsFixed(0));
          final nextOccur = expense.getNextOccurrence(DateTime.now());
          final scheduleDesc = nextOccur != null
              ? DateFormat('d MMM yyyy', sheetL10n.dateLocaleCode).format(nextOccur)
              : (sheetL10n.isIndonesian ? 'Tagihan aktif' : 'Active bill');

          final isBalanceInsufficient = selectedWallet.currentBalance < expense.amount;

          return PopScope(
            canPop: !isSubmitting,
            child: Container(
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
                    SizedBox(height: 14.h),

                    // Header
                    Row(
                      children: [
                        Container(
                          width: 42.w,
                          height: 42.w,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.check_circle_rounded,
                            color: const Color(0xFF10B981),
                            size: 24.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sheetL10n.isIndonesian ? 'Konfirmasi Bayar Tagihan' : 'Confirm Bill Payment',
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                sheetL10n.isIndonesian
                                    ? 'Catat pengeluaran & potong saldo dompet'
                                    : 'Record expense & deduct wallet balance',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16.h),

                    // Bill Summary Card
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(14.r),
                      decoration: BoxDecoration(
                        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.45) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  expense.title,
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                ),
                                SizedBox(height: 3.h),
                                Text(
                                  sheetL10n.isIndonesian ? 'Jatuh tempo: $scheduleDesc' : 'Due: $scheduleDesc',
                                  style: TextStyle(
                                    fontSize: 11.5.sp,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '-Rp $formattedAmount',
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 18.h),

                    // Section: Wallet Selection
                    Text(
                      sheetL10n.isIndonesian ? 'Bayar Menggunakan Dompet' : 'Pay Using Wallet',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),

                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: allWallets.length,
                      separatorBuilder: (_, __) => SizedBox(height: 8.h),
                      itemBuilder: (context, idx) {
                        final wallet = allWallets[idx];
                        final isSelected = wallet.id == selectedWallet.id;
                        final color = Color(wallet.iconColor);

                        return InkWell(
                          onTap: () {
                            setSheetState(() {
                              selectedWallet = wallet;
                            });
                          },
                          borderRadius: BorderRadius.circular(12.r),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? cs.primary.withValues(alpha: isDark ? 0.15 : 0.08)
                                  : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.25) : Colors.white),
                              borderRadius: BorderRadius.circular(12.r),
                              border: Border.all(
                                color: isSelected
                                    ? cs.primary
                                    : cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
                                width: isSelected ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36.w,
                                  height: 36.w,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10.r),
                                  ),
                                  alignment: Alignment.center,
                                  child: CategoryIcon(
                                    iconName: wallet.icon,
                                    color: color,
                                    size: 19.sp,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        wallet.name,
                                        style: TextStyle(
                                          fontSize: 13.sp,
                                          fontWeight: FontWeight.w600,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                      SizedBox(height: 2.h),
                                      Text(
                                        'Rp ${CurrencyFormatter.format(wallet.currentBalance.toStringAsFixed(0))}',
                                        style: TextStyle(
                                          fontSize: 11.5.sp,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 20.w,
                                  height: 20.w,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected ? cs.primary : Colors.transparent,
                                    border: Border.all(
                                      color: isSelected
                                          ? cs.primary
                                          : cs.outlineVariant.withValues(alpha: 0.8),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: isSelected
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 13.sp,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    if (isBalanceInsufficient) ...[
                      SizedBox(height: 8.h),
                      Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 14.sp, color: const Color(0xFFF59E0B)),
                          SizedBox(width: 6.w),
                          Expanded(
                            child: Text(
                              sheetL10n.isIndonesian
                                  ? 'Saldo dompet ini lebih kecil dari nominal tagihan.'
                                  : 'Wallet balance is lower than bill amount.',
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: const Color(0xFFF59E0B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    SizedBox(height: 16.h),

                    // Section: Payment Date
                    Text(
                      sheetL10n.isIndonesian ? 'Tanggal Pembayaran' : 'Payment Date',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: paymentDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setSheetState(() {
                            paymentDate = picked;
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(12.r),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
                        decoration: BoxDecoration(
                          color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12.r),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_rounded, size: 16.sp, color: cs.primary),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: Text(
                                DateFormat('EEEE, d MMMM yyyy', sheetL10n.dateLocaleCode).format(paymentDate),
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w500,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                            Icon(Icons.edit_calendar_outlined, size: 16.sp, color: cs.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),

                    // Section: Note
                    Text(
                      sheetL10n.isIndonesian ? 'Catatan Pengeluaran' : 'Transaction Note',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    TextField(
                      controller: noteController,
                      decoration: InputDecoration(
                        hintText: sheetL10n.isIndonesian ? 'Catatan (opsional)' : 'Note (optional)',
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.3) : const Color(0xFFF8FAFC),
                        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.4),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                      style: TextStyle(fontSize: 13.sp, color: cs.onSurface),
                    ),
                    SizedBox(height: 24.h),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSubmitting ? null : () => Navigator.pop(sheetCtx, false),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 14.h),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14.r),
                              ),
                              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              sheetL10n.isIndonesian ? 'Batal' : 'Cancel',
                              style: TextStyle(
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    setSheetState(() => isSubmitting = true);
                                    try {
                                      await _executePayBill(
                                        expense: expense,
                                        wallet: selectedWallet,
                                        paymentDate: paymentDate,
                                        note: noteController.text.trim(),
                                        isIndonesian: sheetL10n.isIndonesian,
                                      );
                                      if (sheetCtx.mounted) {
                                        Navigator.pop(sheetCtx, true);
                                      }
                                    } catch (e) {
                                      if (sheetCtx.mounted) {
                                        setSheetState(() => isSubmitting = false);
                                        SakuToast.showError(
                                          sheetCtx,
                                          sheetL10n.isIndonesian
                                              ? 'Gagal membayar tagihan: $e'
                                              : 'Failed to pay bill: $e',
                                        );
                                      }
                                    }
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
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (isSubmitting)
                                  SizedBox(
                                    width: 16.sp,
                                    height: 16.sp,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: cs.onPrimary,
                                    ),
                                  )
                                else
                                  Icon(Icons.check_circle_rounded, size: 18.sp),
                                SizedBox(width: 8.w),
                                Text(
                                  sheetL10n.isIndonesian ? 'Bayar & Catat' : 'Pay & Record',
                                  style: TextStyle(
                                    fontSize: 13.5.sp,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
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
          );
        },
      ),
    );

    if (paid != true) return false;

    if (context.mounted) {
      final formattedAmount = CurrencyFormatter.format(expense.amount.toStringAsFixed(0));
      SakuToast.showSuccess(
        context,
        l10n.isIndonesian
            ? 'Tagihan "${expense.title}" (-Rp $formattedAmount) berhasil dibayar via ${selectedWallet.name}.'
            : 'Bill "${expense.title}" (-Rp $formattedAmount) paid via ${selectedWallet.name}.',
      );
    }
    return true;
  }

  static Future<void> _executePayBill({
    required PlannedExpense expense,
    required Wallet wallet,
    required DateTime paymentDate,
    required String note,
    required bool isIndonesian,
  }) async {
    final db = locator<AppDatabase>();
    final category = await db.categoryDao.getOrCreateBillsCategory();

    final now = DateTime.now();
    final paymentDateTime = DateTime(
      paymentDate.year,
      paymentDate.month,
      paymentDate.day,
      now.hour,
      now.minute,
      now.second,
    );

    final finalNote = note.isNotEmpty
        ? note
        : (isIndonesian
            ? 'Pembayaran tagihan: ${expense.title}'
            : 'Bill payment: ${expense.title}');

    // 1. Catat transaksi pengeluaran (otomatis memotong saldo dompet)
    final txId = await db.transactionDao.createTransaction(
      TransactionsCompanion.insert(
        walletId: wallet.id,
        categoryId: category.id,
        amount: expense.amount,
        type: 'expense',
        description: drift.Value(expense.title),
        note: drift.Value(finalNote),
        transactionDate: paymentDateTime,
      ),
    );

    // 2. Hubungkan ID transaksi ke tagihan terencana & tandai lunas
    await SpendingPlannerService.togglePaidPlannedExpense(
      expense.id,
      true,
      paidTransactionId: txId,
      paidWalletId: wallet.id,
      paidDate: paymentDateTime,
    );

    // 3. Perbarui widget
    await SakuHomeWidgetService.updateAllWidgets(db);
  }

  /// Menampilkan modal konfirmasi pembatalan status lunas
  static Future<bool> showUnmarkConfirmation(BuildContext context, PlannedExpense expense) async {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final db = locator<AppDatabase>();
    Wallet? paidWallet;
    if (expense.paidWalletId != null) {
      paidWallet = await db.walletDao.getWalletById(expense.paidWalletId!);
    }

    if (!context.mounted) return false;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
            SizedBox(height: 16.h),
            Row(
              children: [
                Container(
                  width: 42.w,
                  height: 42.w,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.replay_rounded,
                    color: const Color(0xFFEF4444),
                    size: 24.sp,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.isIndonesian ? 'Batalkan Status Lunas?' : 'Revert Paid Status?',
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        l10n.isIndonesian
                            ? 'Kembalikan tagihan menjadi belum lunas'
                            : 'Set bill back to unpaid',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            Container(
              padding: EdgeInsets.all(14.r),
              decoration: BoxDecoration(
                color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.3 : 0.2),
                ),
              ),
              child: Text(
                expense.paidTransactionId != null
                    ? (l10n.isIndonesian
                        ? 'Transaksi pengeluaran sebesar Rp ${CurrencyFormatter.format(expense.amount.toStringAsFixed(0))} ${paidWallet != null ? 'di dompet "${paidWallet.name}" ' : ''}akan dihapus dari riwayat transaksi dan saldo dompet akan dikembalikan.'
                        : 'The expense transaction of Rp ${CurrencyFormatter.format(expense.amount.toStringAsFixed(0))} ${paidWallet != null ? 'in "${paidWallet.name}" ' : ''}will be deleted and the wallet balance refunded.')
                    : (l10n.isIndonesian
                        ? 'Status tagihan "${expense.title}" akan dikembalikan menjadi belum lunas dan akan memotong batas belanja harian kembali.'
                        : 'Bill "${expense.title}" will be marked as unpaid and deducted from daily allowance.'),
                style: TextStyle(
                  fontSize: 12.5.sp,
                  color: cs.onSurface,
                  height: 1.4,
                ),
              ),
            ),
            SizedBox(height: 20.h),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetCtx, false),
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                      side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      l10n.isIndonesian ? 'Batal' : 'Cancel',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(sheetCtx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    child: Text(
                      l10n.isIndonesian ? 'Ya, Batalkan Lunas' : 'Yes, Revert Paid',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return false;

    if (expense.paidTransactionId != null) {
      try {
        await db.transactionDao.deleteTransaction(expense.paidTransactionId!);
      } catch (_) {
        // In case transaction was removed manually from dashboard
      }
    }

    await SpendingPlannerService.togglePaidPlannedExpense(expense.id, false);
    await SakuHomeWidgetService.updateAllWidgets(db);

    if (!context.mounted) return true;
    SakuToast.showSuccess(
      context,
      l10n.isIndonesian
          ? 'Status tagihan "${expense.title}" dikembalikan menjadi belum lunas.'
          : 'Bill "${expense.title}" marked as unpaid.',
    );
    return true;
  }
}
