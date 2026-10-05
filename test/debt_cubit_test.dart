import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:saku/data/local/database/app_database.dart';
import 'package:saku/features/debts/presentation/cubit/debt_cubit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase database;
  late DebtCubit debtCubit;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    debtCubit = DebtCubit(database);
  });

  tearDown(() async {
    await debtCubit.close();
    await database.close();
  });

  test('Create, edit and reconcile wallet on debt update', () async {
    // Create a test wallet
    final walletId = await database.into(database.wallets).insert(
      WalletsCompanion.insert(
        name: 'Dompet Tes',
        type: 'cash',
        currentBalance: const Value(500000.0),
        initialBalance: const Value(500000.0),
      ),
    );

    // 1. Add a debt with wallet (we borrow Rp 100.000 -> wallet balance increases to 600.000)
    final debtId = await debtCubit.addDebt(
      contactName: 'Budi',
      totalAmount: 100000,
      type: 'debt',
      transactionDate: DateTime(2026, 9, 27),
      walletId: walletId,
      updateWallet: true,
      description: 'Pinjam Budi',
    );

    var wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(600000.0));

    var debt = await debtCubit.getDebt(debtId);
    expect(debt, isNotNull);
    expect(debt!.totalAmount, equals(100000.0));
    expect(debt.description, equals('Pinjam Budi'));

    // 2. Edit the debt: change amount to Rp 150.000 and note to 'Pinjam Budi Tambahan'
    final updateSuccess = await debtCubit.updateDebt(
      debtId: debtId,
      contactName: 'Budi Santoso',
      totalAmount: 150000,
      type: 'debt',
      transactionDate: DateTime(2026, 9, 27),
      walletId: walletId,
      updateWallet: true,
      description: 'Pinjam Budi Tambahan',
    );

    expect(updateSuccess, isTrue);

    // Wallet balance should now be 500.000 + 150.000 = 650.000 (100.000 reverted, 150.000 added)
    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(650000.0));

    debt = await debtCubit.getDebt(debtId);
    expect(debt!.totalAmount, equals(150000.0));
    expect(debt.description, equals('Pinjam Budi Tambahan'));

    final person = await debtCubit.getPersonById(debt.personId);
    expect(person!.name, equals('Budi Santoso'));

    // 3. Edit to non-cash / talangan (walletId is null, updateWallet false)
    await debtCubit.updateDebt(
      debtId: debtId,
      contactName: 'Budi Santoso',
      totalAmount: 150000,
      type: 'debt',
      transactionDate: DateTime(2026, 9, 27),
      walletId: null,
      updateWallet: false,
      description: 'Talangan Budi',
    );

    // Wallet balance should revert to initial 500.000
    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(500000.0));

    debt = await debtCubit.getDebt(debtId);
    expect(debt!.walletId, isNull);
  });

  test('Loan payment update and delete with wallet balance reconciliation', () async {
    // 1. Create a wallet with initial balance Rp 10.000
    final walletId = await database.into(database.wallets).insert(
      WalletsCompanion.insert(
        name: 'Dompet Kas',
        type: 'cash',
        currentBalance: const Value(10000.0),
        initialBalance: const Value(10000.0),
      ),
    );

    // 2. Give a loan (piutang) of Rp 6.000 -> wallet balance becomes 10.000 - 6.000 = 4.000
    final loanId = await debtCubit.addDebt(
      contactName: 'Andi',
      totalAmount: 6000,
      type: 'loan',
      transactionDate: DateTime(2026, 10, 1),
      walletId: walletId,
      updateWallet: true,
      description: 'Pinjaman ke Andi',
    );

    var wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(4000.0));

    // 3. Receive full payment of Rp 6.000 -> wallet balance becomes 4.000 + 6.000 = 10.000
    await debtCubit.addPayment(
      debtId: loanId,
      amount: 6000,
      paymentDate: DateTime(2026, 10, 2),
      walletId: walletId,
      note: 'Pelunasan Andi',
    );

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(10000.0));

    var loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(6000.0));
    expect(loan.status, equals('paid'));

    var payments = await debtCubit.getPayments(loanId);
    expect(payments.length, equals(1));
    final paymentId = payments.first.id;

    // 4. User realized the loan total was actually Rp 3.000, updates the loan
    await debtCubit.updateDebt(
      debtId: loanId,
      contactName: 'Andi',
      totalAmount: 3000,
      type: 'loan',
      transactionDate: DateTime(2026, 10, 1),
      walletId: walletId,
      updateWallet: true,
      description: 'Pinjaman ke Andi (Revisi)',
    );

    // Loan revised from 6.000 to 3.000: wallet was refunded +3.000 from the loan creation diff -> wallet is 13.000
    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(13000.0));

    // 5. User updates the payment history from Rp 6.000 to Rp 3.000
    // Because loan payment was 6.000 and is now 3.000, wallet balance should adjust by -3.000 -> wallet becomes 10.000
    final updatePaymentSuccess = await debtCubit.updatePayment(
      paymentId: paymentId,
      amount: 3000,
      paymentDate: DateTime(2026, 10, 2),
      walletId: walletId,
      note: 'Pelunasan Andi (Disesuaikan)',
    );
    expect(updatePaymentSuccess, isTrue);

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(10000.0)); // 10.000 initial - 3.000 loan + 3.000 payment = 10.000

    loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(3000.0));
    expect(loan.totalAmount, equals(3000.0));
    expect(loan.status, equals('paid'));

    // 6. User deletes the payment
    // Reverting loan payment of 3.000 should deduct 3.000 from wallet -> wallet becomes 7.000 (10.000 - 3.000)
    final deleteSuccess = await debtCubit.deletePayment(paymentId);
    expect(deleteSuccess, isTrue);

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(7000.0));

    loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(0.0));
    expect(loan.status, equals('pending'));

    payments = await debtCubit.getPayments(loanId);
    expect(payments.isEmpty, isTrue);
  });

  test('Debt (hutang) payment update and delete with wallet balance reconciliation', () async {
    // 1. Create a wallet with initial balance Rp 20.000
    final walletId = await database.into(database.wallets).insert(
      WalletsCompanion.insert(
        name: 'Dompet Utama',
        type: 'cash',
        currentBalance: const Value(20000.0),
        initialBalance: const Value(20000.0),
      ),
    );

    // 2. Borrow debt of Rp 10.000 -> wallet balance becomes 20.000 + 10.000 = 30.000
    final debtId = await debtCubit.addDebt(
      contactName: 'Citra',
      totalAmount: 10000,
      type: 'debt',
      transactionDate: DateTime(2026, 10, 1),
      walletId: walletId,
      updateWallet: true,
      description: 'Hutang ke Citra',
    );

    var wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(30000.0));

    // 3. Make installment payment of Rp 4.000 -> wallet balance becomes 30.000 - 4.000 = 26.000
    await debtCubit.addPayment(
      debtId: debtId,
      amount: 4000,
      paymentDate: DateTime(2026, 10, 2),
      walletId: walletId,
      note: 'Cicilan 1',
    );

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(26000.0));

    var debt = await debtCubit.getDebt(debtId);
    expect(debt!.paidAmount, equals(4000.0));
    expect(debt.status, equals('pending'));

    var payments = await debtCubit.getPayments(debtId);
    final paymentId = payments.first.id;

    // 4. Update payment from 4.000 to 10.000 (full payment) -> wallet deducts additional 6.000 -> wallet becomes 20.000
    final updateSuccess = await debtCubit.updatePayment(
      paymentId: paymentId,
      amount: 10000,
      paymentDate: DateTime(2026, 10, 2),
      walletId: walletId,
      note: 'Pelunasan Citra',
    );
    expect(updateSuccess, isTrue);

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(20000.0));

    debt = await debtCubit.getDebt(debtId);
    expect(debt!.paidAmount, equals(10000.0));
    expect(debt.status, equals('paid'));

    // 5. Delete payment -> wallet refunds 10.000 back to 30.000
    final deleteSuccess = await debtCubit.deletePayment(paymentId);
    expect(deleteSuccess, isTrue);

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(30000.0));

    debt = await debtCubit.getDebt(debtId);
    expect(debt!.paidAmount, equals(0.0));
    expect(debt.status, equals('pending'));
  });

  test('Undo settlement (deleteLastPayment) properly reverts wallet and debt status', () async {
    // 1. Create a wallet with BNI balance Rp 50.000
    final walletId = await database.into(database.wallets).insert(
      WalletsCompanion.insert(
        name: 'BNI',
        type: 'bank',
        currentBalance: const Value(50000.0),
        initialBalance: const Value(50000.0),
      ),
    );

    // 2. Lend Rp 11.000 from BNI -> wallet becomes 39.000
    final loanId = await debtCubit.addDebt(
      contactName: 'Yoga',
      totalAmount: 11000,
      type: 'loan',
      transactionDate: DateTime(2026, 10, 2),
      walletId: walletId,
      updateWallet: true,
      description: 'geprek',
    );

    var wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(39000.0));

    // 3. Mark as paid (receive settlement of 11.000 into BNI) -> wallet becomes 50.000
    await debtCubit.addPayment(
      debtId: loanId,
      amount: 11000,
      paymentDate: DateTime(2026, 10, 2),
      walletId: walletId,
      note: 'Settlement',
    );

    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(50000.0));

    var loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(11000.0));
    expect(loan.status, equals('paid'));

    // 4. User clicks Undo -> deleteLastPayment
    await debtCubit.deleteLastPayment(loanId);

    // Wallet should revert (deduct 11.000 received) -> wallet becomes 39.000
    wallet = await (database.select(database.wallets)..where((t) => t.id.equals(walletId))).getSingle();
    expect(wallet.currentBalance, equals(39000.0));

    // Loan should be active/pending with paidAmount = 0.0 and remaining = 11.000
    loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(0.0));
    expect(loan.status, equals('pending'));

    final payments = await debtCubit.getPayments(loanId);
    expect(payments.isEmpty, isTrue);

    // 5. Test self-healing if a debt was corrupted with paidAmount > 0 and 0 payments
    await (database.update(database.debts)..where((tbl) => tbl.id.equals(loanId))).write(
      const DebtsCompanion(
        paidAmount: Value(11000.0),
        status: Value('paid'),
      ),
    );

    // Calling getDebt or deleteLastPayment should immediately heal it back to paidAmount = 0 and status = 'pending'
    loan = await debtCubit.getDebt(loanId);
    expect(loan!.paidAmount, equals(0.0));
    expect(loan.status, equals('pending'));
  });
}
