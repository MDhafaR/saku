import 'dart:convert';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saku/core/injection.dart';
import 'package:saku/core/localization/app_localizations.dart';
import 'package:saku/core/models/financial_target_model.dart';
import 'package:saku/core/models/planned_expense_model.dart';
import 'package:saku/core/services/spending_planner_service.dart';
import 'package:saku/core/theme/app_theme.dart';
import 'package:saku/data/local/database/app_database.dart';
import 'package:saku/features/planner/presentation/pages/financial_planner_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID', null);
    await initializeDateFormatting('en_US', null);
  });

  setUp(() async {
    await locator.reset();
    database = AppDatabase.forTesting(NativeDatabase.memory());
    locator.registerSingleton<AppDatabase>(database);
  });

  tearDown(() async {
    await database.close();
    await locator.reset();
  });

  Widget buildTestablePlanner() {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      builder: (_, __) => MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        supportedLocales: const [Locale('id'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // Flutter tests use Ahem (1.0em square glyphs vs ~0.55em proportional sans).
        // Scale down in tests solely to approximate real device text widths.
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            textScaler: const TextScaler.linear(0.6),
          ),
          child: child!,
        ),
        home: const FinancialPlannerPage(),
      ),
    );
  }

  Future<void> pumpModalSubmission(WidgetTester tester) async {
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
  }

  Future<void> cleanupPlannerTree(WidgetTester tester) async {
    // Allow SakuToast auto-dismiss timer + reverse animation to finish.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 500));
    // Unmount widget tree so Drift StreamBuilder cancels before _verifyInvariants.
    await tester.pumpWidget(const SizedBox.shrink());
    // Flush Drift StreamQueryStore.markAsClosed zero-duration timer.
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets(
    'Paying bill via Pay & Mark as Paid updates UI, Commitments, and wallet balance immediately without restart',
    (tester) async {
      tester.view.physicalSize = const Size(1236, 2700);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await database.delete(database.wallets).go();
      await database.into(database.wallets).insert(
        WalletsCompanion.insert(
          name: 'BCA',
          type: 'bank',
          initialBalance: const Value(500000.0),
          currentBalance: const Value(500000.0),
        ),
      );

      final now = DateTime.now();
      final target = FinancialTarget(
        id: 't_payday',
        title: 'Gaji',
        amount: 1000000,
        type: FinancialTargetType.repeat,
        dayOfMonth: 27,
        isPrimaryAnchor: true,
        isEnabled: true,
        createdAt: now,
      );
      final bill = PlannedExpense(
        id: 'bill_xl',
        title: 'xl',
        amount: 100000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: now.day,
        isPaid: false,
        isEnabled: true,
        createdAt: now,
      );

      SharedPreferences.setMockInitialValues({
        'saku_financial_targets_v1': json.encode([target.toMap()]),
        'saku_planned_expenses_v1': json.encode([bill.toMap()]),
      });

      await tester.pumpWidget(buildTestablePlanner());
      await tester.pumpAndSettle();

      // Switch to Tab 2 (2. Bills)
      await tester.tap(find.text('2. Bills'));
      await tester.pumpAndSettle();

      expect(find.text('xl'), findsOneWidget);
      expect(find.textContaining('Paid •'), findsNothing);

      // Tap bill card to open options bottom sheet
      await tester.ensureVisible(find.text('xl'));
      await tester.tap(find.text('xl'));
      await tester.pumpAndSettle();

      // Tap 'Pay & Mark as Paid'
      await tester.tap(find.text('Pay & Mark as Paid'));
      await tester.pumpAndSettle();

      // Confirm payment in BillPaymentModal
      expect(find.text('Confirm Bill Payment'), findsOneWidget);
      await tester.ensureVisible(find.text('Pay & Record'));
      await tester.tap(find.text('Pay & Record'));
      await pumpModalSubmission(tester);

      // Verify modal closed and UI updated IMMEDIATELY in current session
      expect(find.text('Confirm Bill Payment'), findsNothing);
      expect(find.textContaining('Paid •'), findsOneWidget);

      // Verify persisted state & SQLite mutation
      final expenses = await SpendingPlannerService.getPlannedExpenses();
      expect(expenses.single.isPaid, isTrue);
      expect(expenses.single.paidTransactionId, isNotNull);

      final wallets = await database.walletDao.getAllWallets();
      expect(wallets.single.currentBalance, equals(400000.0));

      final txs = await database.transactionDao.getAllTransactions();
      expect(txs.length, equals(1));
      expect(txs.single.type, equals('expense'));
      expect(txs.single.amount, equals(100000.0));

      // Re-opening options sheet must immediately reflect Cancel Paid Status
      await tester.tap(find.text('xl'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel Paid Status'), findsOneWidget);
      expect(find.text('Pay & Mark as Paid'), findsNothing);

      await cleanupPlannerTree(tester);
    },
  );

  testWidgets(
    'Claiming inflow via Receive & Deposit Income updates UI and wallet balance immediately without restart',
    (tester) async {
      tester.view.physicalSize = const Size(1236, 2700);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await database.delete(database.wallets).go();
      await database.into(database.wallets).insert(
        WalletsCompanion.insert(
          name: 'BCA',
          type: 'bank',
          initialBalance: const Value(500000.0),
          currentBalance: const Value(500000.0),
        ),
      );

      final now = DateTime.now();
      final target = FinancialTarget(
        id: 't_payday',
        title: 'Gaji',
        amount: 1000000,
        type: FinancialTargetType.repeat,
        dayOfMonth: 27,
        isPrimaryAnchor: true,
        isEnabled: true,
        createdAt: now,
      );

      SharedPreferences.setMockInitialValues({
        'saku_financial_targets_v1': json.encode([target.toMap()]),
        'saku_planned_expenses_v1': json.encode([]),
      });

      await tester.pumpWidget(buildTestablePlanner());
      await tester.pumpAndSettle();

      expect(find.text('Gaji'), findsOneWidget);
      expect(find.textContaining('Received •'), findsNothing);

      // Tap target card to open options bottom sheet
      await tester.ensureVisible(find.text('Gaji'));
      await tester.tap(find.text('Gaji'));
      await tester.pumpAndSettle();

      // Tap 'Receive & Deposit Income'
      await tester.tap(find.text('Receive & Deposit Income'));
      await tester.pumpAndSettle();

      // Confirm claim in InflowClaimModal
      expect(find.text('Confirm Income Received'), findsOneWidget);
      expect(find.text('Received Date'), findsOneWidget);
      expect(find.text('Transaction Note'), findsOneWidget);
      expect(find.text('Received target: Gaji'), findsOneWidget);

      final textFields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(textFields.length, equals(2));
      expect(textFields[0].decoration?.filled, isFalse);
      expect(textFields[0].decoration?.fillColor, equals(Colors.transparent));
      expect(textFields[1].decoration?.fillColor, equals(Colors.white));

      await tester.ensureVisible(find.text('Deposit & Record'));
      await tester.tap(find.text('Deposit & Record'));
      await pumpModalSubmission(tester);

      // Verify modal closed and UI updated IMMEDIATELY in current session
      expect(find.text('Confirm Income Received'), findsNothing);
      expect(find.textContaining('Received •'), findsOneWidget);

      // Verify persisted state & SQLite mutation
      final targets = await SpendingPlannerService.getTargets();
      expect(targets.single.isReceived, isTrue);
      expect(targets.single.receivedTransactionId, isNotNull);

      final wallets = await database.walletDao.getAllWallets();
      expect(wallets.single.currentBalance, equals(1500000.0));

      final txs = await database.transactionDao.getAllTransactions();
      expect(txs.length, equals(1));
      expect(txs.single.type, equals('income'));
      expect(txs.single.amount, equals(1000000.0));

      await cleanupPlannerTree(tester);
    },
  );

  testWidgets(
    'Claiming inflow succeeds when multiple matching income categories (Salary & Gaji) exist',
    (tester) async {
      tester.view.physicalSize = const Size(1236, 2700);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await database.delete(database.wallets).go();
      await database.into(database.wallets).insert(
        WalletsCompanion.insert(
          name: 'Dompet',
          type: 'cash',
          initialBalance: const Value(11000.0),
          currentBalance: const Value(11000.0),
        ),
      );

      // Seed duplicate/multilingual income categories alongside default 'Salary'
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Gaji', type: 'income'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Pemasukan', type: 'income'),
      );

      final now = DateTime.now();
      final target = FinancialTarget(
        id: 't_mbak',
        title: 'dari mbak',
        amount: 500000,
        type: FinancialTargetType.repeat,
        dayOfMonth: 10,
        isPrimaryAnchor: false,
        isEnabled: true,
        createdAt: now,
      );

      SharedPreferences.setMockInitialValues({
        'saku_financial_targets_v1': json.encode([target.toMap()]),
        'saku_planned_expenses_v1': json.encode([]),
      });

      await tester.pumpWidget(buildTestablePlanner());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('dari mbak'));
      await tester.tap(find.text('dari mbak'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Receive & Deposit Income'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Income Received'), findsOneWidget);
      expect(find.text('Received Date'), findsOneWidget);
      expect(find.text('Transaction Note'), findsOneWidget);
      expect(find.text('Received target: dari mbak'), findsOneWidget);

      final textFields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(textFields.length, equals(2));
      expect(textFields[0].decoration?.filled, isFalse);
      expect(textFields[0].decoration?.fillColor, equals(Colors.transparent));
      expect(textFields[1].decoration?.fillColor, equals(Colors.white));

      await tester.ensureVisible(find.text('Deposit & Record'));
      await tester.tap(find.text('Deposit & Record'));
      await pumpModalSubmission(tester);

      // Must not show 'Bad state: Too many elements' and must complete immediately
      expect(find.textContaining('Too many elements'), findsNothing);
      expect(find.text('Confirm Income Received'), findsNothing);
      expect(find.textContaining('Received •'), findsOneWidget);

      final wallets = await database.walletDao.getAllWallets();
      expect(wallets.single.currentBalance, equals(511000.0));

      final txs = await database.transactionDao.getAllTransactions();
      expect(txs.length, equals(1));
      expect(txs.single.type, equals('income'));
      expect(txs.single.amount, equals(500000.0));

      await cleanupPlannerTree(tester);
    },
  );

  test(
    'CategoryDao getOrCreate helpers remain safe with duplicate or multilingual rows',
    () async {
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Gaji', type: 'income'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Salary', type: 'income'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Tagihan', type: 'expense'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Penyesuaian Saldo', type: 'expense'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Adjustment', type: 'expense'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Uncategorized', type: 'expense'),
      );
      await database.categoryDao.createCategory(
        CategoriesCompanion.insert(name: 'Uncategorized', type: 'expense'),
      );

      final preferredIncome = await database.categoryDao
          .getOrCreateIncomeCategory(preferredName: 'gaji');
      expect(preferredIncome.name, equals('Gaji'));

      final fallbackIncome = await database.categoryDao
          .getOrCreateIncomeCategory(preferredName: 'dari mbak');
      expect(fallbackIncome.type, equals('income'));

      final billsCat = await database.categoryDao.getOrCreateBillsCategory();
      expect(billsCat.type, equals('expense'));

      final adjCat = await database.categoryDao
          .getOrCreateAdjustmentCategory('expense');
      expect(adjCat.type, equals('expense'));

      final uncat = await database.categoryDao
          .getOrCreateUncategorizedCategory('expense');
      expect(uncat.name, equals('Uncategorized'));
    },
  );
}

