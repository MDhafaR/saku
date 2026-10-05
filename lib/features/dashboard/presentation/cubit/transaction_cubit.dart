import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/saku_home_widget_service.dart';
import '../../../../data/local/database/app_database.dart';
import 'transaction_state.dart';

class TransactionCubit extends Cubit<TransactionState> {
  final AppDatabase _db;
  StreamSubscription<List<Transaction>>? _transactionSubscription;
  StreamSubscription<List<Transfer>>? _transferSubscription;
  StreamSubscription<List<Debt>>? _debtSubscription;
  StreamSubscription<List<DebtPayment>>? _debtPaymentSubscription;
  StreamSubscription<List<Person>>? _personSubscription;

  List<Transaction> _latestTransactions = const [];
  List<Transfer> _latestTransfers = const [];
  List<Debt> _latestDebts = const [];
  List<DebtPayment> _latestDebtPayments = const [];
  Map<int, Person> _latestPersons = const {};

  TransactionCubit(this._db) : super(const TransactionInitial());

  void _emitLoaded() {
    emit(TransactionLoaded(
      _latestTransactions,
      _latestTransfers,
      _latestDebts,
      _latestDebtPayments,
      _latestPersons,
    ));
    SakuHomeWidgetService.updateAllWidgets(_db);
  }

  /// Start listening to transactions, transfers, debts, debt payments and persons from database
  void start() {
    _transactionSubscription?.cancel();
    _transferSubscription?.cancel();
    _debtSubscription?.cancel();
    _debtPaymentSubscription?.cancel();
    _personSubscription?.cancel();

    _transactionSubscription = _db.transactionDao.watchAllTransactions().listen(
      (transactions) {
        _latestTransactions = transactions;
        _emitLoaded();
      },
      onError: (error) {
        emit(TransactionError(error.toString()));
      },
    );

    _transferSubscription = _db.transferDao.watchAllTransfers().listen(
      (transfers) {
        _latestTransfers = transfers;
        _emitLoaded();
      },
      onError: (error) {
        emit(TransactionError(error.toString()));
      },
    );

    _debtSubscription = _db.debtDao.watchAllDebts().listen(
      (debts) {
        _latestDebts = debts;
        _emitLoaded();
      },
      onError: (error) {
        emit(TransactionError(error.toString()));
      },
    );

    _debtPaymentSubscription = _db.debtDao.watchAllDebtPayments().listen(
      (debtPayments) {
        _latestDebtPayments = debtPayments;
        _emitLoaded();
      },
      onError: (error) {
        emit(TransactionError(error.toString()));
      },
    );

    _personSubscription = _db.debtDao.watchAllPersons().listen(
      (persons) {
        _latestPersons = {for (var p in persons) p.id: p};
        _emitLoaded();
      },
      onError: (error) {
        emit(TransactionError(error.toString()));
      },
    );
  }

  /// Create a new transaction
  Future<int> addTransaction({
    required int walletId,
    required int categoryId,
    required double amount,
    required String type,
    required DateTime transactionDate,
    String description = '',
    String? note,
  }) async {
    final entry = TransactionsCompanion.insert(
      walletId: walletId,
      categoryId: categoryId,
      amount: amount,
      type: type,
      transactionDate: transactionDate,
      description: Value(description),
      note: Value(note),
    );
    return _db.transactionDao.createTransaction(entry);
  }

  /// Update an existing transaction
  Future<bool> updateTransaction(Transaction transaction) async {
    return _db.transactionDao.updateTransaction(transaction);
  }

  /// Delete a transaction
  Future<int> deleteTransaction(int id) async {
    return _db.transactionDao.deleteTransaction(id);
  }

  /// Delete a transfer and revert wallet balances
  Future<int> deleteTransfer(int id) async {
    return _db.transferDao.deleteTransfer(id);
  }

  /// Delete a debt and revert wallet balances
  Future<int> deleteDebt(int id) async {
    return _db.debtDao.deleteDebt(id);
  }

  /// Get all categories by type
  Future<List<Category>> getCategories(String type) {
    return _db.categoryDao.getCategoriesByType(type);
  }

  /// Get all wallets
  Future<List<Wallet>> getWallets() {
    return _db.walletDao.getAllWallets();
  }

  @override
  Future<void> close() {
    _transactionSubscription?.cancel();
    _transferSubscription?.cancel();
    _debtSubscription?.cancel();
    _debtPaymentSubscription?.cancel();
    _personSubscription?.cancel();
    return super.close();
  }
}
