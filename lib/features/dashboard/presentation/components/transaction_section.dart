import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';
import 'transaction_item.dart';

/// A grouped section of transactions by date
class TransactionSection extends StatelessWidget {
  final String sectionTitle;
  final List<TransactionWithDetails> transactions;
  final Function(int transactionId)? onDeleteTransaction;
  final Function(int transferId)? onDeleteTransfer;
  final Function(int debtId)? onDeleteDebt;
  final Set<String> selectedItemKeys;
  final bool isSelectionMode;
  final Function(TransactionWithDetails item)? onToggleSelect;
  final Function(TransactionWithDetails item)? onLongPressSelect;

  const TransactionSection({
    super.key,
    required this.sectionTitle,
    required this.transactions,
    this.onDeleteTransaction,
    this.onDeleteTransfer,
    this.onDeleteDebt,
    this.selectedItemKeys = const {},
    this.isSelectionMode = false,
    this.onToggleSelect,
    this.onLongPressSelect,
  });

  double get _dailyTotal {
    double total = 0.0;
    for (final item in transactions) {
      if (item.isTransfer) {
        if (item.transfer != null && item.transfer!.fee > 0) {
          total -= item.transfer!.fee;
        }
      } else if (item.isDebtPayment) {
        if (item.debt?.type == 'loan') {
          total += item.debtPayment!.amount;
        } else {
          total -= item.debtPayment!.amount;
        }
      } else if (item.isDebt) {
        if (item.debt!.walletId != null) {
          if (item.debt!.type == 'debt') {
            total += item.debt!.totalAmount;
          } else {
            total -= item.debt!.totalAmount;
          }
        }
      } else if (item.transaction?.type == 'income') {
        total += item.transaction!.amount;
      } else if (item.transaction?.type == 'expense') {
        total -= item.transaction!.amount;
      }
    }
    return total;
  }

  String get _formattedDailyTotal {
    final total = _dailyTotal;
    final formatted = CurrencyFormatter.format(total.abs().toStringAsFixed(0));
    if (total < 0) {
      return '-Rp $formatted';
    } else if (total > 0) {
      return 'Rp $formatted';
    } else {
      return 'Rp 0';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(bottom: 6.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 4.h, bottom: 6.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  sectionTitle,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  _formattedDailyTotal,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          ...transactions.map(
            (item) => TransactionItem(
              transaction: item.transaction,
              transfer: item.transfer,
              debt: item.debt,
              debtPayment: item.debtPayment,
              person: item.person,
              category: item.category,
              wallet: item.wallet,
              toWallet: item.toWallet,
              isSelectionMode: isSelectionMode,
              isSelected: selectedItemKeys.contains(item.uniqueKey),
              onToggleSelect: () => onToggleSelect?.call(item),
              onLongPressSelect: () => onLongPressSelect?.call(item),
              onDelete: () {
                if (item.isTransfer && item.transfer != null) {
                  onDeleteTransfer?.call(item.transfer!.id);
                } else if (item.isDebt && item.debt != null) {
                  onDeleteDebt?.call(item.debt!.id);
                } else if (item.transaction != null) {
                  onDeleteTransaction?.call(item.transaction!.id);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper class to hold transaction, transfer, debt, or debt payment with its related category and wallet(s)
class TransactionWithDetails {
  final Transaction? transaction;
  final Transfer? transfer;
  final Debt? debt;
  final DebtPayment? debtPayment;
  final Person? person;
  final Category? category;
  final Wallet? wallet;
  final Wallet? toWallet;

  TransactionWithDetails({
    this.transaction,
    this.transfer,
    this.debt,
    this.debtPayment,
    this.person,
    this.category,
    this.wallet,
    this.toWallet,
  }) : assert(transaction != null || transfer != null || debt != null || debtPayment != null);

  bool get isTransfer => transfer != null;
  bool get isDebt => debt != null && debtPayment == null;
  bool get isDebtPayment => debtPayment != null;

  DateTime get date {
    if (isTransfer) return transfer!.transferDate;
    if (isDebtPayment) return debtPayment!.paymentDate;
    if (isDebt) return debt!.createdAt;
    return transaction!.transactionDate;
  }

  double get amount {
    if (isTransfer) return transfer!.amount;
    if (isDebtPayment) return debtPayment!.amount;
    if (isDebt) return debt!.totalAmount;
    return transaction!.amount;
  }

  String get type {
    if (isTransfer) return 'transfer';
    if (isDebtPayment) {
      return debt?.type == 'loan' ? 'income' : 'expense';
    }
    if (isDebt) {
      return debt!.type == 'debt' ? 'debt' : 'loan';
    }
    return transaction!.type;
  }

  String get uniqueKey {
    if (isTransfer) return 'tr_${transfer!.id}';
    if (isDebtPayment) return 'dp_${debtPayment!.id}';
    if (isDebt) return 'db_${debt!.id}';
    return 'tx_${transaction!.id}';
  }

  late final String searchIndex = _buildSearchIndex();

  String _buildSearchIndex() {
    final buffer = StringBuffer();
    if (isTransfer) {
      buffer.write('transfer pindah ');
      if (wallet != null) buffer.write('${wallet!.name.toLowerCase()} ');
      if (toWallet != null) buffer.write('${toWallet!.name.toLowerCase()} ');
      buffer.write('${transfer!.description.toLowerCase()} ');
      final rawAmount = transfer!.amount.toStringAsFixed(0);
      buffer.write('$rawAmount ${CurrencyFormatter.format(rawAmount)} ');
    } else if (isDebt) {
      if (person != null) buffer.write('${person!.name.toLowerCase()} ');
      buffer.write('${debt!.description.toLowerCase()} ');
      if (wallet != null) buffer.write('${wallet!.name.toLowerCase()} ');
      final rawAmount = debt!.totalAmount.toStringAsFixed(0);
      buffer.write('$rawAmount ${CurrencyFormatter.format(rawAmount)} ');
      if (debt!.type == 'debt') {
        buffer.write('hutang pay later talangan pinjam ');
      } else {
        buffer.write('piutang meminjamkan pinjaman ');
      }
    } else if (isDebtPayment) {
      if (person != null) buffer.write('${person!.name.toLowerCase()} ');
      if (debtPayment!.note != null) buffer.write('${debtPayment!.note!.toLowerCase()} ');
      if (wallet != null) buffer.write('${wallet!.name.toLowerCase()} ');
      final rawAmount = debtPayment!.amount.toStringAsFixed(0);
      buffer.write('$rawAmount ${CurrencyFormatter.format(rawAmount)} ');
      buffer.write('cicilan bayar lunas ');
    } else {
      if (category != null) buffer.write('${category!.name.toLowerCase()} ');
      if (wallet != null) buffer.write('${wallet!.name.toLowerCase()} ');
      buffer.write('${transaction!.description.toLowerCase()} ');
      if (transaction!.note != null) buffer.write('${transaction!.note!.toLowerCase()} ');
      final rawAmount = transaction!.amount.toStringAsFixed(0);
      buffer.write('$rawAmount ${CurrencyFormatter.format(rawAmount)} ');
      buffer.write('${transaction!.type.toLowerCase()} ');
      if (transaction!.type == 'income') {
        buffer.write('pemasukan masuk ');
      } else {
        buffer.write('pengeluaran keluar ');
      }
    }
    return buffer.toString();
  }
}

/// Abstract item for lazy ListView.builder rendering
sealed class DashboardListItem {
  const DashboardListItem();
}

/// Date section header in flattened list
class DashboardDateHeaderItem extends DashboardListItem {
  final String title;
  final String formattedDailyTotal;
  const DashboardDateHeaderItem({
    required this.title,
    required this.formattedDailyTotal,
  });
}

/// Transaction card row in flattened list
class DashboardTransactionItem extends DashboardListItem {
  final TransactionWithDetails item;
  const DashboardTransactionItem({required this.item});
}

/// Flattens grouped transactions by date into a single list for 60fps/120fps virtualized ListView.builder
List<DashboardListItem> flattenGroupedTransactions(
  List<TransactionWithDetails> transactions, [
  AppLocalizations? l10n,
]) {
  if (transactions.isEmpty) return const [];

  final grouped = groupTransactionsByDate(transactions, l10n);
  final List<DashboardListItem> result = [];

  for (final entry in grouped.entries) {
    final sectionTransactions = entry.value;
    double total = 0.0;
    for (final item in sectionTransactions) {
      if (item.isTransfer) {
        if (item.transfer != null && item.transfer!.fee > 0) {
          total -= item.transfer!.fee;
        }
      } else if (item.isDebtPayment) {
        if (item.debt?.type == 'loan') {
          total += item.debtPayment!.amount;
        } else {
          total -= item.debtPayment!.amount;
        }
      } else if (item.isDebt) {
        if (item.debt!.walletId != null) {
          if (item.debt!.type == 'debt') {
            total += item.debt!.totalAmount;
          } else {
            total -= item.debt!.totalAmount;
          }
        }
      } else if (item.transaction?.type == 'income') {
        total += item.transaction!.amount;
      } else if (item.transaction?.type == 'expense') {
        total -= item.transaction!.amount;
      }
    }

    final formatted = CurrencyFormatter.format(total.abs().toStringAsFixed(0));
    final formattedDailyTotal = total < 0
        ? '-Rp $formatted'
        : total > 0
            ? 'Rp $formatted'
            : 'Rp 0';

    result.add(DashboardDateHeaderItem(
      title: entry.key,
      formattedDailyTotal: formattedDailyTotal,
    ));

    for (final item in sectionTransactions) {
      result.add(DashboardTransactionItem(item: item));
    }
  }

  return result;
}

/// Groups transactions and transfers by date (Today, Yesterday, or formatted date)
Map<String, List<TransactionWithDetails>> groupTransactionsByDate(
  List<TransactionWithDetails> transactions, [
  AppLocalizations? l10n,
]) {
  final Map<String, List<TransactionWithDetails>> grouped = {};
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));

  final todayLabel = l10n?.today ?? 'Hari Ini';
  final yesterdayLabel = l10n?.yesterday ?? 'Kemarin';
  final dateLocale = l10n?.dateLocaleCode ?? 'id';

  // Sort items newest first by date
  final sorted = List<TransactionWithDetails>.from(transactions)
    ..sort((a, b) => b.date.compareTo(a.date));

  for (final item in sorted) {
    final itemDay = DateTime(
      item.date.year,
      item.date.month,
      item.date.day,
    );

    String key;
    if (itemDay == today) {
      key = todayLabel;
    } else if (itemDay == yesterday) {
      key = yesterdayLabel;
    } else {
      key = DateFormat(
        'dd MMMM yyyy',
        dateLocale,
      ).format(item.date);
    }

    grouped.putIfAbsent(key, () => []);
    grouped[key]!.add(item);
  }

  return grouped;
}
