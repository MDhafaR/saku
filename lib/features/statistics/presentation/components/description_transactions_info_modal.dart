import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/injection.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/presentation/components/category_icon.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/local/database/app_database.dart';
import '../components/period_date_navigator.dart';
import '../components/search_and_merge_modal.dart';
import '../components/time_period_selector.dart';
import '../cubit/statistics_state.dart';
import '../pages/description_transactions_page.dart';

enum PeriodicAverageType {
  daily,
  weekly,
  monthly,
  yearly,
}

class DescriptionTransactionsInfoModal extends StatefulWidget {
  final String description;
  final int categoryId;
  final String categoryName;
  final String iconName;
  final Color categoryColor;
  final double categoryTotalAmount;
  final List<Transaction> allCategoryTransactions;
  final String period;
  final DateTime targetDate;
  final AppDateTimeRange? customRange;

  const DescriptionTransactionsInfoModal({
    super.key,
    required this.description,
    required this.categoryId,
    required this.categoryName,
    required this.iconName,
    required this.categoryColor,
    required this.categoryTotalAmount,
    required this.allCategoryTransactions,
    this.period = 'Monthly',
    required this.targetDate,
    this.customRange,
  });

  static void show(
    BuildContext context, {
    required String description,
    required int categoryId,
    required String categoryName,
    required String iconName,
    required Color categoryColor,
    required double categoryTotalAmount,
    required List<Transaction> allCategoryTransactions,
    String period = 'Monthly',
    required DateTime targetDate,
    AppDateTimeRange? customRange,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DescriptionTransactionsInfoModal(
        description: description,
        categoryId: categoryId,
        categoryName: categoryName,
        iconName: iconName,
        categoryColor: categoryColor,
        categoryTotalAmount: categoryTotalAmount,
        allCategoryTransactions: allCategoryTransactions,
        period: period,
        targetDate: targetDate,
        customRange: customRange,
      ),
    );
  }

  @override
  State<DescriptionTransactionsInfoModal> createState() =>
      _DescriptionTransactionsInfoModalState();
}

class _DescriptionTransactionsInfoModalState
    extends State<DescriptionTransactionsInfoModal> {
  late Set<String> _activeKeywords;
  late String _period;
  late DateTime _targetDate;
  AppDateTimeRange? _customRange;
  late List<Transaction> _currentCategoryTransactions;
  late double _currentCategoryTotalAmount;
  bool _isLoading = false;
  PeriodicAverageType _selectedAverageType = PeriodicAverageType.monthly;

  @override
  void initState() {
    super.initState();
    final pLower = widget.period.trim().toLowerCase();
    // Default to 'Monthly' as requested by the user, avoiding 'All' opening by default
    if (pLower == 'all' || pLower.isEmpty) {
      _period = 'Monthly';
    } else {
      switch (pLower) {
        case 'daily':
          _period = 'Daily';
          break;
        case 'yearly':
          _period = 'Yearly';
          break;
        case 'custom':
          _period = 'Custom';
          break;
        case 'monthly':
        default:
          _period = 'Monthly';
          break;
      }
    }
    _targetDate = widget.targetDate;
    _customRange = widget.customRange;
    _currentCategoryTransactions = widget.allCategoryTransactions;
    _currentCategoryTotalAmount = widget.categoryTotalAmount;

    final initialDesc = widget.description.trim();
    if (initialDesc.isNotEmpty) {
      _activeKeywords = {initialDesc.toLowerCase()};
    } else {
      _activeKeywords = {widget.categoryName.toLowerCase().trim()};
    }

    if (pLower == 'all' || pLower != 'monthly') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadTransactions();
      });
    }
  }

  static Set<String> extractTokens(String text) {
    final clean = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s\d]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) return {};
    final rawTokens = clean.split(' ');
    const stopWords = {
      'dan', 'di', 'ke', 'dari', 'yang', 'untuk', 'ini', 'itu',
      'pada', 'dengan', 'atau', 'ada', 'buat', 'sama', 'pas', 'beli',
      'bayar', 'transaksi', 'rp', 'juta', 'ribu', 'k', 'sd', 's/d',
    };
    return rawTokens
        .where((w) =>
            w.length >= 2 &&
            !stopWords.contains(w) &&
            !RegExp(r'^\d+$').hasMatch(w))
        .toSet();
  }

  bool _matchesKeywords(Transaction tx, Set<String> keywords) {
    if (keywords.isEmpty) return true;
    final desc = tx.description.toLowerCase().trim();
    final note = (tx.note ?? '').toLowerCase().trim();
    final catName = widget.categoryName.toLowerCase().trim();
    final effectiveDesc = desc.isNotEmpty ? desc : (note.isNotEmpty ? note : catName);

    for (final kw in keywords) {
      final cleanKw = kw.toLowerCase().trim();
      if (cleanKw.isNotEmpty) {
        if (effectiveDesc.contains(cleanKw) || (note.isNotEmpty && note.contains(cleanKw))) {
          return true;
        }
        if (cleanKw == catName && desc.isEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  String _getPeriodContextLabel(
    String period,
    DateTime targetDate,
    AppDateTimeRange? customRange,
    AppLocalizations l10n,
  ) {
    switch (period.toLowerCase()) {
      case 'yearly':
        return l10n.isIndonesian
            ? 'tahun ${DateFormat('yyyy', l10n.dateLocaleCode).format(targetDate)}'
            : 'year ${DateFormat('yyyy', l10n.dateLocaleCode).format(targetDate)}';
      case 'daily':
        return l10n.isIndonesian
            ? 'hari ini (${DateFormat('d MMMM yyyy', l10n.dateLocaleCode).format(targetDate)})'
            : 'today (${DateFormat('d MMMM yyyy', l10n.dateLocaleCode).format(targetDate)})';
      case 'monthly':
        return l10n.isIndonesian
            ? 'bulan ${DateFormat('MMMM yyyy', l10n.dateLocaleCode).format(targetDate)}'
            : 'month ${DateFormat('MMMM yyyy', l10n.dateLocaleCode).format(targetDate)}';
      case 'custom':
        if (customRange != null) {
          final s =
              DateFormat('dd/MM/yyyy', l10n.dateLocaleCode).format(customRange.start);
          final e =
              DateFormat('dd/MM/yyyy', l10n.dateLocaleCode).format(customRange.end);
          return l10n.isIndonesian
              ? 'rentang waktu ($s - $e)'
              : 'custom range ($s - $e)';
        }
        return l10n.customRangeDateShort;
      case 'all':
      default:
        return l10n.allTimeHistory;
    }
  }

  void _showSearchAndMergeModal(
    BuildContext context,
    List<Transaction> allCategoryTxs,
  ) {
    SearchAndMergeModal.show(
      context,
      categoryName: widget.categoryName,
      categoryColor: widget.categoryColor,
      iconName: widget.iconName,
      allCategoryTransactions: _currentCategoryTransactions,
      activeKeywords: _activeKeywords,
      onKeywordsMerged: (newKeywords) {
        setState(() {
          _activeKeywords.addAll(
            newKeywords.map((e) => e.toLowerCase().trim()),
          );
        });
      },
    );
  }

  DateTimeRange _computeRange(
    String period,
    DateTime anchor,
    AppDateTimeRange? customRange,
  ) {
    DateTime start;
    DateTime end;
    switch (period.toLowerCase()) {
      case 'daily':
        start = DateTime(anchor.year, anchor.month, anchor.day);
        end = DateTime(anchor.year, anchor.month, anchor.day, 23, 59, 59);
        break;
      case 'monthly':
        start = DateTime(anchor.year, anchor.month, 1);
        final daysInMonth = DateTime(anchor.year, anchor.month + 1, 0).day;
        end = DateTime(anchor.year, anchor.month, daysInMonth, 23, 59, 59);
        break;
      case 'yearly':
        start = DateTime(anchor.year, 1, 1);
        end = DateTime(anchor.year, 12, 31, 23, 59, 59);
        break;
      case 'custom':
        if (customRange != null) {
          start = customRange.start;
          end = DateTime(
            customRange.end.year,
            customRange.end.month,
            customRange.end.day,
            23,
            59,
            59,
          );
        } else {
          start = DateTime(anchor.year, anchor.month, 1);
          end = DateTime.now();
        }
        break;
      case 'all':
      default:
        start = DateTime(2000);
        end = DateTime.now();
        break;
    }
    return DateTimeRange(start: start, end: end);
  }

  Future<void> _loadTransactions() async {
    final range = _computeRange(
      _period,
      _targetDate,
      _customRange,
    );

    setState(() {
      _isLoading = true;
    });

    final txs = await locator<AppDatabase>()
        .transactionDao
        .getTransactionsByCategory(
          widget.categoryId,
          range.start,
          range.end,
        );

    if (!mounted) return;

    final total = txs.fold<double>(0.0, (sum, t) => sum + t.amount);

    setState(() {
      _currentCategoryTransactions = txs;
      _currentCategoryTotalAmount = total;
      _isLoading = false;
    });
  }

  Future<void> _openCustomDateRangePicker() async {
    final now = DateTime.now();
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _customRange != null
          ? DateTimeRange(start: _customRange!.start, end: _customRange!.end)
          : DateTimeRange(
              start: now.subtract(const Duration(days: 30)),
              end: now,
            ),
      initialEntryMode: DatePickerEntryMode.input,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: widget.categoryColor,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: const Color(0xFF111111),
            ),
          ),
          child: child!,
        );
      },
    );

    if (result != null && mounted) {
      setState(() {
        _customRange = AppDateTimeRange(start: result.start, end: result.end);
        _period = 'Custom';
      });
      _loadTransactions();
    }
  }

  String _getAverageTypeLabel(PeriodicAverageType type, AppLocalizations l10n) {
    switch (type) {
      case PeriodicAverageType.daily:
        return l10n.isIndonesian ? 'Harian' : 'Daily';
      case PeriodicAverageType.weekly:
        return l10n.isIndonesian ? 'Mingguan' : 'Weekly';
      case PeriodicAverageType.monthly:
        return l10n.isIndonesian ? 'Bulanan' : 'Monthly';
      case PeriodicAverageType.yearly:
        return l10n.isIndonesian ? 'Tahunan' : 'Yearly';
    }
  }

  String _getAverageTypeSuffix(PeriodicAverageType type, AppLocalizations l10n) {
    switch (type) {
      case PeriodicAverageType.daily:
        return l10n.isIndonesian ? '/ hari' : '/ day';
      case PeriodicAverageType.weekly:
        return l10n.isIndonesian ? '/ minggu' : '/ week';
      case PeriodicAverageType.monthly:
        return l10n.isIndonesian ? '/ bulan' : '/ month';
      case PeriodicAverageType.yearly:
        return l10n.isIndonesian ? '/ tahun' : '/ year';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardBgColor =
        isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB);
    final borderColor =
        isDark ? cs.outlineVariant.withValues(alpha: 0.25) : const Color(0xFFE5E7EB);

    final matchingTxs = _currentCategoryTransactions.where((t) {
      return _matchesKeywords(t, _activeKeywords);
    }).toList();

    final count = matchingTxs.length;
    final totalAmount =
        matchingTxs.fold<double>(0.0, (sum, t) => sum + t.amount);
    final avgAmount = count > 0 ? totalAmount / count : 0.0;
    final percentageOfCategory = _currentCategoryTotalAmount > 0
        ? (totalAmount / _currentCategoryTotalAmount) * 100
        : 0.0;

    // Periodic Average computation
    double periodicAvgAmount = 0.0;
    String periodicAvgExplanation = '';

    if (matchingTxs.isNotEmpty && totalAmount > 0) {
      final range = _computeRange(_period, _targetDate, _customRange);
      DateTime effStart = range.start;
      DateTime effEnd = range.end;

      if (_period.toLowerCase() == 'all') {
        final sortedDates = List<Transaction>.from(matchingTxs)
          ..sort((a, b) => a.transactionDate.compareTo(b.transactionDate));
        effStart = sortedDates.first.transactionDate;
        effEnd = DateTime.now().isAfter(sortedDates.last.transactionDate)
            ? DateTime.now()
            : sortedDates.last.transactionDate;
      } else if (effEnd.isAfter(DateTime.now()) && _period.toLowerCase() != 'custom') {
        effEnd = DateTime.now();
      }

      if (effEnd.isBefore(effStart)) {
        effEnd = effStart;
      }

      final dayDiff = effEnd.difference(effStart).inDays + 1;
      final totalDays = dayDiff > 0 ? dayDiff : 1;

      switch (_selectedAverageType) {
        case PeriodicAverageType.daily:
          periodicAvgAmount = totalAmount / totalDays;
          periodicAvgExplanation = l10n.isIndonesian
              ? 'Dihitung dari total ${CurrencyFormatter.formatRupiah(totalAmount)} dalam rentang $totalDays hari aktif.'
              : 'Calculated from total ${CurrencyFormatter.formatRupiah(totalAmount)} over $totalDays active days.';
          break;

        case PeriodicAverageType.weekly:
          final totalWeeks = totalDays / 7.0;
          final denomWeeks = totalWeeks >= 1.0 ? totalWeeks : 1.0;
          periodicAvgAmount = totalAmount / denomWeeks;
          final formattedWeeks = totalWeeks >= 1.0 ? totalWeeks.toStringAsFixed(1) : '1';
          periodicAvgExplanation = l10n.isIndonesian
              ? 'Dihitung dari total ${CurrencyFormatter.formatRupiah(totalAmount)} selama ~$formattedWeeks minggu.'
              : 'Calculated from total ${CurrencyFormatter.formatRupiah(totalAmount)} over ~$formattedWeeks weeks.';
          break;

        case PeriodicAverageType.monthly:
          if (_period.toLowerCase() == 'monthly') {
            periodicAvgAmount = totalAmount;
            periodicAvgExplanation = l10n.isIndonesian
                ? 'Total pengeluaran kata kunci pada bulan ${DateFormat('MMMM yyyy', l10n.dateLocaleCode).format(_targetDate)}.'
                : 'Total keyword spending for month ${DateFormat('MMMM yyyy', l10n.dateLocaleCode).format(_targetDate)}.';
          } else {
            final monthDiff = (effEnd.year - effStart.year) * 12 + (effEnd.month - effStart.month) + 1;
            final denomMonths = monthDiff > 0 ? monthDiff.toDouble() : 1.0;
            periodicAvgAmount = totalAmount / denomMonths;
            periodicAvgExplanation = l10n.isIndonesian
                ? 'Dihitung dari total ${CurrencyFormatter.formatRupiah(totalAmount)} terbagi dalam ${denomMonths.toInt()} bulan rentang waktu.'
                : 'Calculated from total ${CurrencyFormatter.formatRupiah(totalAmount)} across ${denomMonths.toInt()} months span.';
          }
          break;

        case PeriodicAverageType.yearly:
          if (_period.toLowerCase() == 'yearly') {
            periodicAvgAmount = totalAmount;
            periodicAvgExplanation = l10n.isIndonesian
                ? 'Total pengeluaran kata kunci pada tahun ${_targetDate.year}.'
                : 'Total keyword spending for year ${_targetDate.year}.';
          } else if (_period.toLowerCase() == 'monthly') {
            periodicAvgAmount = totalAmount * 12.0;
            periodicAvgExplanation = l10n.isIndonesian
                ? 'Estimasi proyeksi tahunan berdasarkan pengeluaran bulan ini (x12).'
                : 'Estimated annual projection based on this month (x12).';
          } else {
            final yearDiff = (effEnd.year - effStart.year) + 1;
            final denomYears = yearDiff > 0 ? yearDiff.toDouble() : 1.0;
            periodicAvgAmount = totalAmount / denomYears;
            periodicAvgExplanation = l10n.isIndonesian
                ? 'Dihitung dari total ${CurrencyFormatter.formatRupiah(totalAmount)} terbagi dalam ${denomYears.toInt()} tahun.'
                : 'Calculated from total ${CurrencyFormatter.formatRupiah(totalAmount)} across ${denomYears.toInt()} years.';
          }
          break;
      }
    } else {
      periodicAvgExplanation = l10n.isIndonesian
          ? 'Tidak ada transaksi dengan kata kunci ini pada periode terpilih.'
          : 'No transactions found matching these keywords in the selected period.';
    }

    Transaction? maxTx;
    Transaction? minTx;
    if (matchingTxs.isNotEmpty) {
      maxTx = matchingTxs.reduce(
        (curr, next) => curr.amount > next.amount ? curr : next,
      );
      minTx = matchingTxs.reduce(
        (curr, next) => curr.amount < next.amount ? curr : next,
      );
    }

    final sortedByDate = List<Transaction>.from(matchingTxs)
      ..sort((a, b) => a.transactionDate.compareTo(b.transactionDate));
    final earliestDate = sortedByDate.isNotEmpty
        ? DateFormat('d MMM yyyy', l10n.dateLocaleCode)
            .format(sortedByDate.first.transactionDate)
        : '';
    final latestDate = sortedByDate.isNotEmpty
        ? DateFormat('d MMM yyyy', l10n.dateLocaleCode)
            .format(sortedByDate.last.transactionDate)
        : '';

    // Find candidate recommendation tokens from matching transactions
    final matchedTokens = <String>{};
    for (final tx in matchingTxs) {
      final desc = tx.description.isNotEmpty ? tx.description : (tx.note ?? widget.categoryName);
      matchedTokens.addAll(extractTokens(desc));
    }
    final candidateTokens = matchedTokens.difference(_activeKeywords);
    final recommendations = <String, int>{};
    for (final candidate in candidateTokens) {
      final otherCount = _currentCategoryTransactions
          .where((t) =>
              !matchingTxs.contains(t) &&
              _matchesKeywords(t, {candidate}))
          .length;
      if (otherCount > 0) {
        recommendations[candidate] = otherCount;
      }
    }

    final displayTitle = _activeKeywords.isNotEmpty
        ? _activeKeywords.join(' + ')
        : widget.description;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.35,
      maxChildSize: 0.88,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          ),
          child: Column(
            children: [
              // Fixed Top Header & Drag Handle
              Container(
                padding: EdgeInsets.fromLTRB(20.w, 12.h, 12.w, 8.h),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(24.r)),
                  border: Border(
                    bottom: BorderSide(
                      color: borderColor.withValues(alpha: 0.5),
                      width: 1,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 36.w,
                        height: 4.h,
                        margin: EdgeInsets.only(bottom: 12.h),
                        decoration: BoxDecoration(
                          color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(10.w),
                          decoration: BoxDecoration(
                            color: widget.categoryColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: CategoryIcon(
                            iconName: widget.iconName,
                            color: widget.categoryColor,
                            size: 20.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.isIndonesian
                                    ? 'Transaksi "$displayTitle"'
                                    : '"$displayTitle" Transactions',
                                style: TextStyle(
                                  fontSize: 14.sp,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                '${widget.categoryName} • ${_getPeriodContextLabel(_period, _targetDate, _customRange, l10n)}',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color: cs.onSurfaceVariant,
                            size: 20.sp,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Scrollable Body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 24.h),
                  children: [
                    // Time Period Selector
                    TimePeriodSelector(
                      selectedPeriod: _period,
                      onPeriodChanged: (newPeriod) {
                        if (newPeriod == 'Custom') {
                          _openCustomDateRangePicker();
                        } else {
                          setState(() {
                            _period = newPeriod;
                          });
                          _loadTransactions();
                        }
                      },
                      onCustomDateSelected: (range) {
                        setState(() {
                          _customRange = AppDateTimeRange(
                            start: range.start,
                            end: range.end,
                          );
                          _period = 'Custom';
                        });
                        _loadTransactions();
                      },
                    ),
                    SizedBox(height: 8.h),

                    // Period Date Navigator (if not All)
                    if (_period.toLowerCase() != 'all') ...[
                      PeriodDateNavigator(
                        period: _period,
                        targetDate: _targetDate,
                        customRange: _customRange,
                        onDateChanged: (newDate) {
                          setState(() {
                            _targetDate = newDate;
                          });
                          _loadTransactions();
                        },
                        onCustomTap: _openCustomDateRangePicker,
                      ),
                      SizedBox(height: 10.h),
                    ],

                    if (_isLoading) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2.r),
                        child: LinearProgressIndicator(
                          backgroundColor:
                              widget.categoryColor.withValues(alpha: 0.1),
                          valueColor: AlwaysStoppedAnimation<Color>(
                              widget.categoryColor),
                          minHeight: 2.5.h,
                        ),
                      ),
                      SizedBox(height: 8.h),
                    ],

                    // Active Keywords Bar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.tag_rounded,
                              size: 14.sp,
                              color: widget.categoryColor,
                            ),
                            SizedBox(width: 6.w),
                            Text(
                              l10n.activeKeywordsTagLabel,
                              style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: () => _showSearchAndMergeModal(
                            context,
                            widget.allCategoryTransactions,
                          ),
                          borderRadius: BorderRadius.circular(12.r),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6.w,
                              vertical: 2.h,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 14.sp,
                                  color: widget.categoryColor,
                                ),
                                SizedBox(width: 4.w),
                                Text(
                                  l10n.mergeKeywordsButton,
                                  style: TextStyle(
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w700,
                                    color: widget.categoryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    Wrap(
                      spacing: 6.w,
                      runSpacing: 6.h,
                      children: _activeKeywords.map((kw) {
                        return Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: widget.categoryColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(16.r),
                            border: Border.all(
                              color: widget.categoryColor
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                kw,
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w700,
                                  color: widget.categoryColor,
                                ),
                              ),
                              if (_activeKeywords.length > 1) ...[
                                SizedBox(width: 4.w),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _activeKeywords.remove(kw);
                                    });
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14.sp,
                                    color: widget.categoryColor,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                    SizedBox(height: 12.h),

                    // Smart Merge Recommendations
                    if (recommendations.isNotEmpty) ...[
                      Container(
                        padding: EdgeInsets.all(12.w),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B82F6).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: const Color(0xFF3B82F6).withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 14.sp,
                                  color: const Color(0xFF3B82F6),
                                ),
                                SizedBox(width: 6.w),
                                Expanded(
                                  child: Text(
                                    l10n.suggestedRelatedWords,
                                    style: TextStyle(
                                      fontSize: 11.sp,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF2563EB),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              l10n.isIndonesian
                                  ? 'Ditemukan transaksi lain di kategori ${widget.categoryName} yang memuat kata berikut. Ingin disatukan?'
                                  : 'Found other transactions in category ${widget.categoryName} containing these words. Merge them?',
                              style: TextStyle(
                                fontSize: 10.sp,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Wrap(
                              spacing: 6.w,
                              runSpacing: 6.h,
                              children: recommendations.entries.map((entry) {
                                return ActionChip(
                                  avatar: Icon(
                                    Icons.add_rounded,
                                    size: 14.sp,
                                    color: const Color(0xFF2563EB),
                                  ),
                                  label: Text(
                                    '${entry.key} (+${entry.value} ${l10n.isIndonesian ? 'data' : 'items'})',
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF2563EB),
                                    ),
                                  ),
                                  backgroundColor:
                                      const Color(0xFF3B82F6).withValues(alpha: 0.12),
                                  side: BorderSide(
                                    color: const Color(0xFF3B82F6)
                                        .withValues(alpha: 0.3),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14.r),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _activeKeywords.add(entry.key);
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 12.h),
                    ],

                    // Section 1: Ringkasan Biaya Transaksi
                    Text(
                      l10n.totalAccumulatedExpense,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: _buildMetricCard(
                            cs: cs,
                            bgColor: cardBgColor,
                            borderColor: borderColor,
                            title: l10n.totalExpense,
                            value: CurrencyFormatter.formatRupiah(totalAmount),
                            valueColor: const Color(0xFFEF4444),
                            icon: Icons.account_balance_wallet_rounded,
                            iconColor: const Color(0xFFEF4444),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Expanded(
                          flex: 3,
                          child: _buildMetricCard(
                            cs: cs,
                            bgColor: cardBgColor,
                            borderColor: borderColor,
                            title: l10n.transactionFrequency,
                            value: '$count ${l10n.timesUnit}',
                            valueColor: cs.onSurface,
                            icon: Icons.repeat_rounded,
                            iconColor: const Color(0xFF3B82F6),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8.h),
                    _buildMetricCard(
                      cs: cs,
                      bgColor: cardBgColor,
                      borderColor: borderColor,
                      title: l10n.averagePerTxLabel.replaceAll(':', ''),
                      value: CurrencyFormatter.formatRupiah(avgAmount),
                      valueColor: cs.onSurface,
                      icon: Icons.analytics_rounded,
                      iconColor: const Color(0xFF8B5CF6),
                      subtitle: l10n.isIndonesian
                          ? 'Berdasarkan $count transaksi yang memuat kata kunci terpilih'
                          : 'Based on $count transactions matching selected keywords',
                    ),
                    SizedBox(height: 8.h),
                    _buildPeriodicAverageCard(
                      cs: cs,
                      isDark: isDark,
                      bgColor: cardBgColor,
                      borderColor: borderColor,
                      l10n: l10n,
                      amount: periodicAvgAmount,
                      explanation: periodicAvgExplanation,
                    ),
                    SizedBox(height: 14.h),

                    // Section 2: Porsi & Detail Insight
                    Text(
                      l10n.comparativeAnalysis,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Container(
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: cardBgColor,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.pie_chart_rounded,
                                size: 16.sp,
                                color: widget.categoryColor,
                              ),
                              SizedBox(width: 8.w),
                              Expanded(
                                child: Text(
                                  l10n.isIndonesian
                                      ? 'Porsi terhadap Kategori ${widget.categoryName}'
                                      : 'Share of Category ${widget.categoryName}',
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 3.h,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.categoryColor
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Text(
                                  '${percentageOfCategory.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    fontSize: 11.sp,
                                    fontWeight: FontWeight.w800,
                                    color: widget.categoryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 8.h),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6.r),
                            child: LinearProgressIndicator(
                              value: (percentageOfCategory / 100)
                                  .clamp(0.0, 1.0),
                              minHeight: 6.h,
                              backgroundColor: cs.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  widget.categoryColor),
                            ),
                          ),
                          SizedBox(height: 12.h),
                          Text(
                            l10n.isIndonesian
                                ? 'Transaksi dengan kata kunci ini menyumbang ${percentageOfCategory.toStringAsFixed(1)}% dari total pengeluaran kategori ${widget.categoryName} (${CurrencyFormatter.formatRupiah(_currentCategoryTotalAmount)}).'
                                : 'Transactions with these keywords contribute ${percentageOfCategory.toStringAsFixed(1)}% of total expenses in category ${widget.categoryName} (${CurrencyFormatter.formatRupiah(_currentCategoryTotalAmount)}).',
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: cs.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                          if (count > 1 && earliestDate.isNotEmpty) ...[
                            SizedBox(height: 10.h),
                            Divider(color: borderColor, height: 1),
                            SizedBox(height: 10.h),
                            Row(
                              children: [
                                Icon(
                                  Icons.date_range_rounded,
                                  size: 14.sp,
                                  color: cs.onSurfaceVariant,
                                ),
                                SizedBox(width: 6.w),
                                Expanded(
                                  child: Text(
                                    l10n.isIndonesian
                                        ? 'Rentang: $earliestDate s/d $latestDate'
                                        : 'Range: $earliestDate to $latestDate',
                                    style: TextStyle(
                                      fontSize: 11.sp,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (maxTx != null && minTx != null && count > 1) ...[
                            SizedBox(height: 6.h),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${l10n.highest}: ${CurrencyFormatter.formatRupiah(maxTx.amount)}',
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  '${l10n.lowest}: ${CurrencyFormatter.formatRupiah(minTx.amount)}',
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(height: 14.h),

                    // Section 3: Call to Action to See Full Details
                    Container(
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: widget.categoryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: widget.categoryColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.format_list_bulleted_rounded,
                                size: 16.sp,
                                color: widget.categoryColor,
                              ),
                              SizedBox(width: 8.w),
                              Expanded(
                                child: Text(
                                  l10n.isIndonesian
                                      ? 'Ingin melihat riwayat lengkap & menyesuaikan transaksi?'
                                      : 'Want to view full history & customize transactions?',
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 6.h),
                          Text(
                            l10n.isIndonesian
                                ? 'Jelajahi seluruh transaksi, keluarkan data yang kurang cocok (satuan atau pilih banyak), dan tambahkan kata kunci penggabungan lainnya.'
                                : 'Explore all transactions, exclude mismatched records (single or bulk), and merge additional keywords.',
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: cs.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                          SizedBox(height: 12.h),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: widget.categoryColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: EdgeInsets.symmetric(vertical: 12.h),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12.r),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(context); // Close bottom sheet
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        DescriptionTransactionsPage(
                                      description: widget.description,
                                      initialKeywords: _activeKeywords,
                                      categoryId: widget.categoryId,
                                      categoryName: widget.categoryName,
                                      iconName: widget.iconName,
                                      categoryColor: widget.categoryColor,
                                      period: _period,
                                      targetDate: _targetDate,
                                      customRange: _customRange,
                                      initialTransactions: matchingTxs,
                                    ),
                                  ),
                                );
                              },
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    l10n.openFullTransactionDetails,
                                    style: TextStyle(
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 15.sp,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMetricCard({
    required ColorScheme cs,
    required Color bgColor,
    required Color borderColor,
    required String title,
    required String value,
    required Color valueColor,
    required IconData icon,
    required Color iconColor,
    String? subtitle,
  }) {
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14.sp, color: iconColor),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w800,
                color: valueColor,
                letterSpacing: -0.3,
              ),
              maxLines: 1,
            ),
          ),
          if (subtitle != null) ...[
            SizedBox(height: 4.h),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 9.sp,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPeriodicAverageCard({
    required ColorScheme cs,
    required bool isDark,
    required Color bgColor,
    required Color borderColor,
    required AppLocalizations l10n,
    required double amount,
    required String explanation,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.timelapse_rounded,
                    size: 15.sp,
                    color: widget.categoryColor,
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    l10n.isIndonesian ? 'Rata-rata Berkala' : 'Periodic Average',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
              Text(
                _getPeriodContextLabel(_period, _targetDate, _customRange, l10n),
                style: TextStyle(
                  fontSize: 10.5.sp,
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          // Frequency Selector Pills
          Container(
            padding: EdgeInsets.all(3.w),
            decoration: BoxDecoration(
              color: isDark ? cs.surfaceContainerHighest : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Row(
              children: PeriodicAverageType.values.map((type) {
                final isSelected = _selectedAverageType == type;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedAverageType = type;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: EdgeInsets.symmetric(vertical: 6.h),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isDark ? cs.surface : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9.r),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        _getAverageTypeLabel(type, l10n),
                        style: TextStyle(
                          fontSize: 10.5.sp,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? (isDark ? cs.onSurface : const Color(0xFF0F172A))
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          SizedBox(height: 12.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                CurrencyFormatter.formatRupiah(amount),
                style: TextStyle(
                  fontSize: 17.sp,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(width: 4.w),
              Text(
                _getAverageTypeSuffix(_selectedAverageType, l10n),
                style: TextStyle(
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (explanation.isNotEmpty) ...[
            SizedBox(height: 3.h),
            Text(
              explanation,
              style: TextStyle(
                fontSize: 10.5.sp,
                color: cs.onSurfaceVariant,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
