import 'dart:convert';

/// Tipe target pemasukan
enum FinancialTargetType {
  repeat,   // Berulang setiap bulan pada tanggal tertentu (misal tgl 27)
  interval, // Berulang setiap N hari (misal setiap 28 hari sekali)
  once,     // Satu kali pada tanggal spesifik
}

/// Model untuk target pemasukan / gajian finansial
class FinancialTarget {
  final String id;
  final String title;
  final FinancialTargetType type;
  final int? dayOfMonth; // 1-31 (untuk tipe repeat)
  final int? intervalDays; // N hari (misal 28, 14, 7 untuk tipe interval)
  final DateTime? startDate; // Tanggal awal / anchor untuk tipe interval
  final DateTime? specificDate; // (untuk tipe once)
  final double amount; // Estimasi nominal pemasukan (misal: 1.000.000, 500.000)
  final bool isPrimaryAnchor; // Penanda siklus utama (anchor akhir bulan / gajian pokok)
  final bool isEnabled;
  final DateTime createdAt;

  const FinancialTarget({
    required this.id,
    required this.title,
    required this.type,
    this.dayOfMonth,
    this.intervalDays,
    this.startDate,
    this.specificDate,
    this.amount = 0.0,
    this.isPrimaryAnchor = false,
    this.isEnabled = true,
    required this.createdAt,
  });

  bool get isRepeat => type == FinancialTargetType.repeat;
  bool get isInterval => type == FinancialTargetType.interval;
  bool get isOnce => type == FinancialTargetType.once;

  /// Menghitung tanggal kejadian terdekat berikutnya dari tanggal referensi [fromDate]
  DateTime? getNextOccurrence(DateTime fromDate) {
    if (!isEnabled) return null;

    final refDate = DateTime(fromDate.year, fromDate.month, fromDate.day);

    if (type == FinancialTargetType.once) {
      if (specificDate == null) return null;
      final target = DateTime(
        specificDate!.year,
        specificDate!.month,
        specificDate!.day,
      );
      // Jika target satu kali sudah lewat sebelum hari ini, return null
      if (target.isBefore(refDate)) return null;
      return target;
    } else if (type == FinancialTargetType.interval) {
      // Siklus interval setiap N hari
      final baseDate = startDate ?? createdAt;
      final base = DateTime(baseDate.year, baseDate.month, baseDate.day);
      final interval = (intervalDays != null && intervalDays! > 0) ? intervalDays! : 28;

      if (!base.isBefore(refDate)) {
        return base;
      }

      final diffDays = refDate.difference(base).inDays;
      final intervalsPassed = diffDays ~/ interval;
      var candidate = base.add(Duration(days: intervalsPassed * interval));
      if (candidate.isBefore(refDate)) {
        candidate = candidate.add(Duration(days: interval));
      }
      return candidate;
    } else {
      // Repeat bulanan
      final targetDay = dayOfMonth ?? 1;

      // Cek bulan ini
      final daysInThisMonth = _getDaysInMonth(refDate.year, refDate.month);
      final clampedDayThisMonth = targetDay.clamp(1, daysInThisMonth);
      final thisMonthTarget = DateTime(refDate.year, refDate.month, clampedDayThisMonth);

      if (!thisMonthTarget.isBefore(refDate)) {
        return thisMonthTarget;
      }

      // Jika tanggal target bulan ini sudah lewat, jadwalkan untuk bulan depan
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
  }

  static int _getDaysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  FinancialTarget copyWith({
    String? id,
    String? title,
    FinancialTargetType? type,
    int? dayOfMonth,
    int? intervalDays,
    DateTime? startDate,
    DateTime? specificDate,
    double? amount,
    bool? isPrimaryAnchor,
    bool? isEnabled,
    DateTime? createdAt,
  }) {
    return FinancialTarget(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      intervalDays: intervalDays ?? this.intervalDays,
      startDate: startDate ?? this.startDate,
      specificDate: specificDate ?? this.specificDate,
      amount: amount ?? this.amount,
      isPrimaryAnchor: isPrimaryAnchor ?? this.isPrimaryAnchor,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type.name,
      'dayOfMonth': dayOfMonth,
      'intervalDays': intervalDays,
      'startDate': startDate?.toIso8601String(),
      'specificDate': specificDate?.toIso8601String(),
      'amount': amount,
      'isPrimaryAnchor': isPrimaryAnchor,
      'isEnabled': isEnabled,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory FinancialTarget.fromMap(Map<String, dynamic> map) {
    FinancialTargetType parsedType;
    final typeStr = map['type'] as String?;
    if (typeStr == 'once') {
      parsedType = FinancialTargetType.once;
    } else if (typeStr == 'interval') {
      parsedType = FinancialTargetType.interval;
    } else {
      parsedType = FinancialTargetType.repeat;
    }

    return FinancialTarget(
      id: map['id'] as String,
      title: map['title'] as String,
      type: parsedType,
      dayOfMonth: map['dayOfMonth'] as int?,
      intervalDays: map['intervalDays'] as int?,
      startDate: map['startDate'] != null ? DateTime.tryParse(map['startDate'] as String) : null,
      specificDate: map['specificDate'] != null ? DateTime.tryParse(map['specificDate'] as String) : null,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      isPrimaryAnchor: map['isPrimaryAnchor'] as bool? ?? false,
      isEnabled: map['isEnabled'] as bool? ?? true,
      createdAt: map['createdAt'] != null
          ? (DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  String toJson() => json.encode(toMap());

  factory FinancialTarget.fromJson(String source) =>
      FinancialTarget.fromMap(json.decode(source) as Map<String, dynamic>);
}
