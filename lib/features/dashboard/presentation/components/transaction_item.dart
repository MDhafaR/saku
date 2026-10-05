import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/presentation/components/category_icon.dart';
import '../../../../core/presentation/components/saku_card.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';
import '../../../../core/injection.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../debts/presentation/pages/debt_detail_page.dart';
import '../../../statistics/presentation/components/description_transactions_info_modal.dart';
import '../../../transactions/presentation/pages/add_transaction_page.dart';

class TransactionItem extends StatelessWidget {
  final Transaction? transaction;
  final Transfer? transfer;
  final Debt? debt;
  final DebtPayment? debtPayment;
  final Person? person;
  final Category? category;
  final Wallet? wallet;
  final Wallet? toWallet;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onLongPressSelect;

  const TransactionItem({
    super.key,
    this.transaction,
    this.transfer,
    this.debt,
    this.debtPayment,
    this.person,
    this.category,
    this.wallet,
    this.toWallet,
    this.onDelete,
    this.onEdit,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onLongPressSelect,
  }) : assert(transaction != null || transfer != null || debt != null || debtPayment != null);

  bool get isTransfer => transfer != null;
  bool get isDebt => debt != null && debtPayment == null;
  bool get isDebtPayment => debtPayment != null;
  bool get isIncome =>
      transaction?.type == 'income' ||
      (isDebtPayment && debt?.type == 'loan') ||
      (isDebt && debt?.type == 'debt' && debt?.walletId != null);

  String get _formattedAmount {
    if (isTransfer) {
      final formatted = CurrencyFormatter.format(
        transfer!.amount.toStringAsFixed(0),
      );
      return 'Rp $formatted';
    }
    if (isDebt) {
      final formatted = CurrencyFormatter.format(
        debt!.totalAmount.toStringAsFixed(0),
      );
      if (debt!.walletId != null) {
        return debt!.type == 'debt' ? '+Rp $formatted' : '-Rp $formatted';
      }
      return 'Rp $formatted';
    }
    if (isDebtPayment) {
      final formatted = CurrencyFormatter.format(
        debtPayment!.amount.toStringAsFixed(0),
      );
      return (debt?.type == 'loan') ? '+Rp $formatted' : '-Rp $formatted';
    }
    final formatted = CurrencyFormatter.format(
      transaction!.amount.toStringAsFixed(0),
    );
    return isIncome ? '+Rp $formatted' : '-Rp $formatted';
  }

  Color get _amountColor {
    if (isTransfer) return const Color(0xFF2563EB);
    if (isDebt) {
      if (debt!.walletId == null) {
        return const Color(0xFFE11D48);
      }
      return debt!.type == 'debt'
          ? const Color(0xFF2E7D32)
          : const Color(0xFFD32F2F);
    }
    if (isDebtPayment) {
      return (debt?.type == 'loan')
          ? const Color(0xFF2E7D32)
          : const Color(0xFFD32F2F);
    }
    return isIncome ? const Color(0xFF2E7D32) : const Color(0xFFD32F2F);
  }

  String get _iconName {
    if (isTransfer) return 'swap_horiz';
    if (isDebt) {
      if (debt!.type == 'debt') {
        return debt!.walletId == null ? 'credit_card' : 'arrow_downward';
      }
      return 'arrow_upward';
    }
    if (isDebtPayment) return 'check_circle';
    return category?.icon ?? 'category';
  }

  Color get _iconColor {
    if (isTransfer) return const Color(0xFF3B82F6);
    if (isDebt) {
      if (debt!.type == 'debt') {
        return debt!.walletId == null ? const Color(0xFFE11D48) : const Color(0xFFF59E0B);
      }
      return const Color(0xFF8B5CF6);
    }
    if (isDebtPayment) return const Color(0xFF10B981);
    return Color(category?.iconColor ?? 0xFF2196F3);
  }

  Color get _backgroundColor {
    return _iconColor.withValues(alpha: 0.15);
  }

  DateTime get _itemDate {
    if (isTransfer) return transfer!.transferDate;
    if (isDebtPayment) return debtPayment!.paymentDate;
    if (isDebt) return debt!.createdAt;
    return transaction!.transactionDate;
  }

  String _formatDateTime(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final transactionDay = DateTime(
      _itemDate.year,
      _itemDate.month,
      _itemDate.day,
    );

    String dateLabel;
    if (transactionDay == today) {
      dateLabel = l10n.today;
    } else if (transactionDay == yesterday) {
      dateLabel = l10n.yesterday;
    } else {
      dateLabel = DateFormat(
        'dd MMM yyyy',
        l10n.dateLocaleCode,
      ).format(_itemDate);
    }

    final timeLabel = DateFormat('HH:mm').format(_itemDate);
    return '$dateLabel, $timeLabel';
  }

  String? get _noteText {
    if (isTransfer) {
      if (transfer!.description.trim().isNotEmpty) {
        return transfer!.description.trim();
      }
      return null;
    }
    if (isDebt) {
      if (debt!.description.trim().isNotEmpty) {
        return debt!.description.trim();
      }
      return debt!.type == 'debt'
          ? (debt!.walletId == null ? 'Talangan / Pay Later' : 'Pinjaman Masuk')
          : 'Pinjaman Diberikan';
    }
    if (isDebtPayment) {
      if (debtPayment!.note != null && debtPayment!.note!.trim().isNotEmpty) {
        return debtPayment!.note!.trim();
      }
      return debt?.type == 'loan' ? 'Terima Pembayaran Piutang' : 'Bayar Cicilan / Pelunasan Hutang';
    }
    if (transaction!.description.trim().isNotEmpty) {
      return transaction!.description.trim();
    }
    if (transaction!.note != null && transaction!.note!.trim().isNotEmpty) {
      return transaction!.note!.trim();
    }
    return null;
  }

  String get _titleText {
    if (isTransfer) return 'Transfer';
    if (isDebt) {
      return person?.name ?? (debt!.type == 'debt' ? 'Hutang' : 'Piutang');
    }
    if (isDebtPayment) {
      final name = person?.name ?? 'Kontak';
      return debt?.type == 'loan' ? 'Terima Piutang: $name' : 'Bayar Hutang: $name';
    }
    return category?.name ?? 'Uncategorized';
  }

  String? get _typeBadgeText {
    if (isDebt) {
      if (debt!.type == 'debt') {
        return debt!.walletId == null ? 'Pay Later' : 'Hutang';
      }
      return 'Piutang';
    }
    if (isDebtPayment) {
      return debt?.type == 'loan' ? 'Pelunasan Piutang' : 'Bayar Hutang';
    }
    return null;
  }

  Color? get _typeBadgeColor {
    if (isDebt) {
      if (debt!.type == 'debt') {
        return debt!.walletId == null ? const Color(0xFFE11D48) : const Color(0xFFF59E0B);
      }
      return const Color(0xFF8B5CF6);
    }
    if (isDebtPayment) {
      return const Color(0xFF10B981);
    }
    return null;
  }

  String get _walletText {
    if (isTransfer) {
      final fromName = wallet?.name ?? 'Dompet';
      final toName = toWallet?.name ?? 'Dompet';
      return '$fromName → $toName';
    }
    if (isDebt) {
      if (debt!.walletId == null) {
        return 'Non-Tunai (Pay Later)';
      }
      return wallet?.name ?? 'Dompet';
    }
    if (isDebtPayment) {
      return wallet?.name ?? 'Dompet';
    }
    return wallet?.name ?? 'Unknown Wallet';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SakuCard(
      margin: EdgeInsets.only(bottom: 8.h),
      backgroundColor: isSelected
          ? (isDark
              ? const Color(0xFF10B981).withValues(alpha: 0.16)
              : const Color(0xFF10B981).withValues(alpha: 0.08))
          : null,
      borderColor: isSelected ? const Color(0xFF10B981) : null,
      borderWidth: isSelected ? 1.5 : null,
      onTap: () {
        if (isSelectionMode) {
          onToggleSelect?.call();
        } else {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (sheetContext) => _buildBottomSheet(
              sheetContext,
              parentContext: context,
            ),
          );
        }
      },
      onLongPress: () {
        onLongPressSelect?.call();
      },
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      child: Row(
        children: [
          Container(
            width: 40.w,
            height: 40.w,
            decoration: isTransfer
                ? const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF10B981), // Emerald Green
                        Color(0xFFF97316), // Vibrant Orange
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  )
                : BoxDecoration(
                    color: _backgroundColor,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
            alignment: Alignment.center,
            child: CategoryIcon(
              iconName: _iconName,
              color: isTransfer ? Colors.white : _iconColor,
              size: 19.sp,
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _titleText,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_typeBadgeText != null) ...[
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.5.h),
                        decoration: BoxDecoration(
                          color: _typeBadgeColor!.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          _typeBadgeText!,
                          style: TextStyle(
                            fontSize: 9.sp,
                            fontWeight: FontWeight.w700,
                            color: _typeBadgeColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_noteText != null) ...[
                  SizedBox(height: 2.h),
                  Text(
                    _noteText!,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                SizedBox(height: 2.h),
                Text(
                  _walletText,
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: Colors.grey[500],
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            _formattedAmount,
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: _amountColor,
              letterSpacing: -0.3,
            ),
          ),
          if (isSelectionMode) ...[
            SizedBox(width: 10.w),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 20.w,
              height: 20.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? const Color(0xFF10B981) : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF10B981)
                      : (isDark ? Colors.grey[600]! : Colors.grey[400]!),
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
        ],
      ),
    );
  }

  Widget _buildBottomSheet(
    BuildContext context, {
    required BuildContext parentContext,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasNoteOrDesc = (!isTransfer && transaction != null && (transaction!.description.isNotEmpty || (transaction!.note?.isNotEmpty ?? false))) ||
        (isTransfer && transfer != null && transfer!.description.isNotEmpty) ||
        (isDebt && debt != null && debt!.description.isNotEmpty) ||
        (isDebtPayment && debtPayment != null && (debtPayment!.note?.isNotEmpty ?? false));
    final isCategoryTx = !isTransfer && transaction != null && category != null;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      padding: EdgeInsets.all(16.w),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(100.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),

          // Header Row - Icon left, details right
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon
              Container(
                width: 48.w,
                height: 48.w,
                decoration: isTransfer
                    ? const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF10B981), // Emerald Green
                            Color(0xFFF97316), // Vibrant Orange
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      )
                    : BoxDecoration(
                        color: _backgroundColor,
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                alignment: Alignment.center,
                child: CategoryIcon(
                  iconName: _iconName,
                  color: isTransfer ? Colors.white : _iconColor,
                  size: 22.sp,
                ),
              ),
              SizedBox(width: 14.w),
              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Category & Amount Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _titleText,
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          _formattedAmount,
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w800,
                            color: isTransfer
                                ? const Color(0xFF2563EB)
                                : isIncome
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFD32F2F),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    // Date & Method Row
                    Row(
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 12.sp,
                          color: Colors.grey[400],
                        ),
                        SizedBox(width: 4.w),
                        Text(
                          _formatDateTime(context),
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Container(
                          margin: EdgeInsets.symmetric(horizontal: 8.w),
                          width: 3.w,
                          height: 3.w,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            shape: BoxShape.circle,
                          ),
                        ),
                        Icon(
                          isTransfer ? Icons.swap_horiz_rounded : Icons.account_balance_wallet_outlined,
                          size: 12.sp,
                          color: Colors.grey[400],
                        ),
                        SizedBox(width: 4.w),
                        Flexible(
                          child: Text(
                            _walletText,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),

          // Fee info if transfer has admin fee
          if (isTransfer && transfer != null && transfer!.fee > 0)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
              margin: EdgeInsets.only(bottom: 12.h),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16.sp, color: Colors.amber.shade800),
                  SizedBox(width: 8.w),
                  Text(
                    '${context.l10n.adminFeeLabel}: Rp ${CurrencyFormatter.format(transfer!.fee.toStringAsFixed(0))}',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ],
              ),
            ),

          // Description Box (if has note or description, OR if standard category transaction)
          if (hasNoteOrDesc || isCategoryTx)
            GestureDetector(
              onTap: isCategoryTx
                  ? () {
                      Navigator.pop(context);
                      _openTransactionDescriptionDetail(parentContext);
                    }
                  : null,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(14.w),
                margin: EdgeInsets.only(bottom: 12.h),
                decoration: BoxDecoration(
                  color: isDark ? cs.surfaceContainerLow : const Color(0xFFFAFAFA),
                  borderRadius: BorderRadius.circular(16.r),
                  border: Border.all(
                    color: isDark ? cs.outline.withValues(alpha: 0.3) : const Color(0xFFF0F0F0),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isTransfer
                            ? (transfer?.description ?? '')
                            : isDebt
                                ? (debt?.description ?? '')
                                : isDebtPayment
                                    ? (debtPayment?.note ?? debt?.description ?? '')
                                    : (transaction?.description.trim().isNotEmpty ?? false)
                                        ? transaction!.description.trim()
                                        : (transaction?.note?.trim().isNotEmpty ?? false)
                                            ? transaction!.note!.trim()
                                            : (category?.name ?? ''),
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: cs.onSurface.withValues(alpha: 0.8),
                          height: 1.5,
                          fontWeight: (transaction?.description.trim().isEmpty ?? true) &&
                                  (transaction?.note?.trim().isEmpty ?? true) &&
                                  category != null
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (isCategoryTx) ...[
                      SizedBox(width: 8.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryBlue.withValues(alpha: isDark ? 0.2 : 0.08),
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.insights_rounded,
                              size: 13.sp,
                              color: isDark ? const Color(0xFF60A5FA) : AppTheme.primaryBlue,
                            ),
                            SizedBox(width: 3.w),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 14.sp,
                              color: isDark ? const Color(0xFF60A5FA) : AppTheme.primaryBlue,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // Action Buttons
          Row(
            children: [
              if ((isDebt && debt != null) || (isDebtPayment && debt != null)) ...[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DebtDetailPage(
                            debt: debt!,
                            personName: person?.name ?? 'Kontak',
                            phone: person?.phone,
                          ),
                        ),
                      );
                    },
                    icon: Icon(Icons.info_outline_rounded, size: 16.sp, color: Colors.white),
                    label: Text(
                      context.l10n.isIndonesian ? 'Detail Hutang' : 'Debt Details',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.sp,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                  ),
                ),
                if (isDebt) SizedBox(width: 12.w),
              ] else if (!isTransfer && transaction != null) ...[
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      // Navigate to edit page
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AddTransactionPage(
                            existingTransaction: transaction,
                            existingCategory: category,
                            existingWallet: wallet,
                          ),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                        side: BorderSide(
                          color: cs.outline.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                      ),
                      overlayColor: cs.onSurface.withValues(alpha: 0.05),
                    ),
                    child: Text(
                      context.l10n.isIndonesian ? "Ubah" : "Edit",
                      style: TextStyle(
                        color: cs.onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.sp,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
              ],
              if (!isDebtPayment)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      // Show delete confirmation
                      _showDeleteConfirmation(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF111111),
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    child: Text(
                      context.l10n.delete,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.sp,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 8.h),
        ],
      ),
    );
  }

  Future<void> _openTransactionDescriptionDetail(BuildContext context) async {
    if (transaction == null || category == null) return;
    final tx = transaction!;
    final cat = category!;
    final txDate = tx.transactionDate;

    final startOfMonth = DateTime(txDate.year, txDate.month, 1);
    final endOfMonth = DateTime(txDate.year, txDate.month + 1, 0, 23, 59, 59);

    final allCategoryTxs = await locator<AppDatabase>()
        .transactionDao
        .getTransactionsByCategory(cat.id, startOfMonth, endOfMonth);

    if (!context.mounted) return;

    final categoryTxs = allCategoryTxs.isNotEmpty ? allCategoryTxs : [tx];
    final totalAmount = categoryTxs.fold<double>(
      0.0,
      (sum, t) => sum + t.amount,
    );

    final targetDesc = tx.description.trim().isNotEmpty
        ? tx.description.trim()
        : ((tx.note != null && tx.note!.trim().isNotEmpty)
            ? tx.note!.trim()
            : cat.name);

    DescriptionTransactionsInfoModal.show(
      context,
      description: targetDesc,
      categoryId: cat.id,
      categoryName: cat.name,
      iconName: cat.icon,
      categoryColor: Color(cat.iconColor),
      categoryTotalAmount: totalAmount,
      allCategoryTransactions: categoryTxs,
      period: 'Monthly',
      targetDate: txDate,
    );
  }

  void _showDeleteConfirmation(BuildContext context) {
    final l10n = context.l10n;
    final title = isTransfer
        ? (l10n.isIndonesian ? 'Hapus Transfer' : 'Delete Transfer')
        : isDebt
            ? (l10n.isIndonesian ? 'Hapus Data Hutang' : 'Delete Debt')
            : (l10n.isIndonesian ? 'Hapus Transaksi' : 'Delete Transaction');
    final content = isTransfer
        ? l10n.deleteTransferConfirm
        : isDebt
            ? (l10n.isIndonesian
                ? 'Apakah Anda yakin ingin menghapus data hutang ini? Saldo dompet yang terhubung akan dikembalikan secara otomatis.'
                : 'Are you sure you want to delete this debt? Linked wallet balances will be reverted.')
            : l10n.deleteTransactionConfirm;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700),
        ),
        content: Text(
          content,
          style: TextStyle(fontSize: 14.sp),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.cancel,
              style: TextStyle(
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              onDelete?.call();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD32F2F),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
            ),
            child: Text(l10n.delete, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
