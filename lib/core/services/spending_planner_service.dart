import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/financial_target_model.dart';
import '../models/planned_expense_model.dart';
import '../utils/currency_formatter.dart';
import 'notification_service.dart';
import 'saku_home_widget_service.dart';

enum RunwayStatus {
  safe,        // Jatah harian sangat cukup / surplus
  moderate,    // Jatah harian wajar
  tight,       // Jatah harian ketat / defisit
  reachedToday,// Hari ini adalah hari-H target pemasukan utama
  noTarget,    // Belum ada target aktif yang valid
}

class RunwayTimelineEvent {
  final DateTime date;
  final String title;
  final double amount;
  final bool isIncome;
  final bool isAnchor;
  final double projectedBalance;
  final String note;

  const RunwayTimelineEvent({
    required this.date,
    required this.title,
    required this.amount,
    required this.isIncome,
    this.isAnchor = false,
    required this.projectedBalance,
    required this.note,
  });
}

class RunwayCalculationResult {
  final FinancialTarget? nextTarget;
  final DateTime? targetDate;
  final int daysRemaining;
  final double dailyAllowance;
  final double totalBalance;
  final double totalUpcomingInflows;
  final double totalUpcomingOutflows;
  final double effectivePool;
  final String headlineMessage;
  final String adviceMessage;
  final RunwayStatus status;
  final List<RunwayTimelineEvent> timelineEvents;
  final List<FinancialTarget> intermediateInflows;
  final List<PlannedExpense> intermediateOutflows;

  const RunwayCalculationResult({
    this.nextTarget,
    this.targetDate,
    required this.daysRemaining,
    required this.dailyAllowance,
    required this.totalBalance,
    this.totalUpcomingInflows = 0.0,
    this.totalUpcomingOutflows = 0.0,
    this.effectivePool = 0.0,
    required this.headlineMessage,
    required this.adviceMessage,
    required this.status,
    this.timelineEvents = const [],
    this.intermediateInflows = const [],
    this.intermediateOutflows = const [],
  });
}

class SpendingPlannerService {
  static const String _targetsStorageKey = 'saku_financial_targets_v1';
  static const String _expensesStorageKey = 'saku_planned_expenses_v1';

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Target Pemasukan & Gajian (Inflows)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Mengambil semua daftar target pemasukan dari penyimpanan lokal
  static Future<List<FinancialTarget>> getTargets() async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = prefs.getString(_targetsStorageKey);

    if (rawJson == null || rawJson.trim().isEmpty) {
      // Inisialisasi target default pertama kali
      final defaultTargets = [
        FinancialTarget(
          id: 'default_end_of_month',
          title: 'Akhir Bulan / Gajian Utama',
          type: FinancialTargetType.repeat,
          dayOfMonth: 27,
          amount: 0.0,
          isPrimaryAnchor: true,
          isEnabled: true,
          createdAt: DateTime.now(),
        ),
      ];
      await saveAllTargets(defaultTargets);
      return defaultTargets;
    }

    try {
      final List<dynamic> list = json.decode(rawJson) as List<dynamic>;
      final targets = list.map((item) => FinancialTarget.fromMap(item as Map<String, dynamic>)).toList();

      // Rollover Bulanan Otomatis:
      // Jika target berulang (repeat) sudah diterima (isReceived = true) pada bulan lalu,
      // reset isReceived menjadi false agar kembali aktif sebagai target pemasukan di bulan baru.
      final now = DateTime.now();
      bool hasRollover = false;

      for (int i = 0; i < targets.length; i++) {
        final t = targets[i];
        if (!t.isReceived || t.receivedDate == null) continue;

        if (t.type == FinancialTargetType.repeat) {
          if (now.year > t.receivedDate!.year || (now.year == t.receivedDate!.year && now.month > t.receivedDate!.month)) {
            targets[i] = t.copyWith(
              isReceived: false,
              clearReceivedTransaction: true,
            );
            hasRollover = true;
          }
        } else if (t.type == FinancialTargetType.interval) {
          final interval = (t.intervalDays != null && t.intervalDays! > 0) ? t.intervalDays! : 28;
          if (now.difference(t.receivedDate!).inDays >= interval) {
            targets[i] = t.copyWith(
              isReceived: false,
              clearReceivedTransaction: true,
            );
            hasRollover = true;
          }
        }
      }

      if (hasRollover) {
        await saveAllTargets(targets);
      }

      return targets;
    } catch (_) {
      return [];
    }
  }

  /// Menyimpan seluruh list target ke SharedPreferences
  static Future<void> saveAllTargets(List<FinancialTarget> targets) async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = json.encode(targets.map((t) => t.toMap()).toList());
    await prefs.setString(_targetsStorageKey, rawJson);
    SakuHomeWidgetService.updateRunwayWidget(targets: targets);
  }

  /// Menambah atau memperbarui target tertentu
  static Future<void> saveTarget(FinancialTarget target) async {
    final current = await getTargets();
    final index = current.indexWhere((t) => t.id == target.id);

    // Jika target ini diatur sebagai anchor utama, nonaktifkan anchor target lain
    if (target.isPrimaryAnchor) {
      for (int i = 0; i < current.length; i++) {
        if (current[i].id != target.id) {
          current[i] = current[i].copyWith(isPrimaryAnchor: false);
        }
      }
    }

    if (index >= 0) {
      current[index] = target;
    } else {
      current.add(target);
    }
    await saveAllTargets(current);
  }

  /// Menghapus target berdasarkan ID
  static Future<void> deleteTarget(String id) async {
    final current = await getTargets();
    current.removeWhere((t) => t.id == id);
    await saveAllTargets(current);
  }

  /// Toggle status aktif/nonaktif target
  static Future<void> toggleTarget(String id, bool isEnabled) async {
    final current = await getTargets();
    final index = current.indexWhere((t) => t.id == id);
    if (index >= 0) {
      current[index] = current[index].copyWith(isEnabled: isEnabled);
      await saveAllTargets(current);
    }
  }

  /// Toggle status pencairan/penerimaan target pemasukan
  static Future<void> toggleReceivedTarget(
    String id,
    bool isReceived, {
    int? receivedTransactionId,
    int? receivedWalletId,
    DateTime? receivedDate,
    bool clearReceivedTransaction = false,
  }) async {
    final current = await getTargets();
    final index = current.indexWhere((t) => t.id == id);
    if (index >= 0) {
      current[index] = current[index].copyWith(
        isReceived: isReceived,
        receivedTransactionId: receivedTransactionId,
        receivedWalletId: receivedWalletId,
        receivedDate: receivedDate,
        clearReceivedTransaction: clearReceivedTransaction,
      );
      await saveAllTargets(current);
    }
  }

  /// Set target tertentu sebagai Anchor Siklus Utama
  static Future<void> setPrimaryAnchor(String id) async {
    final current = await getTargets();
    for (int i = 0; i < current.length; i++) {
      current[i] = current[i].copyWith(
        isPrimaryAnchor: current[i].id == id ? !current[i].isPrimaryAnchor : false,
      );
    }
    await saveAllTargets(current);
  }

  /// Mengambil daftar target pemasukan yang jatuh tempo pada hari ini dan belum diterima
  static Future<List<FinancialTarget>> getInflowsDueToday({DateTime? currentDate}) async {
    final today = currentDate ?? DateTime.now();
    final allTargets = await getTargets();

    return allTargets.where((t) {
      if (!t.isEnabled || t.amount <= 0) return false;
      // Abaikan jika sudah diterima untuk siklus hari ini
      if (t.isReceivedForDate(today)) return false;

      if (t.type == FinancialTargetType.repeat) {
        return t.dayOfMonth == today.day;
      } else if (t.type == FinancialTargetType.interval) {
        final occ = t.getNextOccurrence(today);
        if (occ == null) return false;
        return occ.year == today.year && occ.month == today.month && occ.day == today.day;
      } else {
        if (t.specificDate == null) return false;
        return t.specificDate!.year == today.year &&
            t.specificDate!.month == today.month &&
            t.specificDate!.day == today.day;
      }
    }).toList();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. Komitmen & Rencana Pengeluaran Terjadwal (Outflows)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Mengambil semua daftar pengeluaran terencana dari penyimpanan lokal
  static Future<List<PlannedExpense>> getPlannedExpenses() async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = prefs.getString(_expensesStorageKey);

    if (rawJson == null || rawJson.trim().isEmpty) {
      return [];
    }

    try {
      final List<dynamic> list = json.decode(rawJson) as List<dynamic>;
      final expenses = list.map((item) => PlannedExpense.fromMap(item as Map<String, dynamic>)).toList();

      // Periksa apakah ada tagihan berulang yang masa lunasnya telah lewat (bergulir ke bulan baru)
      final now = DateTime.now();
      bool hasRollover = false;
      for (int i = 0; i < expenses.length; i++) {
        final exp = expenses[i];
        if (!exp.isPaid || exp.paidDate == null) continue;

        if (exp.type == PlannedExpenseType.repeat) {
          // Jika paidDate berada di bulan/tahun sebelum bulan berjalan, reset status isPaid
          // agar kembali aktif sebagai komitmen bulan baru
          if (now.year > exp.paidDate!.year || (now.year == exp.paidDate!.year && now.month > exp.paidDate!.month)) {
            expenses[i] = exp.copyWith(
              isPaid: false,
              clearPaidTransaction: true,
            );
            hasRollover = true;
          }
        } else if (exp.type == PlannedExpenseType.interval) {
          final interval = (exp.intervalDays != null && exp.intervalDays! > 0) ? exp.intervalDays! : 28;
          if (now.difference(exp.paidDate!).inDays >= interval) {
            expenses[i] = exp.copyWith(
              isPaid: false,
              clearPaidTransaction: true,
            );
            hasRollover = true;
          }
        }
      }

      if (hasRollover) {
        await saveAllPlannedExpenses(expenses);
      }

      return expenses;
    } catch (_) {
      return [];
    }
  }

  /// Menyimpan seluruh list pengeluaran terencana ke SharedPreferences
  static Future<void> saveAllPlannedExpenses(List<PlannedExpense> expenses) async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = json.encode(expenses.map((e) => e.toMap()).toList());
    await prefs.setString(_expensesStorageKey, rawJson);
  }

  /// Menambah atau memperbarui pengeluaran terencana
  static Future<void> savePlannedExpense(PlannedExpense expense) async {
    final current = await getPlannedExpenses();
    final index = current.indexWhere((e) => e.id == expense.id);
    if (index >= 0) {
      current[index] = expense;
    } else {
      current.add(expense);
    }
    await saveAllPlannedExpenses(current);

    // Sinkronisasi pengingat notifikasi
    if (expense.remindNotification && expense.isEnabled && !expense.isPaid) {
      await NotificationService().scheduleBillReminder(expense);
    } else {
      await NotificationService().cancelBillReminder(expense.id);
    }
  }

  /// Menghapus pengeluaran terencana
  static Future<void> deletePlannedExpense(String id) async {
    final current = await getPlannedExpenses();
    current.removeWhere((e) => e.id == id);
    await saveAllPlannedExpenses(current);
    await NotificationService().cancelBillReminder(id);
  }

  /// Toggle aktif/nonaktif pengeluaran terencana
  static Future<void> togglePlannedExpense(String id, bool isEnabled) async {
    final current = await getPlannedExpenses();
    final index = current.indexWhere((e) => e.id == id);
    if (index >= 0) {
      final updated = current[index].copyWith(isEnabled: isEnabled);
      current[index] = updated;
      await saveAllPlannedExpenses(current);

      if (updated.remindNotification && updated.isEnabled && !updated.isPaid) {
        await NotificationService().scheduleBillReminder(updated);
      } else {
        await NotificationService().cancelBillReminder(id);
      }
    }
  }

  /// Toggle status sudah dibayar / lunas
  static Future<void> togglePaidPlannedExpense(
    String id,
    bool isPaid, {
    int? paidTransactionId,
    int? paidWalletId,
    DateTime? paidDate,
  }) async {
    final current = await getPlannedExpenses();
    final index = current.indexWhere((e) => e.id == id);
    if (index >= 0) {
      final updated = isPaid
          ? current[index].copyWith(
              isPaid: true,
              paidTransactionId: paidTransactionId,
              paidWalletId: paidWalletId,
              paidDate: paidDate,
            )
          : current[index].copyWith(
              isPaid: false,
              clearPaidTransaction: true,
            );
      current[index] = updated;
      await saveAllPlannedExpenses(current);

      if (updated.remindNotification && updated.isEnabled && !updated.isPaid) {
        await NotificationService().scheduleBillReminder(updated);
      } else {
        await NotificationService().cancelBillReminder(id);
      }
    }
  }

  /// Mengambil daftar tagihan terencana yang jatuh tempo pada hari ini (belum lunas dan aktif)
  static Future<List<PlannedExpense>> getBillsDueToday({DateTime? currentDate}) async {
    final now = currentDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final all = await getPlannedExpenses();

    return all.where((e) {
      if (!e.isEnabled || e.isPaidForDate(today)) return false;
      final next = e.getNextOccurrence(today);
      if (next == null) return false;
      return next.year == today.year && next.month == today.month && next.day == today.day;
    }).toList();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. Kalkulasi Cerdas Runway & Multi-Pemasukan (Smart Cross-Period Engine)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Menghitung landasan pacu uang secara cerdas mencakup multi-pemasukan dan komitmen tagihan
  static RunwayCalculationResult calculateRunway(
    List<FinancialTarget> targets,
    double totalBalance, {
    List<PlannedExpense> plannedExpenses = const [],
    DateTime? currentDate,
    bool isIndonesian = true,
  }) {
    final now = currentDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final activeTargets = targets.where((t) => t.isEnabled).toList();

    if (activeTargets.isEmpty) {
      return RunwayCalculationResult(
        nextTarget: null,
        targetDate: null,
        daysRemaining: 0,
        dailyAllowance: 0,
        totalBalance: totalBalance,
        totalUpcomingInflows: 0,
        totalUpcomingOutflows: 0,
        effectivePool: totalBalance,
        headlineMessage: isIndonesian ? 'Belum ada target aktif' : 'No active targets',
        adviceMessage: isIndonesian
            ? 'Atur tanggal gajian pokok atau target pemasukan untuk mulai merencanakan batas pengeluaran harian.'
            : 'Set your primary payday or income target to start planning your safe daily spending limit.',
        status: RunwayStatus.noTarget,
      );
    }

    // 1. Tentukan Primary Target (Anchor Horizon)
    // Prioritas:
    // a. Target yang ditandai isPrimaryAnchor == true
    // b. Jika tidak ada anchor eksplisit, gunakan target terdekat berikutnya
    FinancialTarget? primaryTarget;
    DateTime? primaryDate;

    // Cek target yang ditandai primary anchor
    for (final t in activeTargets) {
      if (t.isPrimaryAnchor) {
        final nextOccur = t.getNextOccurrence(today);
        if (nextOccur != null) {
          primaryTarget = t;
          primaryDate = nextOccur;
          break;
        }
      }
    }

    // Jika tidak ada target berlabel primary anchor, cari target terdekat berikutnya
    if (primaryTarget == null || primaryDate == null) {
      DateTime? nearestDate;
      FinancialTarget? nearestTarget;

      for (final t in activeTargets) {
        final nextOccur = t.getNextOccurrence(today);
        if (nextOccur == null) continue;

        if (nearestDate == null || nextOccur.isBefore(nearestDate)) {
          nearestDate = nextOccur;
          nearestTarget = t;
        }
      }

      primaryTarget = nearestTarget;
      primaryDate = nearestDate;
    }

    if (primaryTarget == null || primaryDate == null) {
      return RunwayCalculationResult(
        nextTarget: null,
        targetDate: null,
        daysRemaining: 0,
        dailyAllowance: 0,
        totalBalance: totalBalance,
        totalUpcomingInflows: 0,
        totalUpcomingOutflows: 0,
        effectivePool: totalBalance,
        headlineMessage: isIndonesian ? 'Belum ada target tanggal aktif' : 'No active date targets',
        adviceMessage: isIndonesian
            ? 'Aktifkan target gajian atau pemasukan Anda untuk menghitung alokasi harian.'
            : 'Activate your payday or income target to calculate daily spending allowance.',
        status: RunwayStatus.noTarget,
      );
    }

    final diffDaysToPrimary = primaryDate.difference(today).inDays;

    // 2. Kumpulkan Pemasukan Antara (Intermediate Inflows) sebelum primary horizon
    final List<FinancialTarget> intermediateInflows = [];
    double totalUpcomingInflows = 0.0;

    for (final t in activeTargets) {
      if (t.id == primaryTarget.id) continue;
      if (t.isReceivedForDate(today)) continue;
      final occ = t.getNextOccurrence(today);
      if (occ != null && (occ.isAfter(today) || occ.isAtSameMomentAs(today)) && occ.isBefore(primaryDate)) {
        intermediateInflows.add(t);
        totalUpcomingInflows += t.amount;
      }
    }

    // 3. Kumpulkan Pengeluaran Antara (Intermediate Outflows) sebelum primary horizon
    final List<PlannedExpense> intermediateOutflows = [];
    double totalUpcomingOutflows = 0.0;

    for (final exp in plannedExpenses) {
      if (!exp.isEnabled || exp.isPaidForDate(today)) continue;
      final occ = exp.getNextOccurrence(today);
      if (occ != null && (occ.isAfter(today) || occ.isAtSameMomentAs(today)) && occ.isBefore(primaryDate)) {
        intermediateOutflows.add(exp);
        totalUpcomingOutflows += exp.amount;
      }
    }

    // 4. Hitung Effective Pool & Daily Allowance
    // Effective Pool = Saldo Saat Ini + Pemasukan Tambahan - Tagihan/Komitmen Belanja
    final effectivePool = totalBalance + totalUpcomingInflows - totalUpcomingOutflows;
    final primaryTitle = primaryTarget.title.trim().isNotEmpty
        ? primaryTarget.title
        : (isIndonesian ? 'Target Gajian' : 'Payday Target');
    final formattedPrimaryDate = _formatDate(primaryDate, isIndonesian: isIndonesian);

    // Kasus 1: Hari ini adalah Hari-H Target Utama
    if (diffDaysToPrimary == 0) {
      final formattedTotal = CurrencyFormatter.format(totalBalance.toStringAsFixed(0));
      return RunwayCalculationResult(
        nextTarget: primaryTarget,
        targetDate: primaryDate,
        daysRemaining: 0,
        dailyAllowance: totalBalance > 0 ? totalBalance : 0.0,
        totalBalance: totalBalance,
        totalUpcomingInflows: totalUpcomingInflows,
        totalUpcomingOutflows: totalUpcomingOutflows,
        effectivePool: effectivePool,
        headlineMessage: isIndonesian
            ? 'Hari ini adalah hari $primaryTitle! 🎉'
            : 'Today is $primaryTitle! 🎉',
        adviceMessage: isIndonesian
            ? 'Selamat menyambut siklus baru! Total saldo saat ini Rp $formattedTotal.'
            : 'Welcome to your new financial cycle! Current total balance is Rp $formattedTotal.',
        status: RunwayStatus.reachedToday,
        intermediateInflows: intermediateInflows,
        intermediateOutflows: intermediateOutflows,
      );
    }

    // Kasus 2: N hari menuju target utama
    final daysToDivide = diffDaysToPrimary;
    final dailyAllowance = effectivePool > 0 ? (effectivePool / daysToDivide) : 0.0;

    final formattedDaily = CurrencyFormatter.format(dailyAllowance.toStringAsFixed(0));
    final formattedTotal = CurrencyFormatter.format(totalBalance.toStringAsFixed(0));
    final formattedEffective = CurrencyFormatter.format(effectivePool.toStringAsFixed(0));
    final formattedInflow = CurrencyFormatter.format(totalUpcomingInflows.toStringAsFixed(0));
    final formattedOutflow = CurrencyFormatter.format(totalUpcomingOutflows.toStringAsFixed(0));

    // Bangun Timeline Proyeksi Arus Kas
    final List<RunwayTimelineEvent> timelineEvents = [];
    double runningBalance = totalBalance;

    timelineEvents.add(RunwayTimelineEvent(
      date: today,
      title: isIndonesian ? 'Saldo Saat Ini' : 'Current Balance',
      amount: totalBalance,
      isIncome: true,
      projectedBalance: runningBalance,
      note: isIndonesian ? 'Saldo aktif seluruh dompet' : 'Active wallet balance',
    ));

    // Gabungkan event-event antara
    final List<Map<String, dynamic>> rawEvents = [];
    for (final inf in intermediateInflows) {
      final occ = inf.getNextOccurrence(today)!;
      rawEvents.add({
        'date': occ,
        'title': inf.title,
        'amount': inf.amount,
        'isIncome': true,
        'note': isIndonesian ? 'Estimasi pemasukan terjadwal' : 'Scheduled income inflow',
      });
    }

    for (final out in intermediateOutflows) {
      final occ = out.getNextOccurrence(today)!;
      rawEvents.add({
        'date': occ,
        'title': out.title,
        'amount': out.amount,
        'isIncome': false,
        'note': isIndonesian ? 'Rencana pengeluaran / tagihan' : 'Scheduled bill / expense',
      });
    }

    // Sort kronologis
    rawEvents.sort((a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));

    for (final rev in rawEvents) {
      final isInc = rev['isIncome'] as bool;
      final amt = rev['amount'] as double;
      if (isInc) {
        runningBalance += amt;
      } else {
        runningBalance -= amt;
      }

      timelineEvents.add(RunwayTimelineEvent(
        date: rev['date'] as DateTime,
        title: rev['title'] as String,
        amount: amt,
        isIncome: isInc,
        projectedBalance: runningBalance,
        note: rev['note'] as String,
      ));
    }

    // Event akhir: Target Utama
    timelineEvents.add(RunwayTimelineEvent(
      date: primaryDate,
      title: primaryTitle,
      amount: primaryTarget.amount,
      isIncome: true,
      isAnchor: true,
      projectedBalance: runningBalance + primaryTarget.amount,
      note: isIndonesian ? 'Akhir siklus & gajian tiba' : 'End of cycle & payday arrives',
    ));

    // Tentukan Status & Saran Cerdas (AI Advice)
    RunwayStatus status;
    String advice;

    final bool isPaydayToday = primaryTarget.isRepeat && primaryTarget.dayOfMonth == today.day;

    if (effectivePool <= 0) {
      status = RunwayStatus.tight;
      if (totalUpcomingOutflows > 0) {
        advice = isIndonesian
            ? 'Defisit anggaran! Total saldo & pemasukan (+Rp $formattedInflow) belum cukup menutup tagihan (-Rp $formattedOutflow) sampai $formattedPrimaryDate. Tinjau kembali pos pengeluaran.'
            : 'Budget deficit! Total balance & incoming (+Rp $formattedInflow) cannot cover scheduled bills (-Rp $formattedOutflow) until $formattedPrimaryDate. Review your expenses.';
      } else {
        advice = isIndonesian
            ? 'Saldo telah habis. Tahan seluruh pengeluaran hingga $primaryTitle ($formattedPrimaryDate).'
            : 'Balance depleted. Hold off on non-essential spending until $primaryTitle ($formattedPrimaryDate).';
      }
    } else if (dailyAllowance < 25000) {
      status = RunwayStatus.tight;
      if (isPaydayToday) {
        advice = isIndonesian
            ? 'Hari ini gajian tiba! 🎉 Siklus baru aktif. Namun jatah harian cukup ketat (Rp $formattedDaily/hari) untuk $daysToDivide hari ke depan menuju $primaryTitle ($formattedPrimaryDate). Harap cermat berbelanja.'
            : 'Payday has arrived! 🎉 New cycle active. However, daily allowance is tight (Rp $formattedDaily/day) across $daysToDivide days until $primaryTitle ($formattedPrimaryDate). Spend carefully.';
      } else {
        advice = isIndonesian
            ? 'Jatah harian ketat (Rp $formattedDaily/hari). Saldo bersih Rp $formattedEffective untuk $daysToDivide hari ke depan menuju $primaryTitle ($formattedPrimaryDate).'
            : 'Tight daily allowance (Rp $formattedDaily/day). Net pool of Rp $formattedEffective across $daysToDivide days until $primaryTitle ($formattedPrimaryDate).';
      }
    } else if (dailyAllowance < 85000) {
      status = RunwayStatus.moderate;
      if (isPaydayToday) {
        advice = isIndonesian
            ? 'Hari ini gajian tiba! 🎉 Siklus baru aktif. Memperhitungkan pemasukan +Rp $formattedInflow dan komitmen -Rp $formattedOutflow, jatah belanja maksimal Anda Rp $formattedDaily/hari sampai $formattedPrimaryDate.'
            : 'Payday has arrived! 🎉 New cycle active. Factoring in +Rp $formattedInflow income and -Rp $formattedOutflow bills, your safe spending limit is Rp $formattedDaily/day until $formattedPrimaryDate.';
      } else if (totalUpcomingInflows > 0 || totalUpcomingOutflows > 0) {
        advice = isIndonesian
            ? 'Aman terkendali! Memperhitungkan pemasukan +Rp $formattedInflow dan komitmen -Rp $formattedOutflow, jatah belanja maksimal Anda Rp $formattedDaily/hari sampai $formattedPrimaryDate.'
            : 'Well balanced! Factoring in +Rp $formattedInflow income and -Rp $formattedOutflow bills, your safe spending limit is Rp $formattedDaily/day until $formattedPrimaryDate.';
      } else {
        advice = isIndonesian
            ? 'Keluarkan maksimal Rp $formattedDaily per hari agar saldo Rp $formattedTotal cukup bertahan hingga $primaryTitle ($formattedPrimaryDate).'
            : 'Spend up to Rp $formattedDaily per day so your balance of Rp $formattedTotal lasts until $primaryTitle ($formattedPrimaryDate).';
      }
    } else {
      status = RunwayStatus.safe;
      if (isPaydayToday) {
        advice = isIndonesian
            ? 'Hari ini gajian tiba! 🎉 Siklus baru aktif. Dana terencana bersih Rp $formattedEffective menghasilkan batas belanja aman Rp $formattedDaily/hari hingga $formattedPrimaryDate.'
            : 'Payday has arrived! 🎉 New cycle active. Net planned pool of Rp $formattedEffective gives a safe daily spending limit of Rp $formattedDaily/day until $formattedPrimaryDate.';
      } else if (totalUpcomingInflows > 0 || totalUpcomingOutflows > 0) {
        advice = isIndonesian
            ? 'Kondisi finansial sangat sehat! Dana terencana bersih Rp $formattedEffective menghasilkan batas belanja aman Rp $formattedDaily/hari hingga $formattedPrimaryDate.'
            : 'Healthy financial runway! Net planned pool of Rp $formattedEffective gives a safe daily spending limit of Rp $formattedDaily/day until $formattedPrimaryDate.';
      } else {
        advice = isIndonesian
            ? 'Kondisi kas aman! Jatah pengeluaran harian Anda Rp $formattedDaily/hari menuju $primaryTitle ($formattedPrimaryDate).'
            : 'Safe cash position! Your daily spending limit is Rp $formattedDaily/day until $primaryTitle ($formattedPrimaryDate).';
      }
    }

    return RunwayCalculationResult(
      nextTarget: primaryTarget,
      targetDate: primaryDate,
      daysRemaining: daysToDivide,
      dailyAllowance: dailyAllowance,
      totalBalance: totalBalance,
      totalUpcomingInflows: totalUpcomingInflows,
      totalUpcomingOutflows: totalUpcomingOutflows,
      effectivePool: effectivePool,
      headlineMessage: 'Rp $formattedDaily / ${isIndonesian ? 'hari' : 'day'}',
      adviceMessage: advice,
      status: status,
      timelineEvents: timelineEvents,
      intermediateInflows: intermediateInflows,
      intermediateOutflows: intermediateOutflows,
    );
  }

  static String _formatDate(DateTime dt, {bool isIndonesian = true}) {
    const idMonths = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    const enMonths = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final monthName = isIndonesian ? idMonths[dt.month - 1] : enMonths[dt.month - 1];
    return '${dt.day} $monthName ${dt.year}';
  }
}
