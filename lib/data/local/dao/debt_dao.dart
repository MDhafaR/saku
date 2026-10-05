import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../database/tables/debt_table.dart';
import '../database/tables/debt_payment_table.dart';
import '../database/tables/person_table.dart';
import '../database/tables/wallet_table.dart';

part 'debt_dao.g.dart';

/// Data Access Object for debt/loan operations
@DriftAccessor(tables: [Debts, DebtPayments, Persons, Wallets])
class DebtDao extends DatabaseAccessor<AppDatabase> with _$DebtDaoMixin {
  DebtDao(super.db);

  // ===== PERSON OPERATIONS =====

  /// Get all persons
  Future<List<Person>> getAllPersons() => select(persons).get();

  /// Watch all persons for real-time updates
  Stream<List<Person>> watchAllPersons() => select(persons).watch();

  /// Get person by ID
  Future<Person?> getPersonById(int id) =>
      (select(persons)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

  /// Create a new person
  Future<int> createPerson(PersonsCompanion entry) =>
      into(persons).insert(entry);

  /// Update existing person
  Future<bool> updatePerson(Person entry) => update(persons).replace(entry);

  // ===== DEBT OPERATIONS =====

  /// Get all debts/loans ordered by due date
  Future<List<Debt>> getAllDebts() =>
      (select(debts)..orderBy([(t) => OrderingTerm.asc(t.dueDate)])).get();

  /// Get debts by type (debt = we owe, loan = they owe us)
  Future<List<Debt>> getDebtsByType(String type) =>
      (select(debts)
            ..where((tbl) => tbl.type.equals(type))
            ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
          .get();

  /// Get debts by status
  Future<List<Debt>> getDebtsByStatus(String status) =>
      (select(debts)
            ..where((tbl) => tbl.status.equals(status))
            ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
          .get();

  /// Get unpaid debts
  Future<List<Debt>> getUnpaidDebts() =>
      (select(debts)
            ..where((tbl) => tbl.status.isNotIn(['paid']))
            ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
          .get();

  /// Get debts for a person
  Future<List<Debt>> getDebtsByPerson(int personId) =>
      (select(debts)
            ..where((tbl) => tbl.personId.equals(personId))
            ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
          .get();

  /// Get a single debt by ID (auto-syncing paidAmount with actual payments)
  Future<Debt?> getDebt(int id) async {
    await syncDebtPaidAmount(id);
    return (select(debts)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  /// Watch all debts for real-time updates
  Stream<List<Debt>> watchAllDebts() =>
      (select(debts)..orderBy([(t) => OrderingTerm.asc(t.dueDate)])).watch();

  /// Watch unpaid debts
  Stream<List<Debt>> watchUnpaidDebts() =>
      (select(debts)
            ..where((tbl) => tbl.status.isNotIn(['paid']))
            ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
          .watch();

  /// Create a new debt and optionally update wallet balance
  Future<int> createDebt(
    DebtsCompanion entry, {
    bool updateWallet = true,
  }) async {
    final debtId = await into(debts).insert(entry);

    // Update wallet balance if wallet is specified
    if (updateWallet && entry.walletId.value != null) {
      final wallet = await (select(
        wallets,
      )..where((tbl) => tbl.id.equals(entry.walletId.value!))).getSingle();

      // Debt = we receive money, Loan = we give money
      final change = entry.type.value == 'debt'
          ? entry.totalAmount.value
          : -entry.totalAmount.value;

      await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
        WalletsCompanion(
          currentBalance: Value(wallet.currentBalance + change),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }

    return debtId;
  }

  /// Delete a debt and revert all associated wallet balance mutations atomically
  Future<int> deleteDebt(int debtId) async {
    return transaction(() async {
      final debt = await (select(debts)..where((tbl) => tbl.id.equals(debtId))).getSingleOrNull();
      if (debt == null) return 0;

      // 1. Revert all debt payments made
      final payments = await (select(debtPayments)..where((tbl) => tbl.debtId.equals(debtId))).get();
      for (final payment in payments) {
        final wallet = await (select(wallets)..where((tbl) => tbl.id.equals(payment.walletId))).getSingleOrNull();
        if (wallet != null) {
          // In payment: debt subtracted (-amount), so revert adds (+amount)
          // In payment: loan added (+amount), so revert subtracts (-amount)
          final revertChange = debt.type == 'debt' ? payment.amount : -payment.amount;
          await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(wallet.currentBalance + revertChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }
      await (delete(debtPayments)..where((tbl) => tbl.debtId.equals(debtId))).go();

      // 2. Revert initial debt creation wallet mutation (if walletId was linked)
      if (debt.walletId != null) {
        final wallet = await (select(wallets)..where((tbl) => tbl.id.equals(debt.walletId!))).getSingleOrNull();
        if (wallet != null) {
          // In creation: debt added (+totalAmount), so revert subtracts (-totalAmount)
          // In creation: loan subtracted (-totalAmount), so revert adds (+totalAmount)
          final revertChange = debt.type == 'debt' ? -debt.totalAmount : debt.totalAmount;
          await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(wallet.currentBalance + revertChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }

      // 3. Delete the debt entry
      return (delete(debts)..where((tbl) => tbl.id.equals(debtId))).go();
    });
  }

  /// Update an existing debt/loan and reconcile wallet balances atomically
  Future<bool> updateDebtRecord({
    required int debtId,
    required int personId,
    required double totalAmount,
    required String type,
    required DateTime transactionDate,
    DateTime? dueDate,
    String description = '',
    int? walletId,
  }) async {
    return transaction(() async {
      final oldDebt = await (select(debts)..where((tbl) => tbl.id.equals(debtId))).getSingleOrNull();
      if (oldDebt == null) return false;

      // 1. Revert old wallet mutation if it existed
      if (oldDebt.walletId != null) {
        final oldWallet = await (select(wallets)..where((tbl) => tbl.id.equals(oldDebt.walletId!))).getSingleOrNull();
        if (oldWallet != null) {
          // In creation: debt added (+totalAmount), loan subtracted (-totalAmount)
          // Revert: debt subtracts (-totalAmount), loan adds (+totalAmount)
          final revertChange = oldDebt.type == 'debt' ? -oldDebt.totalAmount : oldDebt.totalAmount;
          await (update(wallets)..where((tbl) => tbl.id.equals(oldWallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(oldWallet.currentBalance + revertChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }

      // 2. Apply new wallet mutation if new wallet is linked
      if (walletId != null) {
        final newWallet = await (select(wallets)..where((tbl) => tbl.id.equals(walletId))).getSingleOrNull();
        if (newWallet != null) {
          // New creation: debt adds (+totalAmount), loan subtracts (-totalAmount)
          final newChange = type == 'debt' ? totalAmount : -totalAmount;
          await (update(wallets)..where((tbl) => tbl.id.equals(newWallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(newWallet.currentBalance + newChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }

      // 3. Compute new status based on paidAmount vs new totalAmount & dueDate
      String newStatus;
      if (oldDebt.paidAmount >= totalAmount) {
        newStatus = 'paid';
      } else if (dueDate != null && dueDate.isBefore(DateTime.now())) {
        newStatus = 'overdue';
      } else if (dueDate != null && dueDate.difference(DateTime.now()).inDays <= 7) {
        newStatus = 'due_soon';
      } else {
        newStatus = 'pending';
      }

      // 4. Update the debt record
      await (update(debts)..where((tbl) => tbl.id.equals(debtId))).write(
        DebtsCompanion(
          personId: Value(personId),
          type: Value(type),
          totalAmount: Value(totalAmount),
          description: Value(description),
          dueDate: Value(dueDate),
          walletId: Value(walletId),
          status: Value(newStatus),
          createdAt: Value(transactionDate),
          updatedAt: Value(DateTime.now()),
        ),
      );

      return true;
    });
  }

  /// Recalculate debt.paidAmount from debtPayments table and update status
  Future<void> syncDebtPaidAmount(int debtId) async {
    final payments = await (select(debtPayments)..where((tbl) => tbl.debtId.equals(debtId))).get();
    final totalPaid = payments.fold<double>(0.0, (sum, p) => sum + p.amount);

    final debt = await (select(debts)..where((tbl) => tbl.id.equals(debtId))).getSingleOrNull();
    if (debt == null) return;

    String newStatus;
    if (totalPaid >= debt.totalAmount && debt.totalAmount > 0) {
      newStatus = 'paid';
    } else if (debt.dueDate != null && debt.dueDate!.isBefore(DateTime.now())) {
      newStatus = 'overdue';
    } else if (debt.dueDate != null &&
        debt.dueDate!.difference(DateTime.now()).inDays <= 7) {
      newStatus = 'due_soon';
    } else {
      newStatus = 'pending';
    }

    await (update(debts)..where((tbl) => tbl.id.equals(debtId))).write(
      DebtsCompanion(
        paidAmount: Value(totalPaid),
        status: Value(newStatus),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Update debt status based on paid amount
  Future<void> updateDebtStatus(int debtId) async {
    final debt = await (select(
      debts,
    )..where((tbl) => tbl.id.equals(debtId))).getSingleOrNull();
    if (debt == null) return;

    String newStatus;
    if (debt.paidAmount >= debt.totalAmount && debt.totalAmount > 0) {
      newStatus = 'paid';
    } else if (debt.dueDate != null && debt.dueDate!.isBefore(DateTime.now())) {
      newStatus = 'overdue';
    } else if (debt.dueDate != null &&
        debt.dueDate!.difference(DateTime.now()).inDays <= 7) {
      newStatus = 'due_soon';
    } else {
      newStatus = 'pending';
    }

    await (update(debts)..where((tbl) => tbl.id.equals(debtId))).write(
      DebtsCompanion(
        status: Value(newStatus),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // ===== DEBT PAYMENT OPERATIONS =====

  /// Watch all debt payments for real-time updates
  Stream<List<DebtPayment>> watchAllDebtPayments() =>
      (select(debtPayments)..orderBy([(t) => OrderingTerm.desc(t.paymentDate)])).watch();

  /// Get all payments for a debt
  Future<List<DebtPayment>> getPaymentsByDebt(int debtId) =>
      (select(debtPayments)
            ..where((tbl) => tbl.debtId.equals(debtId))
            ..orderBy([(t) => OrderingTerm.desc(t.paymentDate)]))
          .get();

  /// Create a debt payment
  Future<int> createDebtPayment(DebtPaymentsCompanion entry) async {
    return transaction(() async {
      final paymentId = await into(debtPayments).insert(entry);

      // Get the debt
      final debt = await (select(
        debts,
      )..where((tbl) => tbl.id.equals(entry.debtId.value))).getSingle();

      // Update paid amount on debt
      final newPaidAmount = debt.paidAmount + entry.amount.value;
      await (update(debts)..where((tbl) => tbl.id.equals(debt.id))).write(
        DebtsCompanion(
          paidAmount: Value(newPaidAmount),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // Update wallet balance
      final wallet = await (select(
        wallets,
      )..where((tbl) => tbl.id.equals(entry.walletId.value))).getSingle();

      // Debt payment = we pay money out, Loan payment = we receive money
      final change = debt.type == 'debt'
          ? -entry.amount.value
          : entry.amount.value;

      await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
        WalletsCompanion(
          currentBalance: Value(wallet.currentBalance + change),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // Update debt status
      await updateDebtStatus(debt.id);

      return paymentId;
    });
  }

  /// Delete a single debt payment and revert wallet balance + debt paidAmount/status atomically
  Future<bool> deleteDebtPayment(int paymentId) async {
    return transaction(() async {
      final payment = await (select(debtPayments)..where((tbl) => tbl.id.equals(paymentId))).getSingleOrNull();
      if (payment == null) return false;

      final debt = await (select(debts)..where((tbl) => tbl.id.equals(payment.debtId))).getSingleOrNull();
      if (debt == null) return false;

      // 1. Revert wallet balance
      final wallet = await (select(wallets)..where((tbl) => tbl.id.equals(payment.walletId))).getSingleOrNull();
      if (wallet != null) {
        // Debt payment: originally subtracted (-amount), so revert adds (+amount)
        // Loan payment: originally added (+amount), so revert subtracts (-amount)
        final revertChange = debt.type == 'debt' ? payment.amount : -payment.amount;
        await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
          WalletsCompanion(
            currentBalance: Value(wallet.currentBalance + revertChange),
            updatedAt: Value(DateTime.now()),
          ),
        );
      }

      // 2. Delete the payment
      await (delete(debtPayments)..where((tbl) => tbl.id.equals(paymentId))).go();

      // 3. Recalculate paidAmount
      final remainingPayments = await (select(debtPayments)..where((tbl) => tbl.debtId.equals(debt.id))).get();
      final totalPaid = remainingPayments.fold<double>(0.0, (sum, p) => sum + p.amount);

      await (update(debts)..where((tbl) => tbl.id.equals(debt.id))).write(
        DebtsCompanion(
          paidAmount: Value(totalPaid),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // 4. Update debt status
      await updateDebtStatus(debt.id);

      return true;
    });
  }

  /// Update an existing debt payment and reconcile wallet balances + debt paidAmount/status atomically
  Future<bool> updateDebtPayment({
    required int paymentId,
    required double amount,
    required int walletId,
    required DateTime paymentDate,
    String? note,
  }) async {
    return transaction(() async {
      final oldPayment = await (select(debtPayments)..where((tbl) => tbl.id.equals(paymentId))).getSingleOrNull();
      if (oldPayment == null) return false;

      final debt = await (select(debts)..where((tbl) => tbl.id.equals(oldPayment.debtId))).getSingleOrNull();
      if (debt == null) return false;

      // 1. Reconcile wallet balances
      if (oldPayment.walletId == walletId) {
        // Same wallet
        final diff = amount - oldPayment.amount;
        if (diff != 0) {
          final wallet = await (select(wallets)..where((tbl) => tbl.id.equals(walletId))).getSingleOrNull();
          if (wallet != null) {
            // In debt: paying more subtracts from wallet (-diff)
            // In loan: receiving more adds to wallet (+diff)
            final walletChange = debt.type == 'debt' ? -diff : diff;
            await (update(wallets)..where((tbl) => tbl.id.equals(wallet.id))).write(
              WalletsCompanion(
                currentBalance: Value(wallet.currentBalance + walletChange),
                updatedAt: Value(DateTime.now()),
              ),
            );
          }
        }
      } else {
        // Different wallet: revert old wallet, apply to new wallet
        final oldWallet = await (select(wallets)..where((tbl) => tbl.id.equals(oldPayment.walletId))).getSingleOrNull();
        if (oldWallet != null) {
          final revertChange = debt.type == 'debt' ? oldPayment.amount : -oldPayment.amount;
          await (update(wallets)..where((tbl) => tbl.id.equals(oldWallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(oldWallet.currentBalance + revertChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }

        final newWallet = await (select(wallets)..where((tbl) => tbl.id.equals(walletId))).getSingleOrNull();
        if (newWallet != null) {
          final applyChange = debt.type == 'debt' ? -amount : amount;
          await (update(wallets)..where((tbl) => tbl.id.equals(newWallet.id))).write(
            WalletsCompanion(
              currentBalance: Value(newWallet.currentBalance + applyChange),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      }

      // 2. Update payment record
      await (update(debtPayments)..where((tbl) => tbl.id.equals(paymentId))).write(
        DebtPaymentsCompanion(
          amount: Value(amount),
          walletId: Value(walletId),
          paymentDate: Value(paymentDate),
          note: Value(note),
        ),
      );

      // 3. Recalculate paidAmount
      final allPayments = await (select(debtPayments)..where((tbl) => tbl.debtId.equals(debt.id))).get();
      final totalPaid = allPayments.fold<double>(0.0, (sum, p) => sum + p.amount);

      await (update(debts)..where((tbl) => tbl.id.equals(debt.id))).write(
        DebtsCompanion(
          paidAmount: Value(totalPaid),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // 4. Update debt status
      await updateDebtStatus(debt.id);

      return true;
    });
  }

  /// Get total amount owed to us (loans)
  Future<double> getTotalLoanAmount() async {
    final loans = await getDebtsByType('loan');
    return loans.fold<double>(
      0.0,
      (sum, d) => sum + (d.totalAmount - d.paidAmount),
    );
  }

  /// Get total amount we owe (debts)
  Future<double> getTotalDebtAmount() async {
    final debts = await getDebtsByType('debt');
    return debts.fold<double>(
      0.0,
      (sum, d) => sum + (d.totalAmount - d.paidAmount),
    );
  }
}
