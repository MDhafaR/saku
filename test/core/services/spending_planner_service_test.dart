import 'package:flutter_test/flutter_test.dart';
import 'package:saku/core/models/financial_target_model.dart';
import 'package:saku/core/models/planned_expense_model.dart';
import 'package:saku/core/services/spending_planner_service.dart';

void main() {
  group('SpendingPlannerService - Smart Multi-Income & Multi-Expense Runway Tests', () {
    test('1. User scenario: Gajian 27 (1jt) + Gajian 10 (500k) surviving until 27th next month', () {
      // Simulasikan hari ini adalah 28 September
      final today = DateTime(2026, 9, 28);

      final targets = [
        // Primary Anchor: Gajian 27 tiap bulan
        FinancialTarget(
          id: 'payday_primary',
          title: 'Gajian Pokok',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          amount: 1000000.0,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: today,
        ),
        // Intermediate Inflow: Gajian kedua 10 tiap bulan
        FinancialTarget(
          id: 'payday_secondary',
          title: 'Gajian Proyek',
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          amount: 500000.0,
          isPrimaryAnchor: false,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      // Saldo dompet saat ini adalah 1.000.000
      final totalBalance = 1000000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        currentDate: today,
      );

      // Primary target date harus 27 Oktober 2026 (29 hari dari 28 Sept)
      expect(result.targetDate, DateTime(2026, 10, 27));
      expect(result.daysRemaining, 29);

      // Intermediate inflow yang terdeteksi adalah tgl 10 Okt (+500k)
      expect(result.intermediateInflows.length, 1);
      expect(result.totalUpcomingInflows, 500000.0);
      expect(result.totalUpcomingOutflows, 0.0);

      // Effective pool = 1.000.000 (saldo awal) + 500.000 (pemasukan tgl 10) = 1.500.000
      expect(result.effectivePool, 1500000.0);

      // Daily allowance = 1.500.000 / 29 hari = 51.724,13...
      final expectedDaily = 1500000.0 / 29;
      expect(result.dailyAllowance, closeTo(expectedDaily, 0.01));
      expect(result.status, RunwayStatus.moderate);
    });

    test('2. Multi-Income with Planned Expenses (Wifi & Beli Sepatu)', () {
      final today = DateTime(2026, 9, 28);

      final targets = [
        FinancialTarget(
          id: 'payday_primary',
          title: 'Gajian Pokok',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          amount: 1000000.0,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: today,
        ),
        FinancialTarget(
          id: 'payday_secondary',
          title: 'Gajian Proyek',
          type: FinancialTargetType.repeat,
          dayOfMonth: 10,
          amount: 500000.0,
          isPrimaryAnchor: false,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      final plannedExpenses = [
        // Tagihan wifi tgl 5: 300.000
        PlannedExpense(
          id: 'exp_wifi',
          title: 'Tagihan Wifi',
          amount: 300000.0,
          type: PlannedExpenseType.repeat,
          dayOfMonth: 5,
          isPaid: false,
          isEnabled: true,
          createdAt: today,
        ),
        // Rencana beli sepatu tgl 12: 200.000
        PlannedExpense(
          id: 'exp_shoes',
          title: 'Beli Sepatu',
          amount: 200000.0,
          type: PlannedExpenseType.once,
          specificDate: DateTime(2026, 10, 12),
          isPaid: false,
          isEnabled: true,
          createdAt: today,
        ),
        // Pengeluaran yang sudah dibayar (isPaid = true) -> TIDAK boleh memotong lagi
        PlannedExpense(
          id: 'exp_paid',
          title: 'Beli Baju',
          amount: 150000.0,
          type: PlannedExpenseType.once,
          specificDate: DateTime(2026, 10, 2),
          isPaid: true,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      final totalBalance = 1000000.0;

      final result = SpendingPlannerService.calculateRunway(
        targets,
        totalBalance,
        plannedExpenses: plannedExpenses,
        currentDate: today,
      );

      // Total upcoming inflows = 500.000
      expect(result.totalUpcomingInflows, 500000.0);
      // Total upcoming outflows = 300.000 + 200.000 = 500.000 (exp_paid diabaikan)
      expect(result.totalUpcomingOutflows, 500000.0);
      expect(result.intermediateOutflows.length, 2);

      // Effective pool = 1.000.000 + 500.000 - 500.000 = 1.000.000
      expect(result.effectivePool, 1000000.0);

      // Daily allowance = 1.000.000 / 29 = 34.482,75...
      final expectedDaily = 1000000.0 / 29;
      expect(result.dailyAllowance, closeTo(expectedDaily, 0.01));

      // Timeline events generated
      expect(result.timelineEvents.length, greaterThanOrEqualTo(4));
    });

    test('3. Hari-H Repeat Target rolls over to next month cycle', () {
      final today = DateTime(2026, 10, 27);
      final targets = [
        FinancialTarget(
          id: 'payday_primary',
          title: 'Gajian Pokok',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      final result = SpendingPlannerService.calculateRunway(
        targets,
        620000.0,
        currentDate: today,
      );

      // On 27 Oct, repeat target rolls over to 27 Nov (31 days)
      expect(result.daysRemaining, 31);
      expect(result.dailyAllowance, 20000.0);
      expect(result.adviceMessage, contains('Hari ini gajian tiba!'));
    });

    test('3b. Hari-H Once Target marks reachedToday (shortestDays == 0)', () {
      final today = DateTime(2026, 10, 27);
      final targets = [
        FinancialTarget(
          id: 'bonus_once',
          title: 'Bonus Proyek',
          type: FinancialTargetType.once,
          specificDate: today,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      final result = SpendingPlannerService.calculateRunway(
        targets,
        500000.0,
        currentDate: today,
      );

      expect(result.status, RunwayStatus.reachedToday);
      expect(result.daysRemaining, 0);
      expect(result.headlineMessage, contains('Hari ini'));
    });

    test('4. PlannedExpense interval (Tiap N Hari) correctly calculates next occurrence and deducts effective pool', () {
      final today = DateTime(2026, 10, 1);
      final targets = [
        FinancialTarget(
          id: 'payday',
          title: 'Gajian',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: today,
        ),
      ];

      final intervalExpense = PlannedExpense(
        id: 'bill_gym',
        title: 'Gym Membership Tiap 14 Hari',
        amount: 150000.0,
        type: PlannedExpenseType.interval,
        intervalDays: 14,
        startDate: DateTime(2026, 9, 24), // 7 hari lalu, jatuh tempo berikutnya 8 Oktober
        createdAt: today,
      );

      final nextOcc = intervalExpense.getNextOccurrence(today);
      expect(nextOcc, DateTime(2026, 10, 8));

      final result = SpendingPlannerService.calculateRunway(
        targets,
        1000000.0,
        plannedExpenses: [intervalExpense],
        currentDate: today,
      );

      expect(result.intermediateOutflows.length, 1);
      expect(result.totalUpcomingOutflows, 150000.0);
      expect(result.effectivePool, 850000.0);
    });
  });
}
