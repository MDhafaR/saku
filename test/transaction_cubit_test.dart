import 'package:bloc_test/bloc_test.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:saku/data/local/database/app_database.dart';
import 'package:saku/features/dashboard/presentation/components/transaction_section.dart';
import 'package:saku/features/dashboard/presentation/cubit/transaction_cubit.dart';
import 'package:saku/features/dashboard/presentation/cubit/transaction_state.dart';

import 'package:drift/native.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  blocTest<TransactionCubit, TransactionState>(
    'emits [TransactionLoaded] when start is called',
    build: () => TransactionCubit(database),
    act: (cubit) => cubit.start(),
    wait: const Duration(milliseconds: 100),
    expect: () => [isA<TransactionLoaded>()],
  );

  test('TransactionWithDetails polymorphic getters for Debt & DebtPayment', () {
    final now = DateTime(2026, 9, 27, 20, 0);
    final debt = Debt(
      id: 10,
      personId: 1,
      walletId: null,
      type: 'debt',
      totalAmount: 80000,
      paidAmount: 0,
      description: 'Nasi Padang Pay Later',
      dueDate: null,
      status: 'pending',
      createdAt: now,
      updatedAt: now,
    );
    final person = Person(id: 1, name: 'jago dhafa', createdAt: now);

    final item = TransactionWithDetails(
      debt: debt,
      person: person,
    );

    expect(item.isDebt, isTrue);
    expect(item.isDebtPayment, isFalse);
    expect(item.isTransfer, isFalse);
    expect(item.amount, equals(80000));
    expect(item.date, equals(now));
    expect(item.uniqueKey, equals('db_10'));
    expect(item.type, equals('debt'));

    final debtPayment = DebtPayment(
      id: 5,
      debtId: 10,
      walletId: 2,
      amount: 32000,
      paymentDate: now.add(const Duration(days: 3)),
      createdAt: now.add(const Duration(days: 3)),
    );

    final paymentItem = TransactionWithDetails(
      debt: debt,
      debtPayment: debtPayment,
      person: person,
    );

    expect(paymentItem.isDebtPayment, isTrue);
    expect(paymentItem.isDebt, isFalse);
    expect(paymentItem.amount, equals(32000));
    expect(paymentItem.date, equals(now.add(const Duration(days: 3))));
    expect(paymentItem.uniqueKey, equals('dp_5'));
    expect(paymentItem.type, equals('expense')); // Since debt.type is debt, payment is expense
  });
}
