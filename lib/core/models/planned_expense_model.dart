import 'dart:convert';

/// Tipe pengeluaran terencana
enum PlannedExpenseType {
  repeat,   // Berulang setiap bulan pada tanggal tertentu (misal tagihan Wifi tgl 5)
  interval, // Berulang setiap N hari (misal setiap 28 hari sekali)
  once,     // Satu kali pada tanggal spesifik (misal beli sepatu tgl 12)
}

/// Model untuk pengeluaran terencana, tagihan rutin, atau komitmen belanja
class PlannedExpense {
  final String id;
  final String title;
  final double amount;
  final PlannedExpenseType type;
  final int? dayOfMonth; // 1-31 (untuk tipe repeat)
  final int? intervalDays; // N hari (misal 28, 14, 7 untuk tipe interval)
  final DateTime? startDate; // Tanggal awal / anchor untuk tipe interval
  final DateTime? specificDate; // (untuk tipe once)
  final String? category;
  final bool isPaid; // Ditandai lunas / sudah dibayar agar tidak memotong saldo dobel
  final bool isEnabled;
  final bool remindNotification; // Pengingat notifikasi saat jatuh tempo
  final int? paidTransactionId; // ID transaksi pengeluaran di database saat ditandai lunas
  final int? paidWalletId; // ID dompet yang digunakan untuk membayar
  final DateTime? paidDate; // Tanggal pembayaran dilakukan
  final DateTime createdAt;

  const PlannedExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.type,
    this.dayOfMonth,
    this.intervalDays,
    this.startDate,
    this.specificDate,
    this.category,
    this.isPaid = false,
    this.isEnabled = true,
    this.remindNotification = false,
    this.paidTransactionId,
    this.paidWalletId,
    this.paidDate,
    required this.createdAt,
  });

  bool get isRepeat => type == PlannedExpenseType.repeat;
  bool get isInterval => type == PlannedExpenseType.interval;
  bool get isOnce => type == PlannedExpenseType.once;

  /// Menentukan apakah tagihan ini harus memiliki alarm pengingat terjadwal untuk
  /// jatuh tempo berikutnya (tetap aktif bagi tagihan berulang meskipun siklus ini sudah lunas).
  bool get shouldScheduleReminder =>
      remindNotification && isEnabled && !(isOnce && isPaid);

  /// Memeriksa apakah tagihan berulang ini telah lunas untuk tanggal/siklus spesifik [date]
  bool isPaidForDate(DateTime date) {
    if (!isPaid) return false;
    if (type == PlannedExpenseType.once) return true;
    if (paidDate == null) return isPaid;

    if (type == PlannedExpenseType.repeat) {
      return paidDate!.year == date.year && paidDate!.month == date.month;
    } else if (type == PlannedExpenseType.interval) {
      final interval = (intervalDays != null && intervalDays! > 0) ? intervalDays! : 28;
      final diff = date.difference(paidDate!).inDays;
      return diff >= 0 && diff < interval;
    }
    return isPaid;
  }

  /// Memeriksa apakah tagihan telah lunas dalam siklus aktif yang dimulai pada [cycleStart].
  bool isPaidInCycle({
    required DateTime cycleStart,
    required DateTime referenceDate,
  }) {
    if (!isPaid) return false;
    if (type == PlannedExpenseType.once) return true;
    if (paidDate == null) return isPaid;

    final start = DateTime(cycleStart.year, cycleStart.month, cycleStart.day);
    final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final paidDay = DateTime(paidDate!.year, paidDate!.month, paidDate!.day);

    if (type == PlannedExpenseType.repeat) {
      if (!paidDay.isBefore(start)) return true;
      final targetDay = dayOfMonth ?? 1;
      final daysInPaidMonth = _getDaysInMonth(paidDay.year, paidDay.month);
      final scheduledInPaidMonth = DateTime(
        paidDay.year,
        paidDay.month,
        targetDay.clamp(1, daysInPaidMonth),
      );
      return !scheduledInPaidMonth.isBefore(start);
    } else if (type == PlannedExpenseType.interval) {
      final interval = (intervalDays != null && intervalDays! > 0) ? intervalDays! : 28;
      if (paidDay.isBefore(start)) {
        final nextAfterPaid = paidDay.add(Duration(days: interval));
        if (!nextAfterPaid.isBefore(start)) {
          // Pembayaran dilakukan sebelum siklus ini dimulai, namun masa aktif paket
          // masih berjalan melampaui awal siklus. Jika jatuh tempo berikutnya berada
          // di siklus baru (>= start) dan jarak dari paidDay sudah mencapai separuh interval,
          // anggap belum lunas untuk jatuh tempo siklus baru tersebut.
          if (nextAfterPaid.difference(paidDay).inDays >= (interval + 1) ~/ 2) {
            return false;
          }
        } else {
          return false;
        }
      }
      final diff = ref.difference(paidDay).inDays;
      return diff >= 0 && diff < interval;
    }
    return isPaid;
  }

  /// Menghitung tanggal jatuh tempo dalam konteks siklus aktif [cycleStart],
  /// mengabaikan status lunas milik siklus sebelumnya namun tetap mempertahankan
  /// anchor tanggal pembayaran terakhir untuk tagihan interval.
  DateTime? getNextOccurrenceInCycle(
    DateTime fromDate, {
    required DateTime cycleStart,
  }) {
    if (!isEnabled) return null;
    final paidInThisCycle = isPaidInCycle(
      cycleStart: cycleStart,
      referenceDate: fromDate,
    );
    if (!paidInThisCycle && isPaid) {
      final nextStartDate = (type == PlannedExpenseType.interval && paidDate != null)
          ? DateTime(paidDate!.year, paidDate!.month, paidDate!.day)
          : startDate;
      return copyWith(
        startDate: nextStartDate,
        isPaid: false,
        clearPaidTransaction: true,
      ).getNextOccurrence(fromDate);
    }
    return getNextOccurrence(fromDate);
  }

  /// Menghitung tanggal jatuh tempo terdekat berikutnya dari tanggal referensi [fromDate]
  DateTime? getNextOccurrence(DateTime fromDate) {
    if (!isEnabled) return null;

    final refDate = DateTime(fromDate.year, fromDate.month, fromDate.day);

    if (type == PlannedExpenseType.once) {
      if (specificDate == null) return null;
      final target = DateTime(
        specificDate!.year,
        specificDate!.month,
        specificDate!.day,
      );
      if (target.isBefore(refDate)) return null;
      return target;
    } else if (type == PlannedExpenseType.interval) {
      final interval = (intervalDays != null && intervalDays! > 0) ? intervalDays! : 28;

      // Jika sudah dibayar (memiliki paidDate), masa aktif N hari berikutnya dihitung
      // penuh sejak tanggal pembayaran aktual (seperti paket data prabayar: bayar lebih
      // awal maupun terlambat tetap berlaku N hari dari tanggal pengisian).
      if (isPaid && paidDate != null) {
        final paidDay = DateTime(paidDate!.year, paidDate!.month, paidDate!.day);
        var nextFromPaid = paidDay.add(Duration(days: interval));
        if (!nextFromPaid.isBefore(refDate)) {
          return nextFromPaid;
        }
        final extraDays = refDate.difference(nextFromPaid).inDays;
        final extraIntervals = extraDays ~/ interval;
        nextFromPaid = nextFromPaid.add(Duration(days: extraIntervals * interval));
        if (nextFromPaid.isBefore(refDate)) {
          nextFromPaid = nextFromPaid.add(Duration(days: interval));
        }
        return nextFromPaid;
      }

      // Siklus interval setiap N hari saat belum dibayar
      final baseDate = startDate ?? createdAt;
      final base = DateTime(baseDate.year, baseDate.month, baseDate.day);

      if (base.isAfter(refDate)) {
        return base;
      }

      final diffDays = refDate.difference(base).inDays;
      final intervalsPassed = diffDays ~/ interval;
      var candidate = base.add(Duration(days: intervalsPassed * interval));

      if (isPaid) {
        if (!candidate.isAfter(refDate)) {
          candidate = candidate.add(Duration(days: interval));
        }
        return candidate;
      }

      if (candidate.isBefore(refDate)) {
        candidate = candidate.add(Duration(days: interval));
      }
      return candidate;
    } else {
      final targetDay = dayOfMonth ?? 1;
      final daysInThisMonth = _getDaysInMonth(refDate.year, refDate.month);
      final clampedDayThisMonth = targetDay.clamp(1, daysInThisMonth);
      final thisMonthTarget = DateTime(refDate.year, refDate.month, clampedDayThisMonth);

      // Jika tagihan untuk bulan ini sudah lunas dibayar, jatuh tempo berikutnya bergulir ke bulan depan
      if (isPaidForDate(refDate)) {
        return _getNextMonthDate(refDate, targetDay);
      }

      // Jika belum dibayar bulan ini dan belum lewat (termasuk hari ini)
      if (!thisMonthTarget.isBefore(refDate)) {
        return thisMonthTarget;
      }

      // Jika sudah lewat bulan ini, jadwalkan untuk bulan depan
      return _getNextMonthDate(refDate, targetDay);
    }
  }

  static DateTime _getNextMonthDate(DateTime refDate, int targetDay) {
    int nextMonth = refDate.month + 1;
    int nextYear = refDate.year;
    if (nextMonth > 12) {
      nextMonth = 1;
      nextYear++;
    }

    final daysInNextMonth = _getDaysInMonth(nextYear, nextMonth);
    final clampedDayNextMonth = targetDay.clamp(1, daysInNextMonth);
    return DateTime(nextYear, nextMonth, clampedDayNextMonth);
  }

  static int _getDaysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  PlannedExpense copyWith({
    String? id,
    String? title,
    double? amount,
    PlannedExpenseType? type,
    int? dayOfMonth,
    int? intervalDays,
    DateTime? startDate,
    DateTime? specificDate,
    String? category,
    bool? isPaid,
    bool? isEnabled,
    bool? remindNotification,
    DateTime? createdAt,
    int? paidTransactionId,
    bool clearPaidTransaction = false,
    int? paidWalletId,
    DateTime? paidDate,
  }) {
    return PlannedExpense(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      intervalDays: intervalDays ?? this.intervalDays,
      startDate: startDate ?? this.startDate,
      specificDate: specificDate ?? this.specificDate,
      category: category ?? this.category,
      isPaid: isPaid ?? this.isPaid,
      isEnabled: isEnabled ?? this.isEnabled,
      remindNotification: remindNotification ?? this.remindNotification,
      createdAt: createdAt ?? this.createdAt,
      paidTransactionId: clearPaidTransaction ? null : (paidTransactionId ?? this.paidTransactionId),
      paidWalletId: clearPaidTransaction ? null : (paidWalletId ?? this.paidWalletId),
      paidDate: clearPaidTransaction ? null : (paidDate ?? this.paidDate),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'type': type.name,
      'dayOfMonth': dayOfMonth,
      'intervalDays': intervalDays,
      'startDate': startDate?.toIso8601String(),
      'specificDate': specificDate?.toIso8601String(),
      'category': category,
      'isPaid': isPaid,
      'isEnabled': isEnabled,
      'remindNotification': remindNotification,
      'createdAt': createdAt.toIso8601String(),
      'paidTransactionId': paidTransactionId,
      'paidWalletId': paidWalletId,
      'paidDate': paidDate?.toIso8601String(),
    };
  }

  factory PlannedExpense.fromMap(Map<String, dynamic> map) {
    PlannedExpenseType parsedType;
    final typeStr = map['type'] as String?;
    if (typeStr == 'once') {
      parsedType = PlannedExpenseType.once;
    } else if (typeStr == 'interval') {
      parsedType = PlannedExpenseType.interval;
    } else {
      parsedType = PlannedExpenseType.repeat;
    }

    return PlannedExpense(
      id: map['id'] as String,
      title: map['title'] as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      type: parsedType,
      dayOfMonth: map['dayOfMonth'] as int?,
      intervalDays: map['intervalDays'] as int?,
      startDate: map['startDate'] != null ? DateTime.tryParse(map['startDate'] as String) : null,
      specificDate: map['specificDate'] != null ? DateTime.tryParse(map['specificDate'] as String) : null,
      category: map['category'] as String?,
      isPaid: map['isPaid'] as bool? ?? false,
      isEnabled: map['isEnabled'] as bool? ?? true,
      remindNotification: map['remindNotification'] as bool? ?? false,
      paidTransactionId: map['paidTransactionId'] as int?,
      paidWalletId: map['paidWalletId'] as int?,
      paidDate: map['paidDate'] != null ? DateTime.tryParse(map['paidDate'] as String) : null,
      createdAt: map['createdAt'] != null
          ? (DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  String toJson() => json.encode(toMap());

  factory PlannedExpense.fromJson(String source) =>
      PlannedExpense.fromMap(json.decode(source) as Map<String, dynamic>);
}
