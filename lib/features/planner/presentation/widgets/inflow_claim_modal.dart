import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/injection.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/financial_target_model.dart';
import '../../../../core/presentation/components/category_icon.dart';
import '../../../../core/presentation/components/saku_toast.dart';
import '../../../../core/services/saku_home_widget_service.dart';
import '../../../../core/services/spending_planner_service.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';

/// Helper terpusat untuk menampilkan modal penerimaan dana target pemasukan & konfirmasi pembatalan
class InflowClaimModal {
  /// Membuka modal konfirmasi penerimaan pemasukan dengan penyesuaian nominal dan seleksi dompet tujuan.
  /// Mengembalikan `true` jika pemasukan berhasil dicairkan dan dicatat ke database.
  static Future<bool> show(BuildContext context, FinancialTarget target) async {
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
    DateTime claimDate = DateTime.now();
    bool isSubmitting = false;
    double recordedAmount = target.amount;

    // Nilai awal nominal target (tanpa desimal jika bulat)
    final initialAmountStr = target.amount > 0
        ? CurrencyFormatter.format(target.amount.toStringAsFixed(0))
        : '';
    final amountController = TextEditingController(text: initialAmountStr);

    final noteController = TextEditingController(
      text: l10n.isIndonesian
          ? 'Penerimaan target ${target.title}'
          : 'Received target: ${target.title}',
    );

    final claimed = await showModalBottomSheet<bool>(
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
          final nextOccur = target.getNextOccurrence(DateTime.now());
          final scheduleDesc = nextOccur != null
              ? DateFormat('d MMMM yyyy', sheetL10n.dateLocaleCode).format(nextOccur)
              : (sheetL10n.isIndonesian ? 'Target aktif' : 'Active target');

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
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.payments_rounded,
                            color: const Color(0xFF10B981),
                            size: 22.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sheetL10n.isIndonesian
                                    ? 'Konfirmasi Terima Uang'
                                    : 'Confirm Income Received',
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: cs.onSurface,
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                sheetL10n.isIndonesian
                                    ? 'Catat pemasukan riil ke dompet pilihan Anda'
                                    : 'Record actual income into your wallet',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant, size: 20.sp),
                          onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(false),
                        ),
                      ],
                    ),

                    SizedBox(height: 16.h),

                    // Kartu Info Target & Input Nominal yang Diterima
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : Colors.white,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.3),
                          width: 1.0,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  target.title,
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6.r),
                                ),
                                child: Text(
                                  scheduleDesc,
                                  style: TextStyle(
                                    fontSize: 10.5.sp,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12.h),

                          // Label Penyesuaian Nominal
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                sheetL10n.isIndonesian
                                    ? 'Nominal Diterima'
                                    : 'Received Amount',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Flexible(
                                child: Text(
                                  sheetL10n.isIndonesian
                                      ? 'Dapat disesuaikan jika ada selisih'
                                      : 'Adjustable if different',
                                  textAlign: TextAlign.end,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 6.h),

                          // Textfield Nominal (override InputDecorationTheme agar bebas kotak abu-abu)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF0F172A) : Colors.white,
                              borderRadius: BorderRadius.circular(12.r),
                              border: Border.all(
                                color: const Color(0xFF10B981).withValues(alpha: 0.4),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '+Rp ',
                                  style: TextStyle(
                                    fontSize: 18.sp,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: amountController,
                                    enabled: !isSubmitting,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                      _ThousandsSeparatorInputFormatter(),
                                    ],
                                    style: TextStyle(
                                      fontSize: 18.sp,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF10B981),
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '0',
                                      hintStyle: TextStyle(
                                        color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                                      ),
                                      filled: false,
                                      fillColor: Colors.transparent,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(vertical: 8.h),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 16.h),

                    // Pilih Dompet Tujuan
                    Text(
                      sheetL10n.isIndonesian
                          ? 'Masuk ke Rekening / Dompet'
                          : 'Deposit into Wallet',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),

                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 180.h),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: allWallets.length,
                        separatorBuilder: (_, __) => SizedBox(height: 6.h),
                        itemBuilder: (context, idx) {
                          final wallet = allWallets[idx];
                          final isSelected = wallet.id == selectedWallet.id;
                          final walletBalance = CurrencyFormatter.format(wallet.currentBalance.toStringAsFixed(0));

                          return InkWell(
                            onTap: isSubmitting
                                ? null
                                : () {
                                    setSheetState(() {
                                      selectedWallet = wallet;
                                    });
                                  },
                            borderRadius: BorderRadius.circular(12.r),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? cs.primary.withValues(alpha: isDark ? 0.18 : 0.08)
                                    : (isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.25) : Colors.white),
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: isSelected
                                      ? cs.primary
                                      : cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.45),
                                  width: isSelected ? 1.5 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32.w,
                                    height: 32.w,
                                    decoration: BoxDecoration(
                                      color: Color(wallet.iconColor).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    alignment: Alignment.center,
                                    child: CategoryIcon(
                                      iconName: wallet.icon,
                                      color: Color(wallet.iconColor),
                                      size: 16.sp,
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          wallet.name,
                                          style: TextStyle(
                                            fontSize: 13.sp,
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                            color: cs.onSurface,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        SizedBox(height: 2.h),
                                        Text(
                                          'Saldo: Rp $walletBalance',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: cs.primary,
                                      size: 20.sp,
                                    )
                                  else
                                    Icon(
                                      Icons.radio_button_unchecked_rounded,
                                      color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                                      size: 20.sp,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    SizedBox(height: 16.h),

                    // Section: Tanggal Diterima
                    Text(
                      sheetL10n.isIndonesian ? 'Tanggal Diterima' : 'Received Date',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    InkWell(
                      onTap: isSubmitting
                          ? null
                          : () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: claimDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setSheetState(() {
                                  claimDate = picked;
                                });
                              }
                            },
                      borderRadius: BorderRadius.circular(12.r),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                        decoration: BoxDecoration(
                          color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.25) : Colors.white,
                          borderRadius: BorderRadius.circular(12.r),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_rounded, size: 16.sp, color: cs.primary),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: Text(
                                DateFormat('EEEE, d MMMM yyyy', sheetL10n.dateLocaleCode).format(claimDate),
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.w500,
                                  color: cs.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(width: 8.w),
                            Icon(Icons.edit_calendar_outlined, size: 16.sp, color: cs.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: 14.h),

                    // Section: Catatan Pemasukan
                    Text(
                      sheetL10n.isIndonesian ? 'Catatan Pemasukan' : 'Transaction Note',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    TextField(
                      controller: noteController,
                      enabled: !isSubmitting,
                      style: TextStyle(fontSize: 13.sp, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: sheetL10n.isIndonesian ? 'Catatan (opsional)' : 'Note (optional)',
                        hintStyle: TextStyle(
                          fontSize: 13.sp,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.25) : Colors.white,
                        contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.45),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.45),
                          ),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: isDark ? 0.15 : 0.3),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(color: cs.primary, width: 1.5),
                        ),
                      ),
                    ),

                    SizedBox(height: 20.h),

                    // Tombol Aksi
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(false),
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Text(
                              sheetL10n.isIndonesian ? 'Batal' : 'Cancel',
                              style: TextStyle(fontSize: 13.sp, color: cs.onSurface),
                            ),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final rawClean = amountController.text.replaceAll('.', '').replaceAll(',', '').trim();
                                    final parsedAmount = double.tryParse(rawClean) ?? target.amount;

                                    if (parsedAmount <= 0) {
                                      SakuToast.showError(
                                        ctx,
                                        sheetL10n.isIndonesian
                                            ? 'Nominal pemasukan harus lebih dari 0'
                                            : 'Income amount must be greater than 0',
                                      );
                                      return;
                                    }

                                    setSheetState(() => isSubmitting = true);

                                    try {
                                      // 1. Buat Kategori Pemasukan
                                      final incomeCategory = await db.categoryDao.getOrCreateIncomeCategory(
                                        preferredName: target.title.isNotEmpty ? target.title : null,
                                      );

                                      // 2. Catat Transaksi Income ke Database
                                      final now = DateTime.now();
                                      final claimDateTime = DateTime(
                                        claimDate.year,
                                        claimDate.month,
                                        claimDate.day,
                                        now.hour,
                                        now.minute,
                                        now.second,
                                      );

                                      final txId = await db.transactionDao.createTransaction(
                                        TransactionsCompanion.insert(
                                          walletId: selectedWallet.id,
                                          categoryId: incomeCategory.id,
                                          amount: parsedAmount,
                                          type: 'income',
                                          description: drift.Value(target.title),
                                          note: drift.Value(noteController.text.trim()),
                                          transactionDate: claimDateTime,
                                        ),
                                      );

                                      // 3. Update status target menjadi diterima
                                      await SpendingPlannerService.toggleReceivedTarget(
                                        target.id,
                                        true,
                                        receivedTransactionId: txId,
                                        receivedWalletId: selectedWallet.id,
                                        receivedDate: claimDate,
                                      );

                                      await SakuHomeWidgetService.updateAllWidgets(db);

                                      recordedAmount = parsedAmount;
                                      if (ctx.mounted) {
                                        Navigator.of(ctx).pop(true);
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setSheetState(() => isSubmitting = false);
                                        SakuToast.showError(
                                          ctx,
                                          sheetL10n.isIndonesian
                                              ? 'Gagal mencatat pemasukan: $e'
                                              : 'Failed to record income: $e',
                                        );
                                      }
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.symmetric(vertical: 12.h),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                              elevation: 0,
                            ),
                            icon: isSubmitting
                                ? SizedBox(
                                    width: 16.sp,
                                    height: 16.sp,
                                    child: const CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(Icons.check_circle_outline_rounded, size: 18.sp),
                            label: Text(
                              sheetL10n.isIndonesian ? 'Terima & Catat Saldo' : 'Deposit & Record',
                              style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold),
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

    if (claimed != true) return false;

    if (context.mounted) {
      final formattedReceived = CurrencyFormatter.format(recordedAmount.toStringAsFixed(0));
      SakuToast.showSuccess(
        context,
        l10n.isIndonesian
            ? 'Pemasukan berhasil dicatat! Saldo ${selectedWallet.name} bertambah +Rp $formattedReceived'
            : 'Income recorded! ${selectedWallet.name} balance increased by +Rp $formattedReceived',
      );
    }

    return true;
  }

  /// Membuka konfirmasi pembatalan status penerimaan pemasukan.
  /// Menghapus transaksi income yang tercipta dan mengembalikan saldo dompet.
  static Future<bool> showUnclaimConfirmation(BuildContext context, FinancialTarget target) async {
    final l10n = context.l10n;
    final db = locator<AppDatabase>();
    bool unclaimSuccess = false;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final sheetL10n = ctx.l10n;
        final formattedAmount = CurrencyFormatter.format(target.amount.toStringAsFixed(0));

        return Container(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          ),
          padding: EdgeInsets.fromLTRB(20.w, 14.h, 20.w, 28.h),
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
                    width: 40.w,
                    height: 40.w,
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.undo_rounded, color: cs.error, size: 22.sp),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Text(
                      sheetL10n.isIndonesian
                          ? 'Batalkan Status Diterima?'
                          : 'Cancel Received Status?',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12.h),
              Text(
                sheetL10n.isIndonesian
                    ? 'Target "${target.title}" (+Rp $formattedAmount) telah dicatat ke saldo dompet Anda. Membatalkannya akan menghapus transaksi pemasukan tersebut dan mengurangi saldo dompet kembali.'
                    : 'Target "${target.title}" (+Rp $formattedAmount) was deposited into your wallet. Cancelling it will delete the income transaction and deduct the wallet balance back.',
                style: TextStyle(
                  fontSize: 12.5.sp,
                  color: cs.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              SizedBox(height: 20.h),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                      ),
                      child: Text(
                        sheetL10n.isIndonesian ? 'Jangan Batalkan' : 'Keep',
                        style: TextStyle(fontSize: 13.sp, color: cs.onSurface),
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
                      ),
                      child: Text(
                        sheetL10n.isIndonesian ? 'Ya, Batalkan' : 'Yes, Cancel',
                        style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (confirmed == true) {
      try {
        // Hapus transaksi pemasukan dari basis data jika ada ID transaksi terkait
        if (target.receivedTransactionId != null) {
          await db.transactionDao.deleteTransaction(target.receivedTransactionId!);
        }

        // Reset status target menjadi belum diterima
        await SpendingPlannerService.toggleReceivedTarget(
          target.id,
          false,
          clearReceivedTransaction: true,
        );

        unclaimSuccess = true;

        if (context.mounted) {
          SakuToast.showSuccess(
            context,
            l10n.isIndonesian
                ? 'Status pemasukan dibatalkan & saldo dompet dipulihkan.'
                : 'Income status cancelled & wallet balance reverted.',
          );
        }

        await SakuHomeWidgetService.updateAllWidgets();
      } catch (e) {
        if (context.mounted) {
          SakuToast.showError(
            context,
            l10n.isIndonesian
                ? 'Gagal membatalkan pemasukan: $e'
                : 'Failed to cancel income: $e',
          );
        }
      }
    }

    return unclaimSuccess;
  }
}

/// Formatter titik ribuan otomatis pada input teks nominal
class _ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^\d]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue();
    }

    final formatted = CurrencyFormatter.format(digitsOnly);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
