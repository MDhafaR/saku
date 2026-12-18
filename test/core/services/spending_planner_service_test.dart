import 'package:flutter_test/flutter_test.dart';
import 'package:saku/core/models/financial_target_model.dart';
import 'package:saku/core/models/planned_expense_model.dart';
import 'package:saku/core/services/notification_service.dart';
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

    test(
      '5. Anchor Payday Rollover (27 Nov -> 27 Dec): prior cycle paid bills & received inflows re-enter matrix and timeline',
      () {
        // Exact user real-world scenario on 27 Nov 2026:
        // - Anchor 'gaji' (27th, +1.000.000) received on 27 Nov -> balance = 1.028.543
        // - Intermediate 'dari mbak' (10th, +500.000) was received in prior cycle on 11 Nov -> next is 10 Dec
        // - Bill 'xl' (every 27d, -45.000) was paid in prior cycle on 6 Nov -> next is 3 Dec
        // - Bill 'listrik' (25th, -80.000) was paid in prior cycle on 25 Nov -> next is 25 Dec
        final today = DateTime(2026, 11, 27);

        final targets = [
          FinancialTarget(
            id: 'gaji',
            title: 'gaji',
            type: FinancialTargetType.repeat,
            dayOfMonth: 27,
            amount: 1000000.0,
            isPrimaryAnchor: true,
            isEnabled: true,
            isReceived: true,
            receivedDate: DateTime(2026, 11, 27, 5, 55),
            createdAt: DateTime(2026, 10, 1),
          ),
          FinancialTarget(
            id: 'dari_mbak',
            title: 'dari mbak',
            type: FinancialTargetType.repeat,
            dayOfMonth: 10,
            amount: 500000.0,
            isPrimaryAnchor: false,
            isEnabled: true,
            isReceived: true,
            receivedDate: DateTime(2026, 11, 11, 9, 0),
            createdAt: DateTime(2026, 10, 1),
          ),
        ];

        final expenses = [
          PlannedExpense(
            id: 'xl',
            title: 'xl',
            amount: 45000.0,
            type: PlannedExpenseType.interval,
            intervalDays: 27,
            startDate: DateTime(2026, 11, 6),
            isPaid: true,
            paidDate: DateTime(2026, 11, 6, 8, 0),
            isEnabled: true,
            createdAt: DateTime(2026, 10, 1),
          ),
          PlannedExpense(
            id: 'listrik',
            title: 'listrik',
            amount: 80000.0,
            type: PlannedExpenseType.repeat,
            dayOfMonth: 25,
            isPaid: true,
            paidDate: DateTime(2026, 11, 25, 10, 0),
            isEnabled: true,
            createdAt: DateTime(2026, 10, 1),
          ),
        ];

        final result = SpendingPlannerService.calculateRunway(
          targets,
          1028543.0,
          plannedExpenses: expenses,
          currentDate: today,
          isIndonesian: false,
        );

        expect(result.targetDate, DateTime(2026, 12, 27));
        expect(result.daysRemaining, 30);

        // Matrix must include 10 Dec (+500k) and 3 Dec (-45k) + 25 Dec (-80k) = -125k
        expect(result.intermediateInflows.map((t) => t.id), ['dari_mbak']);
        expect(result.totalUpcomingInflows, 500000.0);
        expect(result.intermediateOutflows.map((e) => e.id), containsAll(['xl', 'listrik']));
        expect(result.totalUpcomingOutflows, 125000.0);
        expect(result.effectivePool, 1403543.0);
        expect(result.dailyAllowance, closeTo(1403543.0 / 30, 0.01));

        // Timeline must contain: Current Balance (27 Nov), xl (3 Dec), dari mbak (10 Dec), listrik (25 Dec), gaji (27 Dec)
        expect(result.timelineEvents.length, 5);
        expect(result.timelineEvents[0].date, DateTime(2026, 11, 27));
        expect(result.timelineEvents[1].title, 'xl');
        expect(result.timelineEvents[1].date, DateTime(2026, 12, 3));
        expect(result.timelineEvents[2].title, 'dari mbak');
        expect(result.timelineEvents[2].date, DateTime(2026, 12, 10));
        expect(result.timelineEvents[3].title, 'listrik');
        expect(result.timelineEvents[3].date, DateTime(2026, 12, 25));
        expect(result.timelineEvents[4].title, 'gaji');
        expect(result.timelineEvents[4].date, DateTime(2026, 12, 27));
        expect(result.timelineEvents[4].isAnchor, isTrue);
      },
    );

    test(
      '6. Early Anchor Receipt (e.g. salary 27th received early on 25 Nov) immediately starts next cycle to 27 Dec',
      () {
        final today = DateTime(2026, 11, 25);
        final targets = [
          FinancialTarget(
            id: 'gaji',
            title: 'gaji',
            type: FinancialTargetType.repeat,
            dayOfMonth: 27,
            amount: 1000000.0,
            isPrimaryAnchor: true,
            isEnabled: true,
            isReceived: true,
            receivedDate: DateTime(2026, 11, 25, 14, 0),
            createdAt: DateTime(2026, 10, 1),
          ),
          FinancialTarget(
            id: 'dari_mbak',
            title: 'dari mbak',
            type: FinancialTargetType.repeat,
            dayOfMonth: 10,
            amount: 500000.0,
            isEnabled: true,
            isReceived: true,
            receivedDate: DateTime(2026, 11, 10, 9, 0),
            createdAt: DateTime(2026, 10, 1),
          ),
        ];

        final result = SpendingPlannerService.calculateRunway(
          targets,
          1000000.0,
          currentDate: today,
        );

        // Advances immediately to 27 Dec (32 days from 25 Nov) and includes 10 Dec inflow
        expect(result.targetDate, DateTime(2026, 12, 27));
        expect(result.daysRemaining, 32);
        expect(result.totalUpcomingInflows, 500000.0);
        expect(result.effectivePool, 1500000.0);
      },
    );

    test(
      '7. Interval bill (xl Every 27 d) paid late or early anchors next 27-day due date from paidDate & schedules next reminder immediately',
      () {
        // Case A: xl originally due 3 Dec (startDate: 6 Nov, interval: 27), paid 1 day late on 4 Dec
        final xlPaidLate = PlannedExpense(
          id: 'xl',
          title: 'xl',
          amount: 45000.0,
          type: PlannedExpenseType.interval,
          intervalDays: 27,
          startDate: DateTime(2026, 11, 6),
          isPaid: true,
          paidDate: DateTime(2026, 12, 4, 11, 35),
          isEnabled: true,
          remindNotification: true,
          createdAt: DateTime(2026, 10, 1),
        );

        // Next due date must be 4 Dec + 27d = 31 Dec 2026 (NOT 30 Dec)
        expect(xlPaidLate.getNextOccurrence(DateTime(2026, 12, 4)), DateTime(2026, 12, 31));
        expect(xlPaidLate.getNextOccurrence(DateTime(2026, 12, 18)), DateTime(2026, 12, 31));

        // Notification must remain scheduled for 31 Dec 2026 at 08:00 even while isPaid == true!
        expect(xlPaidLate.shouldScheduleReminder, isTrue);
        expect(
          NotificationService.computeNextBillReminderDateTime(
            xlPaidLate,
            now: DateTime(2026, 12, 4, 11, 39),
          ),
          DateTime(2026, 12, 31, 8, 0),
        );
        expect(
          NotificationService.computeNextBillReminderDateTime(
            xlPaidLate,
            now: DateTime(2026, 12, 18, 14, 16),
          ),
          DateTime(2026, 12, 31, 8, 0),
        );

        // On 27 Dec cycle rollover, xl becomes unpaid for the new [27 Dec, 27 Jan) cycle with due date 31 Dec
        expect(
          xlPaidLate.isPaidInCycle(
            cycleStart: DateTime(2026, 12, 27),
            referenceDate: DateTime(2026, 12, 27),
          ),
          isFalse,
        );
        expect(
          xlPaidLate.getNextOccurrenceInCycle(
            DateTime(2026, 12, 27),
            cycleStart: DateTime(2026, 12, 27),
          ),
          DateTime(2026, 12, 31),
        );

        // Case B: Paying 1 day EARLY (due 31 Dec, renewed early on 30 Dec so internet doesn't cut off)
        final xlPaidEarly = xlPaidLate.copyWith(
          startDate: DateTime(2026, 12, 4),
          isPaid: true,
          paidDate: DateTime(2026, 12, 30, 19, 0),
        );

        // Next due date must be 30 Dec + 27d = 26 Jan 2027 (NOT 31 Dec tomorrow!)
        expect(xlPaidEarly.getNextOccurrence(DateTime(2026, 12, 30)), DateTime(2027, 1, 26));
        expect(
          NotificationService.computeNextBillReminderDateTime(
            xlPaidEarly,
            now: DateTime(2026, 12, 30, 19, 5),
          ),
          DateTime(2027, 1, 26, 8, 0),
        );

        // Case C: One-time (once) paid bill must NOT schedule future reminders
        final oncePaid = PlannedExpense(
          id: 'once_bill',
          title: 'Servis Motor',
          amount: 150000,
          type: PlannedExpenseType.once,
          specificDate: DateTime(2026, 12, 20),
          isPaid: true,
          paidDate: DateTime(2026, 12, 18),
          isEnabled: true,
          remindNotification: true,
          createdAt: DateTime(2026, 12, 1),
        );
        expect(oncePaid.shouldScheduleReminder, isFalse);
        expect(NotificationService.computeNextBillReminderDateTime(oncePaid), isNull);
      },
    );
  });
}
