import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saku/core/models/financial_target_model.dart';
import 'package:saku/core/models/planned_expense_model.dart';
import 'package:saku/core/services/spending_planner_service.dart';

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

    test('calculateRunway handles day-of target (Hari-H)', () {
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
      final totalBalance = 250000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: now,
      );

      expect(result.status, equals(RunwayStatus.reachedToday));
      expect(result.daysRemaining, equals(0));
      expect(result.headlineMessage, contains('Hari ini adalah hari Gaji Kantor!'));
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
}
