import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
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
import '../../../transactions/presentation/components/custom_numpad.dart';
import '../../../../data/local/database/app_database.dart';
import '../cubit/debt_cubit.dart';

class AddLoanPage extends StatefulWidget {
  final Debt? debtToEdit;
  final Person? personToEdit;

  const AddLoanPage({
    super.key,
    this.debtToEdit,
    this.personToEdit,
  });

  @override
  State<AddLoanPage> createState() => _AddLoanPageState();
}

class _AddLoanPageState extends State<AddLoanPage> {
  final DebtCubit _cubit = locator<DebtCubit>();
  List<Wallet> _wallets = [];
  Wallet? _selectedWallet;
  bool _isWalletDropdownOpen = false;
  bool _isCash = false; // false = Talangan / Non-Tunai, true = Pinjaman Tunai

  bool isDebt = true; // "Saya Hutang" = true, "Pinjamkan" = false
  late final TextEditingController _amountController;
  bool _isNumpadVisible = false;
  late final TextEditingController _contactController;
  late final TextEditingController _noteController;
  final FocusNode _contactFocusNode = FocusNode();
  final FocusNode _noteFocusNode = FocusNode();
  late DateTime _transactionDate;
  late DateTime _dueDate;
  late bool _hasDueDate;

  @override
  void initState() {
    super.initState();
    final editDebt = widget.debtToEdit;
    if (editDebt != null) {
      isDebt = editDebt.type == 'debt';
      _amountController = TextEditingController(
        text: CurrencyFormatter.format(editDebt.totalAmount.toStringAsFixed(0)),
      );
      _contactController = TextEditingController(text: widget.personToEdit?.name ?? '');
      _noteController = TextEditingController(text: editDebt.description);
      _transactionDate = editDebt.createdAt;
      _dueDate = editDebt.dueDate ?? DateTime.now().add(const Duration(days: 30));
      _hasDueDate = editDebt.dueDate != null;
      _isCash = isDebt ? (editDebt.walletId != null) : true;
    } else {
      _amountController = TextEditingController(text: '0');
      _contactController = TextEditingController();
      _noteController = TextEditingController();
      _transactionDate = DateTime.now();
      _dueDate = DateTime.now().add(const Duration(days: 30));
      _hasDueDate = true;
      _isCash = !isDebt;
    }
    _loadWallets();
  }

  Future<void> _loadWallets() async {
    final wallets = await _cubit.getWallets();
    setState(() {
      _wallets = wallets;
      if (widget.debtToEdit?.walletId != null) {
        final matched = wallets.where((w) => w.id == widget.debtToEdit!.walletId);
        _selectedWallet = matched.isNotEmpty ? matched.first : (wallets.isNotEmpty ? wallets.first : null);
      } else if (wallets.isNotEmpty && _selectedWallet == null) {
        _selectedWallet = wallets.first;
      }
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _contactController.dispose();
    _noteController.dispose();
    _contactFocusNode.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  String get _amount =>
      CurrencyInputHelper.extractRawDigits(_amountController.text);

  void _onKeyPressed(String value) {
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

  Future<void> _selectTransactionDate() async {
    _contactFocusNode.unfocus();
    _noteFocusNode.unfocus();
    FocusScope.of(context).unfocus();

    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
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

    _contactFocusNode.unfocus();
    _noteFocusNode.unfocus();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    if (picked != null) {
      setState(() => _transactionDate = picked);
    }
  }

  Future<void> _selectDueDate() async {
    _contactFocusNode.unfocus();
    _noteFocusNode.unfocus();
    FocusScope.of(context).unfocus();

    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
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

    _contactFocusNode.unfocus();
    _noteFocusNode.unfocus();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _saveDebt() async {
    final l10n = context.l10n;
    if (_amount == '0' || _contactController.text.trim().isEmpty) {
      SakuToast.showError(context, l10n.completeDataError);
      return;
    }

    if (!isDebt && _selectedWallet == null) {
      SakuToast.showError(context, l10n.selectWallet);
      return;
    }

    final amount = double.parse(_amount);
    final useWallet = !isDebt || _isCash;
    final walletId = useWallet ? _selectedWallet?.id : null;

    if (widget.debtToEdit != null) {
      await _cubit.updateDebt(
        debtId: widget.debtToEdit!.id,
        contactName: _contactController.text.trim(),
        totalAmount: amount,
        type: isDebt ? 'debt' : 'loan',
        transactionDate: _transactionDate,
        dueDate: _hasDueDate ? _dueDate : null,
        description: _noteController.text.trim(),
        walletId: walletId,
        updateWallet: useWallet,
      );
    } else {
      await _cubit.addDebt(
        contactName: _contactController.text.trim(),
        totalAmount: amount,
        type: isDebt ? 'debt' : 'loan',
        transactionDate: _transactionDate,
        dueDate: _hasDueDate ? _dueDate : null,
        description: _noteController.text.trim(),
        walletId: walletId,
        updateWallet: useWallet,
      );
    }

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  String _getDateLabel(BuildContext context, DateTime date) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final selectedDay = DateTime(date.year, date.month, date.day);

    if (selectedDay == today) {
      return l10n.today;
    } else if (selectedDay == yesterday) {
      return l10n.yesterday;
    } else {
      return DateFormat('dd MMM yyyy', l10n.dateLocaleCode).format(date);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Determine active semantic color
    final feedbackColor = isDebt
        ? AppTheme.semanticRed
        : AppTheme.semanticGreen;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          color: Theme.of(context).iconTheme.color,
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          SizedBox(width: 48.w), // Counterbalance leading IconButton for perfect screen centering
        ],
        centerTitle: true,
        title: SizedBox(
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
                      left: isDebt ? 0 : tabWidth,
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
                              _contactFocusNode.unfocus();
                              _noteFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() => isDebt = true);
                            },
                            child: Container(
                              padding: EdgeInsets.symmetric(vertical: 8.h),
                              child: Text(
                                l10n.iOwe,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isDebt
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
                              _contactFocusNode.unfocus();
                              _noteFocusNode.unfocus();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                isDebt = false;
                                _isCash = true;
                              });
                            },
                            child: Container(
                              padding: EdgeInsets.symmetric(vertical: 8.h),
                              child: Text(
                                l10n.iLend,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: !isDebt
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
          _contactFocusNode.unfocus();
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
                                  _contactFocusNode.unfocus();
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
                                      l10n.nominalAmount,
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
                                  _contactFocusNode.unfocus();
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
                                        color: _isNumpadVisible
                                            ? feedbackColor.withValues(alpha: 0.08)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12.r),
                                        border: Border.all(
                                          color: _isNumpadVisible
                                              ? feedbackColor.withValues(alpha: 0.3)
                                              : Colors.transparent,
                                          width: 1,
                                        ),
                                      ),
                                      child: EditableAmountField(
                                        controller: _amountController,
                                        fontSize: 28.sp,
                                        prefixFontSize: 20.sp,
                                        color: feedbackColor,
                                        prefixColor: feedbackColor.withValues(alpha: 0.7),
                                        onTap: () {
                                          _contactFocusNode.unfocus();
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
                              // Contact Field - Text Input
                              _buildContactField(),
                              SizedBox(height: 10.h),

                              // Transaction Date
                              _buildDateField(
                                icon: Icons.calendar_today_outlined,
                                label: l10n.transactionDateLabel,
                                value: _getDateLabel(context, _transactionDate),
                                onTap: () {
                                  _contactFocusNode.unfocus();
                                  _noteFocusNode.unfocus();
                                  FocusScope.of(context).unfocus();
                                  if (_isNumpadVisible) {
                                    setState(() => _isNumpadVisible = false);
                                  }
                                  _selectTransactionDate();
                                },
                              ),
                              SizedBox(height: 10.h),

                              // Due Date Toggle Row
                              _buildDueDateField(),
                              SizedBox(height: 10.h),

                              // Transaction Nature & Wallet Section
                              _buildTransactionNatureAndWalletSection(),
                              SizedBox(height: 10.h),

                              // Notes
                              _buildNotesField(),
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
                        onPressed: _saveDebt,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF111111),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16.r),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          l10n.saveButton,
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

  Widget _buildContactField() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: isDark
              ? cs.outline.withValues(alpha: 0.3)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.person_outline,
            color: cs.onSurface.withValues(alpha: 0.5),
            size: 18.sp,
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.contactLabel,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                TextField(
                  controller: _contactController,
                  focusNode: _contactFocusNode,
                  cursorColor: cs.primary,
                  onTap: () {
                    if (_isNumpadVisible) {
                      setState(() => _isNumpadVisible = false);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: l10n.enterContactNameHint,
                    hintStyle: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.4),
                      fontSize: 14.sp,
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
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField({
    required IconData icon,
    required String label,
    required String value,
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
            color: isDark
                ? cs.outline.withValues(alpha: 0.3)
                : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: cs.onSurface.withValues(alpha: 0.5), size: 18.sp),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  SizedBox(height: 1.h),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDueDateField() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        _contactFocusNode.unfocus();
        _noteFocusNode.unfocus();
        FocusScope.of(context).unfocus();
        if (_isNumpadVisible) {
          setState(() => _isNumpadVisible = false);
        }
        if (_hasDueDate) _selectDueDate();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isDark
                ? cs.outline.withValues(alpha: 0.3)
                : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_available_outlined,
              color: cs.onSurface.withValues(alpha: 0.5),
              size: 18.sp,
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.dueDateLabel,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  SizedBox(height: 1.h),
                  Text(
                    _hasDueDate ? _getDateLabel(context, _dueDate) : l10n.noDueDate,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w500,
                      color: _hasDueDate
                          ? cs.onSurface
                          : cs.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            ),
            Transform.scale(
              scale: 0.7,
              child: CupertinoSwitch(
                value: _hasDueDate,
                activeTrackColor: AppTheme.primaryBlue,
                onChanged: (val) => setState(() => _hasDueDate = val),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesField() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: isDark
              ? cs.outline.withValues(alpha: 0.3)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.edit_outlined,
            color: cs.onSurface.withValues(alpha: 0.5),
            size: 18.sp,
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: TextField(
              controller: _noteController,
              focusNode: _noteFocusNode,
              textAlignVertical: TextAlignVertical.center,
              cursorColor: cs.primary,
              onTap: () {
                if (_isNumpadVisible) {
                  setState(() => _isNumpadVisible = false);
                }
              },
              decoration: InputDecoration(
                hintText: l10n.writeNoteHint,
                hintStyle: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.4),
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
                color: cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionNatureAndWalletSection() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!isDebt) {
      // Pinjamkan (Loan): Pasti mengeluarkan uang kas/saldo dari dompet
      return _buildWalletDropdown();
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerLow : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: isDark
              ? cs.outline.withValues(alpha: 0.3)
              : const Color(0xFFE5E7EB),
        ),
      ),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Label
          Row(
            children: [
              Icon(
                Icons.swap_horizontal_circle_outlined,
                color: cs.onSurface.withValues(alpha: 0.5),
                size: 16.sp,
              ),
              SizedBox(width: 8.w),
              Text(
                l10n.transactionNature,
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withValues(alpha: 0.6),
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),

          // Segmented Tabs: Talangan / Non-Tunai vs Pinjaman Tunai
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? cs.surfaceContainerHighest.withValues(alpha: 0.4)
                  : const Color(0xFFEAECEF),
              borderRadius: BorderRadius.circular(12.r),
            ),
            padding: EdgeInsets.all(3.w),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _contactFocusNode.unfocus();
                      _noteFocusNode.unfocus();
                      FocusScope.of(context).unfocus();
                      setState(() => _isCash = false);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(vertical: 8.h),
                      decoration: BoxDecoration(
                        color: !_isCash
                            ? (isDark ? cs.surfaceContainerHigh : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9.r),
                        boxShadow: !_isCash
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : [],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.shopping_bag_outlined,
                            size: 14.sp,
                            color: !_isCash
                                ? AppTheme.semanticRed
                                : cs.onSurface.withValues(alpha: 0.5),
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            l10n.nonCashTalangan,
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: !_isCash
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: !_isCash
                                  ? (isDark ? Colors.white : const Color(0xFF1F2937))
                                  : cs.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _contactFocusNode.unfocus();
                      _noteFocusNode.unfocus();
                      FocusScope.of(context).unfocus();
                      setState(() => _isCash = true);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(vertical: 8.h),
                      decoration: BoxDecoration(
                        color: _isCash
                            ? (isDark ? cs.surfaceContainerHigh : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9.r),
                        boxShadow: _isCash
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : [],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.payments_outlined,
                            size: 14.sp,
                            color: _isCash
                                ? AppTheme.primaryBlue
                                : cs.onSurface.withValues(alpha: 0.5),
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            l10n.cashLoan,
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: _isCash
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: _isCash
                                  ? (isDark ? Colors.white : const Color(0xFF1F2937))
                                  : cs.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 8.h),

          // Helper Explanation Text
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4.w),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 13.sp,
                  color: cs.onSurface.withValues(alpha: 0.4),
                ),
                SizedBox(width: 6.w),
                Expanded(
                  child: Text(
                    !_isCash ? l10n.talanganDebtDesc : l10n.cashDebtDesc,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: cs.onSurface.withValues(alpha: 0.55),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Animated Wallet Selector (Visible only when _isCash is true)
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _isCash
                ? Column(
                    children: [
                      SizedBox(height: 10.h),
                      _buildWalletDropdown(),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletDropdown() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? cs.surfaceContainerHighest.withValues(alpha: 0.3)
            : Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: isDark
              ? cs.outline.withValues(alpha: 0.3)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Wallet Header Row
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _contactFocusNode.unfocus();
              _noteFocusNode.unfocus();
              FocusScope.of(context).unfocus();
              if (_isNumpadVisible) {
                setState(() => _isNumpadVisible = false);
              }
              setState(() => _isWalletDropdownOpen = !_isWalletDropdownOpen);
            },
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
              child: Row(
                children: [
                  // Wallet Icon
                  Container(
                    width: 32.w,
                    height: 32.w,
                    decoration: BoxDecoration(
                      color: (Color(
                        _selectedWallet?.iconColor ?? 0xFFE8F0FE,
                      )).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    alignment: Alignment.center,
                    child: CategoryIcon(
                      iconName: _selectedWallet?.icon ?? 'wallet',
                      color: Color(_selectedWallet?.iconColor ?? 0xFF1976D2),
                      size: 16.sp,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.accountWalletLabel,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: cs.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                        SizedBox(height: 1.h),
                        Text(
                          _selectedWallet?.name ?? l10n.selectWallet,
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w500,
                            color: _selectedWallet != null
                                ? cs.onSurface
                                : cs.onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _isWalletDropdownOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: cs.onSurface.withValues(alpha: 0.5),
                    size: 18.sp,
                  ),
                ],
              ),
            ),
          ),

          // Expandable Wallet List
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _isWalletDropdownOpen
                ? Column(
                    children: [
                      // Divider when open
                      Container(
                        height: 1,
                        color: isDark
                            ? cs.outline.withValues(alpha: 0.3)
                            : const Color(0xFFE5E7EB),
                      ),
                      ..._wallets.map((wallet) {
                        final isSelected = _selectedWallet?.id == wallet.id;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _selectedWallet = wallet;
                              _isWalletDropdownOpen = false;
                            });
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 10.h,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : const Color(0xFFF3F4F6))
                                  : Colors.transparent,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32.w,
                                  height: 32.w,
                                  decoration: BoxDecoration(
                                    color: Color(
                                      wallet.iconColor,
                                    ).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                  alignment: Alignment.center,
                                  child: CategoryIcon(
                                    iconName: wallet.icon,
                                    color: Color(wallet.iconColor),
                                    size: 16.sp,
                                  ),
                                ),
                                SizedBox(width: 10.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        wallet.name,
                                        style: TextStyle(
                                          fontSize: 13.sp,
                                          fontWeight: FontWeight.w600,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                      SizedBox(height: 1.h),
                                      Text(
                                        '${l10n.isIndonesian ? 'Saldo' : 'Balance'}: Rp ${CurrencyFormatter.format(wallet.currentBalance.toStringAsFixed(0))}',
                                        style: TextStyle(
                                          fontSize: 11.sp,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: AppTheme.semanticGreen,
                                    size: 16.sp,
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
