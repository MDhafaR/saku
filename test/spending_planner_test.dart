import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saku/core/models/financial_target_model.dart';
import 'package:saku/core/models/planned_expense_model.dart';
import 'package:saku/core/services/notification_service.dart';
import 'package:saku/core/services/spending_planner_service.dart';
import 'package:saku/features/planner/presentation/widgets/due_bill_reminder_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });
  group('FinancialTarget Model Tests', () {
    test('getNextOccurrence for monthly repeat target in the future of current month', () {
      final target = FinancialTarget(
        id: 't1',
        title: 'Gaji Kantor',
        type: FinancialTargetType.repeat,
        dayOfMonth: 25,
        isEnabled: true,
        createdAt: DateTime(2026, 9, 1),
      );

      final now = DateTime(2026, 9, 16);
      final nextOccur = target.getNextOccurrence(now);

      expect(nextOccur, equals(DateTime(2026, 9, 25)));
    });

    test('getNextOccurrence for monthly repeat target that already passed in current month', () {
      final target = FinancialTarget(
        id: 't1',
        title: 'Gaji Kantor',
        type: FinancialTargetType.repeat,
        dayOfMonth: 10,
        isEnabled: true,
        createdAt: DateTime(2026, 9, 1),
      );

      final now = DateTime(2026, 9, 16);
      final nextOccur = target.getNextOccurrence(now);

      expect(nextOccur, equals(DateTime(2026, 10, 10)));
    });

    test('getNextOccurrence for once target in the future', () {
      final target = FinancialTarget(
        id: 't2',
        title: 'Project Freelance',
        type: FinancialTargetType.once,
        specificDate: DateTime(2026, 10, 5),
        isEnabled: true,
        createdAt: DateTime(2026, 9, 1),
      );

      final now = DateTime(2026, 9, 16);
      final nextOccur = target.getNextOccurrence(now);

      expect(nextOccur, equals(DateTime(2026, 10, 5)));
    });

    test('getNextOccurrence for once target that already expired', () {
      final target = FinancialTarget(
        id: 't3',
        title: 'Project Lama',
        type: FinancialTargetType.once,
        specificDate: DateTime(2026, 9, 10),
        isEnabled: true,
        createdAt: DateTime(2026, 9, 1),
      );

      final now = DateTime(2026, 9, 16);
      final nextOccur = target.getNextOccurrence(now);

      expect(nextOccur, isNull);
    });
  });

  group('SpendingPlannerService Runway Calculation Tests', () {
    test('calculateRunway calculates daily allowance correctly', () {
      final targets = [
        FinancialTarget(
          id: 't1',
          title: 'Gaji Akhir Bulan',
          type: FinancialTargetType.repeat,
          dayOfMonth: 26,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      // Now is 16 Sept -> 26 Sept is 10 days away
      final now = DateTime(2026, 9, 16);
      final totalBalance = 1000000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: now,
      );

      expect(result.status, equals(RunwayStatus.safe));
      expect(result.daysRemaining, equals(10));
      expect(result.dailyAllowance, equals(100000.0));
      expect(result.headlineMessage, contains('100.000'));
    });

    test('calculateRunway handles day-of repeat target (Hari-H) by rolling over to next cycle', () {
      final targets = [
        FinancialTarget(
          id: 't1',
          title: 'Gaji Kantor',
          type: FinancialTargetType.repeat,
          dayOfMonth: 16,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 9, 16);
      final totalBalance = 900000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: now,
      );

      // On 16 Sept, the 16th is today, so the next anchor is 16 October (30 days)
      expect(result.daysRemaining, equals(30));
      expect(result.dailyAllowance, equals(30000.0));
      expect(result.headlineMessage, equals('Rp 30.000 / hari'));
      expect(result.adviceMessage, contains('Hari ini gajian tiba!'));
      expect(result.adviceMessage, contains('16'));
    });

    test('calculateRunway handles day-of once target (Hari-H)', () {
      final targets = [
        FinancialTarget(
          id: 't_once_today',
          title: 'Bonus Proyek',
          type: FinancialTargetType.once,
          specificDate: DateTime(2026, 9, 16),
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 9, 16);
      final totalBalance = 250000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: now,
      );

      expect(result.status, equals(RunwayStatus.reachedToday));
      expect(result.daysRemaining, equals(0));
      expect(result.headlineMessage, contains('Hari ini adalah hari Bonus Proyek!'));
    });

    test('calculateRunway prioritizes the nearest active target among multiple', () {
      final targets = [
        FinancialTarget(
          id: 't_repeat',
          title: 'Gaji Bulanan',
          type: FinancialTargetType.repeat,
          dayOfMonth: 30, // 14 days away from 16 Sept
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 't_once',
          title: 'Proyekan Kilat',
          type: FinancialTargetType.once,
          specificDate: DateTime(2026, 9, 21), // 5 days away from 16 Sept
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 9, 16);
      final totalBalance = 500000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: now,
      );

      expect(result.nextTarget?.id, equals('t_once'));
      expect(result.daysRemaining, equals(5));
      expect(result.dailyAllowance, equals(100000.0));
    });

    test('calculateRunway with Primary Anchor and Intermediate Multi-Inflow', () {
      // User scenario:
      // Current Date: 28 September (the day after payday 27 Sept)
      // Primary Anchor: Payday 27th next month (27 October) -> 29 days
      // Intermediate Payday: 10th of month (10 October) -> +Rp 500.000
      // Current Balance: Rp 1.000.000
      // Expected Pool = Rp 1.000.000 + Rp 500.000 = Rp 1.500.000
      // Safe Daily Allowance = 1.500.000 / 29 = ~Rp 51.724 / day
      final targets = [
        FinancialTarget(
          id: 'payday_primary',
          title: 'Gajian Utama 27',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          amount: 1000000,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'payday_mid',
          title: 'Side Job 10',
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          isPrimaryAnchor: false,
          amount: 500000,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 9, 28);
      final currentBalance = 1000000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        currentBalance,
        currentDate: now,
      );

      expect(result.nextTarget?.id, equals('payday_primary'));
      expect(result.daysRemaining, equals(29));
      expect(result.totalUpcomingInflows, equals(500000.0));
      expect(result.effectivePool, equals(1500000.0));
      expect(result.dailyAllowance, closeTo(1500000.0 / 29, 0.01));
      expect(result.status, equals(RunwayStatus.moderate));
    });

    test('calculateRunway with Planned Expense / Bill deductions', () {
      // Current Balance: Rp 1.000.000
      // Target: 27 October (10 days away from 17 Oct)
      // Planned Expense: Wifi on 20 Oct = Rp 300.000 (unpaid)
      // Effective Pool = 1.000.000 - 300.000 = Rp 700.000
      // Daily Allowance = 700.000 / 10 = Rp 70.000 / day
      final targets = [
        FinancialTarget(
          id: 'payday_primary',
          title: 'Gajian 27',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final plannedExpenses = [
        PlannedExpense(
          id: 'exp_wifi',
          title: 'Indihome Wifi',
          type: PlannedExpenseType.repeat,
          dayOfMonth: 20,
          amount: 300000,
          isPaid: false,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        PlannedExpense(
          id: 'exp_paid',
          title: 'Listrik (Sudah Bayar)',
          type: PlannedExpenseType.repeat,
          dayOfMonth: 18,
          amount: 200000,
          isPaid: true, // Should NOT be deducted
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 10, 17);
      final currentBalance = 1000000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        currentBalance,
        plannedExpenses: plannedExpenses,
        currentDate: now,
      );

      expect(result.daysRemaining, equals(10));
      expect(result.totalUpcomingOutflows, equals(300000.0));
      expect(result.effectivePool, equals(700000.0));
      expect(result.dailyAllowance, equals(70000.0));
    });

    test('RunwayCalculationResult generates timelineEvents accurately', () {
      final targets = [
        FinancialTarget(
          id: 'target_anchor',
          title: 'Gajian Utama',
          type: FinancialTargetType.repeat,
          dayOfMonth: 20,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'target_inflow',
          title: 'Bonus Proyek',
          type: FinancialTargetType.once,
          specificDate: DateTime(2026, 10, 18),
          amount: 200000,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final expenses = [
        PlannedExpense(
          id: 'exp_bill',
          title: 'Tagihan Listrik',
          type: PlannedExpenseType.once,
          specificDate: DateTime(2026, 10, 17),
          amount: 100000,
          isPaid: false,
          isEnabled: true,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 10, 15);
      final runway = SpendingPlannerService.calculateRunway(
        targets,
        500000.0,
        plannedExpenses: expenses,
        currentDate: now,
      );

      expect(runway.timelineEvents.isNotEmpty, isTrue);
      expect(runway.timelineEvents.any((e) => e.title.contains('Listrik')), isTrue);
      expect(runway.timelineEvents.any((e) => e.title.contains('Bonus')), isTrue);
    });
  });

  group('PlannedExpense Notification & Serialization Tests', () {
    test('remindNotification defaults to false', () {
      final expense = PlannedExpense(
        id: 'exp_1',
        title: 'Wifi',
        amount: 350000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 10,
        createdAt: DateTime(2026, 9, 1),
      );

      expect(expense.remindNotification, isFalse);
    });

    test('remindNotification can be set to true and copied with copyWith', () {
      final expense = PlannedExpense(
        id: 'exp_1',
        title: 'Wifi',
        amount: 350000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 10,
        remindNotification: true,
        createdAt: DateTime(2026, 9, 1),
      );

      expect(expense.remindNotification, isTrue);

      final toggledOff = expense.copyWith(remindNotification: false);
      expect(toggledOff.remindNotification, isFalse);
      expect(toggledOff.title, equals('Wifi'));
    });

    test('PlannedExpense serialization preserves remindNotification', () {
      final expense = PlannedExpense(
        id: 'exp_notif',
        title: 'Listrik PLN',
        amount: 250000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 5,
        remindNotification: true,
        createdAt: DateTime(2026, 9, 1),
      );

      final map = expense.toMap();
      expect(map['remindNotification'], isTrue);

      final fromMap = PlannedExpense.fromMap(map);
      expect(fromMap.remindNotification, isTrue);

      final jsonStr = expense.toJson();
      final fromJson = PlannedExpense.fromJson(jsonStr);
      expect(fromJson.remindNotification, isTrue);
      expect(fromJson.title, equals('Listrik PLN'));
    });

    test('PlannedExpense.fromMap falls back gracefully when remindNotification is absent (backward compatibility)', () {
      final legacyMap = {
        'id': 'exp_legacy',
        'title': 'Sewa Kost',
        'amount': 1500000.0,
        'type': 'repeat',
        'dayOfMonth': 1,
        'isPaid': false,
        'isEnabled': true,
        'createdAt': '2026-09-01T00:00:00.000',
      };

      final parsed = PlannedExpense.fromMap(legacyMap);
      expect(parsed.remindNotification, isFalse);
      expect(parsed.title, equals('Sewa Kost'));
    });

    test('NotificationService.getBillNotificationId produces unique deterministic IDs', () {
      final id1 = NotificationService.getBillNotificationId('bill_wifi');
      final id2 = NotificationService.getBillNotificationId('bill_wifi');
      final id3 = NotificationService.getBillNotificationId('bill_electricity');

      expect(id1, equals(id2));
      expect(id1, isNot(equals(id3)));
      expect(id1 >= 10000, isTrue);
    });
  });

  group('PlannedExpense Payment & Transaction Tracking Tests', () {
    test('PlannedExpense serialization preserves paidTransactionId, paidWalletId, and paidDate', () {
      final payDate = DateTime(2026, 10, 27, 10, 30);
      final expense = PlannedExpense(
        id: 'bill_smartfren',
        title: 'smartfren',
        amount: 60500,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 19,
        isPaid: true,
        paidTransactionId: 42,
        paidWalletId: 2,
        paidDate: payDate,
        createdAt: DateTime(2026, 9, 1),
      );

      final map = expense.toMap();
      expect(map['paidTransactionId'], equals(42));
      expect(map['paidWalletId'], equals(2));
      expect(map['paidDate'], equals(payDate.toIso8601String()));

      final fromMap = PlannedExpense.fromMap(map);
      expect(fromMap.paidTransactionId, equals(42));
      expect(fromMap.paidWalletId, equals(2));
      expect(fromMap.paidDate, equals(payDate));
      expect(fromMap.isPaid, isTrue);

      final jsonStr = expense.toJson();
      final fromJson = PlannedExpense.fromJson(jsonStr);
      expect(fromJson.paidTransactionId, equals(42));
      expect(fromJson.paidWalletId, equals(2));
      expect(fromJson.paidDate, equals(payDate));
    });

    test('PlannedExpense.fromMap falls back gracefully when payment fields are absent', () {
      final legacyMap = {
        'id': 'bill_legacy',
        'title': 'XL Axiata',
        'amount': 45000.0,
        'type': 'interval',
        'intervalDays': 28,
        'isPaid': false,
        'isEnabled': true,
        'createdAt': '2026-10-01T00:00:00.000',
      };

      final parsed = PlannedExpense.fromMap(legacyMap);
      expect(parsed.paidTransactionId, isNull);
      expect(parsed.paidWalletId, isNull);
      expect(parsed.paidDate, isNull);
      expect(parsed.isPaid, isFalse);
    });

    test('copyWith can update payment metadata and clear them with clearPaidTransaction', () {
      final initial = PlannedExpense(
        id: 'bill_listrik',
        title: 'listrik',
        amount: 80000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 25,
        createdAt: DateTime(2026, 10, 1),
      );

      final payDate = DateTime(2026, 10, 25, 14, 0);
      final paid = initial.copyWith(
        isPaid: true,
        paidTransactionId: 99,
        paidWalletId: 1,
        paidDate: payDate,
      );

      expect(paid.isPaid, isTrue);
      expect(paid.paidTransactionId, equals(99));
      expect(paid.paidWalletId, equals(1));
      expect(paid.paidDate, equals(payDate));

      // Revert / unmark as paid
      final unpaid = paid.copyWith(
        isPaid: false,
        clearPaidTransaction: true,
      );

      expect(unpaid.isPaid, isFalse);
      expect(unpaid.paidTransactionId, isNull);
      expect(unpaid.paidWalletId, isNull);
      expect(unpaid.paidDate, isNull);
    });

    test('PlannedExpense.isPaidForDate checks payment strictly within cycle', () {
      final monthlyExpense = PlannedExpense(
        id: 'bill_repeat',
        title: 'Netflix',
        amount: 186000,
        type: PlannedExpenseType.repeat,
        dayOfMonth: 15,
        isPaid: true,
        paidDate: DateTime(2026, 10, 15, 9, 0),
        createdAt: DateTime(2026, 9, 1),
      );

      // Paid for October 2026
      expect(monthlyExpense.isPaidForDate(DateTime(2026, 10, 15)), isTrue);
      expect(monthlyExpense.isPaidForDate(DateTime(2026, 10, 27)), isTrue);

      // For November 2026, it should be considered UNPAID (returns next month)
      expect(monthlyExpense.isPaidForDate(DateTime(2026, 11, 1)), isFalse);
      expect(monthlyExpense.isPaidForDate(DateTime(2026, 11, 15)), isFalse);

      // When paid, next occurrence moves to November
      expect(monthlyExpense.getNextOccurrence(DateTime(2026, 10, 15)), equals(DateTime(2026, 11, 15)));
    });

    test('SpendingPlannerService.getPlannedExpenses automatically rolls over prior month payments', () async {
      // Simulate bill was paid in September
      final bills = [
        PlannedExpense(
          id: 'bill_spotify',
          title: 'Spotify',
          amount: 55000,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 5,
          isPaid: true,
          paidDate: DateTime(2026, 9, 5, 10, 0),
          paidTransactionId: 101,
          createdAt: DateTime(2026, 8, 1),
        ),
      ];

      SharedPreferences.setMockInitialValues({
        'saku_planned_expenses_v1': json.encode(bills.map((b) => b.toMap()).toList()),
      });

      // Loading it in October 2026
      final loaded = await SpendingPlannerService.getPlannedExpenses();
      final spotify = loaded.firstWhere((e) => e.id == 'bill_spotify');

      // Should automatically be reset for October!
      expect(spotify.isPaid, isFalse);
      expect(spotify.paidDate, isNull);
      expect(spotify.paidTransactionId, isNull);
    });
  });

  group('Hari-H Due Bills & DueBillReminderService Tests', () {
    test('getBillsDueToday filters bills due on current date and ignores paid or disabled ones', () async {
      final bills = [
        PlannedExpense(
          id: 'bill_due_today',
          title: 'Internet Indihome',
          amount: 350000,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 27,
          isEnabled: true,
          isPaid: false,
          createdAt: DateTime(2026, 9, 1),
        ),
        PlannedExpense(
          id: 'bill_already_paid',
          title: 'Listrik PLN',
          amount: 200000,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 27,
          isEnabled: true,
          isPaid: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        PlannedExpense(
          id: 'bill_disabled',
          title: 'Spotify Family',
          amount: 86000,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 27,
          isEnabled: false,
          isPaid: false,
          createdAt: DateTime(2026, 9, 1),
        ),
        PlannedExpense(
          id: 'bill_tomorrow',
          title: 'Asuransi',
          amount: 500000,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 28,
          isEnabled: true,
          isPaid: false,
          createdAt: DateTime(2026, 9, 1),
        ),
        PlannedExpense(
          id: 'bill_once_due_today',
          title: 'Pajak STNK',
          amount: 400000,
          type: PlannedExpenseType.once,
          specificDate: DateTime(2026, 10, 27),
          isEnabled: true,
          isPaid: false,
          createdAt: DateTime(2026, 10, 1),
        ),
      ];

      SharedPreferences.setMockInitialValues({
        'saku_planned_expenses_v1': json.encode(bills.map((b) => b.toMap()).toList()),
      });

      final testDate = DateTime(2026, 10, 27, 0, 15);
      final dueToday = await SpendingPlannerService.getBillsDueToday(currentDate: testDate);

      expect(dueToday.length, equals(2));
      expect(dueToday.map((e) => e.id), containsAll(['bill_due_today', 'bill_once_due_today']));
      expect(dueToday.map((e) => e.id), isNot(contains('bill_already_paid')));
      expect(dueToday.map((e) => e.id), isNot(contains('bill_disabled')));
      expect(dueToday.map((e) => e.id), isNot(contains('bill_tomorrow')));
    });

    test('DueBillReminderService dismisses bills for active session and resets cleanly', () {
      DueBillReminderService.resetSession();

      expect(DueBillReminderService.isDismissed('bill_1'), isFalse);
      expect(DueBillReminderService.isDismissed('bill_2'), isFalse);

      DueBillReminderService.dismissForSession('bill_1');

      expect(DueBillReminderService.isDismissed('bill_1'), isTrue);
      expect(DueBillReminderService.isDismissed('bill_2'), isFalse);

      DueBillReminderService.resetSession();

      expect(DueBillReminderService.isDismissed('bill_1'), isFalse);
    });
  });

  group('FinancialTarget Receipt & Inflow Lifecycle Tests', () {
    test('FinancialTarget serialization preserves isReceived, receivedTransactionId, receivedWalletId, and receivedDate', () {
      final recDate = DateTime(2026, 10, 27, 9, 30);
      final target = FinancialTarget(
        id: 'salary_oct',
        title: 'Gaji Kantor',
        type: FinancialTargetType.repeat,
        dayOfMonth: 27,
        amount: 5000000,
        isReceived: true,
        receivedTransactionId: 77,
        receivedWalletId: 1,
        receivedDate: recDate,
        createdAt: DateTime(2026, 9, 1),
      );

      final map = target.toMap();
      expect(map['isReceived'], isTrue);
      expect(map['receivedTransactionId'], equals(77));
      expect(map['receivedWalletId'], equals(1));
      expect(map['receivedDate'], equals(recDate.toIso8601String()));

      final fromMap = FinancialTarget.fromMap(map);
      expect(fromMap.isReceived, isTrue);
      expect(fromMap.receivedTransactionId, equals(77));
      expect(fromMap.receivedWalletId, equals(1));
      expect(fromMap.receivedDate, equals(recDate));

      final jsonStr = target.toJson();
      final fromJson = FinancialTarget.fromJson(jsonStr);
      expect(fromJson.isReceived, isTrue);
      expect(fromJson.receivedTransactionId, equals(77));
      expect(fromJson.receivedWalletId, equals(1));
      expect(fromJson.receivedDate, equals(recDate));
    });

    test('FinancialTarget.fromMap falls back gracefully when receipt fields are absent (backward compatibility)', () {
      final legacyMap = {
        'id': 'target_legacy',
        'title': 'Gaji Kantor',
        'type': 'repeat',
        'dayOfMonth': 25,
        'amount': 3000000.0,
        'isPrimaryAnchor': true,
        'isEnabled': true,
        'createdAt': '2026-10-01T00:00:00.000',
      };

      final parsed = FinancialTarget.fromMap(legacyMap);
      expect(parsed.isReceived, isFalse);
      expect(parsed.receivedTransactionId, isNull);
      expect(parsed.receivedWalletId, isNull);
      expect(parsed.receivedDate, isNull);
    });

    test('FinancialTarget.isReceivedForDate checks receipt strictly within cycle', () {
      final target = FinancialTarget(
        id: 'target_repeat',
        title: 'Gaji',
        amount: 4000000,
        type: FinancialTargetType.repeat,
        dayOfMonth: 27,
        isReceived: true,
        receivedDate: DateTime(2026, 10, 27, 8, 0),
        createdAt: DateTime(2026, 9, 1),
      );

      // Diterima untuk siklus Oktober 2026
      expect(target.isReceivedForDate(DateTime(2026, 10, 27)), isTrue);
      expect(target.isReceivedForDate(DateTime(2026, 10, 31)), isTrue);

      // Untuk November 2026, otomatis belum diterima (siklus baru)
      expect(target.isReceivedForDate(DateTime(2026, 11, 1)), isFalse);
      expect(target.isReceivedForDate(DateTime(2026, 11, 27)), isFalse);
    });

    test('SpendingPlannerService.getTargets automatically rolls over prior month received targets', () async {
      final targets = [
        FinancialTarget(
          id: 'target_sidejob',
          title: 'Honor Proyek',
          amount: 1500000,
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          isReceived: true,
          receivedDate: DateTime(2026, 9, 10, 11, 0),
          receivedTransactionId: 50,
          createdAt: DateTime(2026, 8, 1),
        ),
      ];

      SharedPreferences.setMockInitialValues({
        'saku_financial_targets_v1': json.encode(targets.map((t) => t.toMap()).toList()),
      });

      // Loading it in October 2026
      final loaded = await SpendingPlannerService.getTargets();
      final sidejob = loaded.firstWhere((t) => t.id == 'target_sidejob');

      expect(sidejob.isReceived, isFalse);
      expect(sidejob.receivedDate, isNull);
      expect(sidejob.receivedTransactionId, isNull);
    });

    test('SpendingPlannerService.getInflowsDueToday filters active targets due today and ignores received or disabled ones', () async {
      final targets = [
        FinancialTarget(
          id: 'inflow_due_today',
          title: 'Gaji Pokok',
          amount: 3000000,
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isEnabled: true,
          isReceived: false,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'inflow_already_received',
          title: 'Bonus Bulanan',
          amount: 500000,
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isEnabled: true,
          isReceived: true,
          receivedDate: DateTime(2026, 10, 27, 7, 0),
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'inflow_disabled',
          title: 'Deviden',
          amount: 200000,
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isEnabled: false,
          isReceived: false,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'inflow_tomorrow',
          title: 'Transfer Teman',
          amount: 100000,
          type: FinancialTargetType.repeat,
          dayOfMonth: 28,
          isEnabled: true,
          isReceived: false,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      SharedPreferences.setMockInitialValues({
        'saku_financial_targets_v1': json.encode(targets.map((t) => t.toMap()).toList()),
      });

      final testDate = DateTime(2026, 10, 27, 0, 15);
      final dueToday = await SpendingPlannerService.getInflowsDueToday(currentDate: testDate);

      expect(dueToday.length, equals(1));
      expect(dueToday.first.id, equals('inflow_due_today'));
    });

    test('calculateRunway excludes already received intermediate inflows to prevent double-counting', () {
      // Skenario Anti Double-Counting:
      // Current Date: 28 September
      // Primary Target: 27 October (29 days away)
      // Intermediate Target: 10 October (+Rp 500.000)
      // Case A: Belum diterima -> totalUpcomingInflows = 500.000
      final targetsUnreceived = [
        FinancialTarget(
          id: 'primary',
          title: 'Gajian 27',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'mid_inflow',
          title: 'Dari Mbak',
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          amount: 500000,
          isEnabled: true,
          isReceived: false,
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final now = DateTime(2026, 9, 28);
      final resA = SpendingPlannerService.calculateRunway(
        targetsUnreceived,
        1000000.0,
        currentDate: now,
      );
      expect(resA.totalUpcomingInflows, equals(500000.0));
      expect(resA.effectivePool, equals(1500000.0));

      // Case B: Sudah diterima (uang sudah masuk saldo dompet)
      // Saldo dompet sudah naik jadi 1.500.000, dan mid_inflow.isReceived = true
      final targetsReceived = [
        FinancialTarget(
          id: 'primary',
          title: 'Gajian 27',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          createdAt: DateTime(2026, 9, 1),
        ),
        FinancialTarget(
          id: 'mid_inflow',
          title: 'Dari Mbak',
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          amount: 500000,
          isEnabled: true,
          isReceived: true,
          receivedDate: DateTime(2026, 9, 28, 10, 0),
          createdAt: DateTime(2026, 9, 1),
        ),
      ];

      final resB = SpendingPlannerService.calculateRunway(
        targetsReceived,
        1500000.0, // Saldo dompet sudah bertambah
        currentDate: now,
      );
      // Harus 0 agar tidak dihitung dua kali (+2jt)!
      expect(resB.totalUpcomingInflows, equals(0.0));
      expect(resB.effectivePool, equals(1500000.0));
    });
  });
}
