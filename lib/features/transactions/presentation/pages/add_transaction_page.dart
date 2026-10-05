import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../../../core/injection.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/presentation/components/category_icon.dart';
import '../../../../core/presentation/components/editable_amount_field.dart';
import '../../../../core/presentation/components/saku_toast.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/currency_input_helper.dart';
import '../../../../data/local/database/app_database.dart';
import '../../../dashboard/presentation/cubit/transaction_cubit.dart';
import '../components/custom_numpad.dart';
import 'category_selection_page.dart';
import 'wallet_selection_page.dart';

class AddTransactionPage extends StatefulWidget {
  /// Pass existing transaction for edit mode
  final Transaction? existingTransaction;
  final Category? existingCategory;
  final Wallet? existingWallet;

  const AddTransactionPage({
    super.key,
    this.existingTransaction,
    this.existingCategory,
    this.existingWallet,
  });

  @override
  State<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<AddTransactionPage> {
  bool isExpense = true;
  final TextEditingController _amountController =
      TextEditingController(text: '0');
  String note = '';
  bool _isNumpadVisible = false;
  bool _showValidationErrors = false;
  final FocusNode _noteFocusNode = FocusNode();
  final TextEditingController _noteController = TextEditingController();
  DateTime selectedDate = DateTime.now();
  TimeOfDay selectedTime = TimeOfDay.now();
  Map<String, dynamic>? selectedCategory;
  Map<String, dynamic>? selectedWallet;

  bool get isEditMode => widget.existingTransaction != null;
  late final TransactionCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = locator<TransactionCubit>();

    // Pre-fill data for edit mode
    if (isEditMode) {
      final tx = widget.existingTransaction!;
      isExpense = tx.type == 'expense';
      _amountController.text =
          CurrencyFormatter.format(tx.amount.toStringAsFixed(0));
      note = tx.note ?? tx.description;
      _noteController.text = note;
      selectedDate = tx.transactionDate;
      selectedTime = TimeOfDay.fromDateTime(tx.transactionDate);

      // Pre-fill category
      if (widget.existingCategory != null) {
        final cat = widget.existingCategory!;
        selectedCategory = {
          'id': cat.id,
          'name': cat.name,
          'iconName': cat.icon,
          'color': Color(cat.iconColor),
          'isExpense': cat.type == 'expense',
        };
      }

      // Pre-fill wallet
      if (widget.existingWallet != null) {
        final wal = widget.existingWallet!;
        selectedWallet = {
          'id': wal.id,
          'name': wal.name,
          'balance': wal.currentBalance,
          'iconName': wal.icon,
          'color': Color(wal.iconColor),
        };
      }
    }
  }

  @override
  void dispose() {
    SakuToast.dismiss();
    _amountController.dispose();
    _noteFocusNode.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String get amount =>
      CurrencyInputHelper.extractRawDigits(_amountController.text);

  void _onKeyPressed(String value) {
    SakuToast.dismiss();
    final res = CurrencyInputHelper.insertKey(
      currentText: _amountController.text,
      selection: _amountController.selection,
      key: value,
    );
    setState(() {
      _amountController.value = TextEditingValue(
        text: res.formattedText,
        selection: TextSelection.collapsed(offset: res.cursorOffset),
      );
    });
  }

  void _onDelete() {
    SakuToast.dismiss();
    final res = CurrencyInputHelper.deleteKey(
      currentText: _amountController.text,
      selection: _amountController.selection,
    );
    setState(() {
      _amountController.value = TextEditingValue(
        text: res.formattedText,
        selection: TextSelection.collapsed(offset: res.cursorOffset),
      );
    });
  }

  Future<void> _selectDate() async {
    _noteFocusNode.unfocus();
    FocusScope.of(context).unfocus();

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppTheme.primaryBlue,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black87,
            ),
          ),
          child: child!,
        );
      },
    );

    _noteFocusNode.unfocus();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    if (picked != null && picked != selectedDate) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  String _getDateLabel(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final selectedDay = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    if (selectedDay == today) {
      return l10n.today;
    } else if (selectedDay == yesterday) {
      return l10n.yesterday;
    } else {
      return DateFormat('dd MMM yyyy', l10n.dateLocaleCode).format(selectedDate);
    }
  }

  Future<void> _selectTime() async {
    _noteFocusNode.unfocus();
    FocusScope.of(context).unfocus();

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: selectedTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppTheme.primaryBlue,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black87,
            ),
          ),
          child: child!,
        );
      },
    );

    _noteFocusNode.unfocus();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    if (picked != null && picked != selectedTime) {
      setState(() {
        selectedTime = picked;
      });
    }
  }

  String _getTimeLabel(BuildContext context) {
    final now = TimeOfDay.now();
    if (selectedTime.hour == now.hour && selectedTime.minute == now.minute) {
      return context.l10n.isIndonesian ? 'Sekarang' : 'Now';
    } else {
      final hour = selectedTime.hour.toString().padLeft(2, '0');
      final minute = selectedTime.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    }
  }

  Future<void> _saveTransaction() async {
    final l10n = context.l10n;
    // Validate
    if (amount == '0' || double.tryParse(amount) == null) {
      setState(() => _showValidationErrors = true);
      _showError(l10n.amountRequired);
      return;
    }
    if (selectedCategory == null) {
      setState(() => _showValidationErrors = true);
      _showError(l10n.categoryRequired);
      return;
    }
    if (selectedWallet == null) {
      setState(() => _showValidationErrors = true);
      _showError(l10n.walletRequired);
      return;
    }

    final transactionDate = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    try {
      if (isEditMode) {
        // Update existing transaction
        final updatedTransaction = widget.existingTransaction!.copyWith(
          walletId: selectedWallet!['id'] as int,
          categoryId: selectedCategory!['id'] as int,
          amount: double.parse(amount),
          type: isExpense ? 'expense' : 'income',
          description: note,
          note: Value(note.isNotEmpty ? note : null),
          transactionDate: transactionDate,
          updatedAt: DateTime.now(),
        );
        await _cubit.updateTransaction(updatedTransaction);
      } else {
        // Create new transaction
        await _cubit.addTransaction(
          walletId: selectedWallet!['id'] as int,
          categoryId: selectedCategory!['id'] as int,
          amount: double.parse(amount),
          type: isExpense ? 'expense' : 'income',
          transactionDate: transactionDate,
          description: note,
          note: note.isNotEmpty ? note : null,
        );
      }

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      _showError('${l10n.failed}: $e');
    }
  }

  void _showError(String message) {
    SakuToast.showError(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final feedbackColor = isExpense
        ? AppTheme.semanticRed
        : AppTheme.semanticGreen;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
        leading: IconButton(
          icon: Icon(Icons.close, size: 20.sp),
          color: Theme.of(context).iconTheme.color,
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          SizedBox(width: 48.w), // Balanced center alignment
        ],
        centerTitle: true,
        title: isEditMode
            ? Text(
                context.l10n.editTransactionTitle,
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              )
            : SizedBox(
                width: 215.w,
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Theme.of(context).colorScheme.surfaceContainerLow
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(24.r),
                  ),
                  padding: EdgeInsets.all(3.w),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final tabWidth = constraints.maxWidth / 2;
                      return Stack(
                        children: [
                          // Sliding indicator
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut,
                            left: isExpense ? 0 : tabWidth,
                            top: 0,
                            bottom: 0,
                            width: tabWidth,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                borderRadius: BorderRadius.circular(20.r),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.05),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Tab labels
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    SakuToast.dismiss();
                                    _noteFocusNode.unfocus();
                                    FocusScope.of(context).unfocus();
                                    if (!isExpense) {
                                      setState(() {
                                        isExpense = true;
                                        selectedCategory = null;
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(vertical: 6.h),
                                    child: Text(
                                      context.l10n.typeExpense,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: isExpense
                                            ? AppTheme.semanticRed
                                            : AppTheme.lightTextSecondary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.sp,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    SakuToast.dismiss();
                                    _noteFocusNode.unfocus();
                                    FocusScope.of(context).unfocus();
                                    if (isExpense) {
                                      setState(() {
                                        isExpense = false;
                                        selectedCategory = null;
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(vertical: 6.h),
                                    child: Text(
                                      context.l10n.typeIncome,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: !isExpense
                                            ? AppTheme.semanticGreen
                                            : AppTheme.lightTextSecondary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.sp,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          _noteFocusNode.unfocus();
          FocusScope.of(context).unfocus();
        },
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Amount Section - Interactive with Numpad Toggle
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  _noteFocusNode.unfocus();
                                  FocusScope.of(context).unfocus();
                                  setState(() {
                                    _isNumpadVisible = !_isNumpadVisible;
                                  });
                                },
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      context.l10n.enterAmount,
                                      style: TextStyle(
                                        color: AppTheme.lightTextSecondary,
                                        fontSize: 12.sp,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    SizedBox(width: 4.w),
                                    Icon(
                                      _isNumpadVisible
                                          ? Icons.keyboard_arrow_down_rounded
                                          : Icons.edit_note_rounded,
                                      size: 16.sp,
                                      color: AppTheme.lightTextSecondary,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 6.h),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  _noteFocusNode.unfocus();
                                  FocusScope.of(context).unfocus();
                                  if (!_isNumpadVisible) {
                                    setState(() => _isNumpadVisible = true);
                                  }
                                },
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Center(
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 14.w,
                                        vertical: 4.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: (_showValidationErrors &&
                                                (amount == '0' ||
                                                    double.tryParse(amount) == null))
                                            ? AppTheme.semanticRed
                                                .withValues(alpha: 0.08)
                                            : (_isNumpadVisible
                                                ? feedbackColor
                                                    .withValues(alpha: 0.08)
                                                : Colors.transparent),
                                        borderRadius: BorderRadius.circular(12.r),
                                        border: Border.all(
                                          color: (_showValidationErrors &&
                                                  (amount == '0' ||
                                                      double.tryParse(amount) == null))
                                              ? AppTheme.semanticRed
                                              : (_isNumpadVisible
                                                  ? feedbackColor
                                                      .withValues(alpha: 0.3)
                                                  : Colors.transparent),
                                          width: (_showValidationErrors &&
                                                  (amount == '0' ||
                                                      double.tryParse(amount) == null))
                                              ? 1.4
                                              : 1,
                                        ),
                                      ),
                                      child: EditableAmountField(
                                        controller: _amountController,
                                        fontSize: 28.sp,
                                        prefixFontSize: 20.sp,
                                        color: (_showValidationErrors &&
                                                (amount == '0' ||
                                                    double.tryParse(amount) == null))
                                            ? AppTheme.semanticRed
                                            : feedbackColor,
                                        prefixColor: (_showValidationErrors &&
                                                (amount == '0' ||
                                                    double.tryParse(amount) == null))
                                            ? AppTheme.semanticRed.withValues(alpha: 0.7)
                                            : feedbackColor.withValues(alpha: 0.7),
                                        onTap: () {
                                          _noteFocusNode.unfocus();
                                          FocusScope.of(context).unfocus();
                                          if (!_isNumpadVisible) {
                                            setState(() => _isNumpadVisible = true);
                                          }
                                        },
                                        onClear: () {
                                          setState(() {
                                            _amountController.value = const TextEditingValue(
                                              text: '0',
                                              selection: TextSelection.collapsed(offset: 1),
                                            );
                                          });
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Details Card (Extends all the way down seamlessly)
                        Container(
                          width: double.infinity,
                          constraints: BoxConstraints(
                            minHeight: (constraints.maxHeight - 88.h).clamp(
                              0.0,
                              double.infinity,
                            ),
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardTheme.color,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24.r),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, -2),
                              ),
                            ],
                          ),
                          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 24.h),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Date & Time
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildInputChip(
                                      icon: Icons.calendar_today_outlined,
                                      label: _getDateLabel(context),
                                      onTap: () {
                                        SakuToast.dismiss();
                                        _noteFocusNode.unfocus();
                                        FocusScope.of(context).unfocus();
                                        if (_isNumpadVisible) {
                                          setState(
                                            () => _isNumpadVisible = false,
                                          );
                                        }
                                        _selectDate();
                                      },
                                    ),
                                  ),
                                  SizedBox(width: 12.w),
                                  Expanded(
                                    child: _buildInputChip(
                                      icon: Icons.access_time_outlined,
                                      label: _getTimeLabel(context),
                                      onTap: () {
                                        SakuToast.dismiss();
                                        _noteFocusNode.unfocus();
                                        FocusScope.of(context).unfocus();
                                        if (_isNumpadVisible) {
                                          setState(
                                            () => _isNumpadVisible = false,
                                          );
                                        }
                                        _selectTime();
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 12.h),

                              // Category
                              _buildSelectionField(
                                leadingWidget: selectedCategory != null
                                    ? CategoryIcon(
                                        iconName:
                                            selectedCategory!['iconName'] ??
                                            selectedCategory!['icon']
                                                ?.toString() ??
                                            'category',
                                        color:
                                            selectedCategory!['color']
                                                as Color?,
                                        size: 18.sp,
                                      )
                                    : null,
                                icon: Icons.category_outlined,
                                label: context.l10n.categoryLabel,
                                isRequired: true,
                                hasError: _showValidationErrors &&
                                    selectedCategory == null,
                                errorMessage: context.l10n.categoryRequired,
                                value: selectedCategory != null
                                    ? selectedCategory!['name'] as String
                                    : (context.l10n.isIndonesian
                                        ? 'Pilih kategori...'
                                        : 'Select category...'),
                                isPlaceholder: selectedCategory == null,
                                onTap: () async {
                                  SakuToast.dismiss();
                                  _noteFocusNode.unfocus();
                                  FocusScope.of(context).unfocus();
                                  if (_isNumpadVisible) {
                                    setState(() => _isNumpadVisible = false);
                                  }
                                  final result =
                                      await Navigator.push<
                                        Map<String, dynamic>
                                      >(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              CategorySelectionPage(
                                                isExpense: isExpense,
                                              ),
                                        ),
                                      );
                                  SakuToast.dismiss();
                                  _noteFocusNode.unfocus();
                                  if (!mounted) return;
                                  if (result != null) {
                                    setState(() {
                                      selectedCategory = result;
                                      if (result['isExpense'] != null) {
                                        isExpense =
                                            result['isExpense'] as bool;
                                      }
                                    });
                                  }
                                },
                              ),
                              SizedBox(height: 12.h),

                              // Wallet
                              _buildSelectionField(
                                leadingWidget: selectedWallet != null
                                    ? CategoryIcon(
                                        iconName:
                                            selectedWallet!['iconName'] ??
                                            selectedWallet!['icon']
                                                ?.toString() ??
                                            'wallet',
                                        color:
                                            selectedWallet!['color'] as Color?,
                                        size: 18.sp,
                                      )
                                    : null,
                                icon: Icons.account_balance_wallet_outlined,
                                label: context.l10n.walletLabel,
                                isRequired: true,
                                hasError: _showValidationErrors &&
                                    selectedWallet == null,
                                errorMessage: context.l10n.walletRequired,
                                value: selectedWallet != null
                                    ? '${selectedWallet!['name']} (Rp ${CurrencyFormatter.format((selectedWallet!['balance'] as double).toStringAsFixed(0))})'
                                    : (context.l10n.isIndonesian
                                        ? 'Pilih dompet...'
                                        : 'Select wallet...'),
                                isPlaceholder: selectedWallet == null,
                                onTap: () async {
                                  SakuToast.dismiss();
                                  _noteFocusNode.unfocus();
                                  FocusScope.of(context).unfocus();
                                  if (_isNumpadVisible) {
                                    setState(() => _isNumpadVisible = false);
                                  }
                                  final result =
                                      await Navigator.push<
                                        Map<String, dynamic>
                                      >(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const WalletSelectionPage(),
                                        ),
                                      );
                                  SakuToast.dismiss();
                                  _noteFocusNode.unfocus();
                                  if (!mounted) return;
                                  if (result != null) {
                                    setState(() {
                                      selectedWallet = result;
                                    });
                                  }
                                },
                              ),
                              SizedBox(height: 12.h),

                              // Note Field
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 14.w,
                                  vertical: 12.h,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerLow
                                      : const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(12.r),
                                  border: Border.all(
                                    color: Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Theme.of(context)
                                            .colorScheme
                                            .outline
                                            .withValues(alpha: 0.3)
                                        : const Color(0xFFE5E7EB),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                      size: 18.sp,
                                    ),
                                    SizedBox(width: 10.w),
                                    Expanded(
                                      child: TextField(
                                        controller: _noteController,
                                        focusNode: _noteFocusNode,
                                        textAlignVertical:
                                            TextAlignVertical.center,
                                        onChanged: (value) {
                                          note = value;
                                        },
                                        onTap: () {
                                          SakuToast.dismiss();
                                          if (_isNumpadVisible) {
                                            setState(
                                              () => _isNumpadVisible = false,
                                            );
                                          }
                                        },
                                        cursorColor: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        decoration: InputDecoration(
                                          hintText: context.l10n.noteOptionalHint,
                                          hintStyle: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.4),
                                            fontSize: 14.sp,
                                            fontWeight: FontWeight.normal,
                                          ),
                                          filled: false,
                                          fillColor: Colors.transparent,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          isDense: true,
                                          contentPadding: EdgeInsets.zero,
                                        ),
                                        style: TextStyle(
                                          fontSize: 14.sp,
                                          fontWeight: FontWeight.w500,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: 20.h),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Collapsible Animated Numpad and Submit Button at bottom
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {}, // Prevent taps inside bottom container from bubbling
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  20.w,
                  10.h,
                  20.w,
                  MediaQuery.of(context).padding.bottom + 12.h,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Animated Slide-Up / Slide-Down Numpad
                    AnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOutCubic,
                      alignment: Alignment.topCenter,
                      child: _isNumpadVisible
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CustomNumpad(
                                  onKeyPressed: _onKeyPressed,
                                  onDelete: _onDelete,
                                  onSubmit: () {
                                    setState(() => _isNumpadVisible = false);
                                  },
                                  submitColor: feedbackColor,
                                ),
                                SizedBox(height: 12.h),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 48.h,
                      child: ElevatedButton(
                        onPressed: _saveTransaction,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF111111),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16.r),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          isEditMode ? context.l10n.saveChangesButton : context.l10n.saveButton,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isDark ? cs.outline.withValues(alpha: 0.3) : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18.sp, color: cs.onSurface),
            SizedBox(width: 6.w),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13.sp,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionField({
    IconData? icon,
    Widget? leadingWidget,
    Color? iconColor,
    required String label,
    required String value,
    bool isPlaceholder = false,
    bool isRequired = false,
    bool hasError = false,
    String? errorMessage,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color borderColor;
    Color bgColor;

    if (hasError) {
      borderColor = AppTheme.semanticRed;
      bgColor = isDark
          ? AppTheme.semanticRed.withValues(alpha: 0.12)
          : AppTheme.semanticRed.withValues(alpha: 0.05);
    } else {
      borderColor =
          isDark ? cs.outline.withValues(alpha: 0.3) : const Color(0xFFE5E7EB);
      bgColor = isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB);
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: borderColor,
            width: hasError ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            leadingWidget ??
                Icon(
                  icon ?? Icons.category_outlined,
                  color: hasError
                      ? AppTheme.semanticRed
                      : (iconColor ?? cs.onSurface.withValues(alpha: 0.5)),
                  size: 18.sp,
                ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w500,
                          color: hasError
                              ? AppTheme.semanticRed
                              : cs.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                      if (isRequired) ...[
                        Text(
                          ' *',
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.semanticRed,
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w500,
                      color: isPlaceholder
                          ? (hasError
                              ? AppTheme.semanticRed.withValues(alpha: 0.8)
                              : cs.onSurface.withValues(alpha: 0.4))
                          : cs.onSurface,
                    ),
                  ),
                  if (hasError && errorMessage != null) ...[
                    SizedBox(height: 4.h),
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 12.sp,
                          color: AppTheme.semanticRed,
                        ),
                        SizedBox(width: 4.w),
                        Text(
                          errorMessage,
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.semanticRed,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: hasError
                  ? AppTheme.semanticRed
                  : cs.onSurface.withValues(alpha: 0.4),
              size: 20.sp,
            ),
          ],
        ),
      ),
    );
  }
}
