import 'package:flutter/material.dart';
import 'currency_formatter.dart';

/// Represents the result of a cursor-aware currency input operation
class CurrencyInputResult {
  final String formattedText;
  final String rawDigits;
  final int cursorOffset;

  const CurrencyInputResult({
    required this.formattedText,
    required this.rawDigits,
    required this.cursorOffset,
  });

  @override
  String toString() =>
      'CurrencyInputResult(formatted: $formattedText, raw: $rawDigits, cursor: $cursorOffset)';
}

/// Helper for cursor-positioned currency insertion and deletion
class CurrencyInputHelper {
  /// Counts how many numerical digits (0-9) exist before [offset] in [text]
  static int countDigitsBeforeOffset(String text, int offset) {
    final clampedOffset = offset.clamp(0, text.length);
    int count = 0;
    for (int i = 0; i < clampedOffset; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        count++;
      }
    }
    return count;
  }

  /// Finds the cursor index in [formattedText] where exactly [digitCount] digits lie to the left
  static int findOffsetForDigitCount(String formattedText, int digitCount) {
    if (digitCount <= 0) return 0;
    int count = 0;
    for (int i = 0; i < formattedText.length; i++) {
      final code = formattedText.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        count++;
        if (count == digitCount) {
          return i + 1;
        }
      }
    }
    return formattedText.length;
  }

  /// Extracts only the numerical digits (0-9) from [text]
  static String extractRawDigits(String text) {
    return text.replaceAll(RegExp(r'[^0-9]'), '');
  }

  /// Inserts [key] ('0'..'9' or '000') into [currentText] based on [selection]
  static CurrencyInputResult insertKey({
    required String currentText,
    required TextSelection selection,
    required String key,
    int maxDigits = 15,
  }) {
    final rawDigits = extractRawDigits(currentText);

    final startOffset = selection.isValid
        ? selection.start.clamp(0, currentText.length)
        : currentText.length;
    final endOffset = selection.isValid
        ? selection.end.clamp(0, currentText.length)
        : currentText.length;

    final startDigitIndex = countDigitsBeforeOffset(currentText, startOffset);
    final endDigitIndex = countDigitsBeforeOffset(currentText, endOffset);

    String newRawDigits;
    int newDigitsLeft;

    if ((rawDigits.isEmpty || rawDigits == '0') && key != '000') {
      newRawDigits = key;
      newDigitsLeft = key.length;
    } else if (rawDigits == '0' && key == '000') {
      newRawDigits = '0';
      newDigitsLeft = 1;
    } else {
      final before = rawDigits.substring(0, startDigitIndex.clamp(0, rawDigits.length));
      final after = rawDigits.substring(endDigitIndex.clamp(0, rawDigits.length));
      newRawDigits = '$before$key$after';
      newDigitsLeft = startDigitIndex + key.length;
    }

    // Limit maximum digits to prevent overflow
    if (newRawDigits.length > maxDigits) {
      newRawDigits = newRawDigits.substring(0, maxDigits);
      newDigitsLeft = newDigitsLeft.clamp(0, maxDigits);
    }

    // Strip redundant leading zeroes
    if (newRawDigits.length > 1 && newRawDigits.startsWith('0')) {
      final trimmed = newRawDigits.replaceFirst(RegExp(r'^0+'), '');
      final removed = newRawDigits.length - trimmed.length;
      newRawDigits = trimmed.isEmpty ? '0' : trimmed;
      newDigitsLeft = (newDigitsLeft - removed).clamp(1, newRawDigits.length);
    }

    final formatted = CurrencyFormatter.format(newRawDigits);
    final newOffset = findOffsetForDigitCount(formatted, newDigitsLeft);

    return CurrencyInputResult(
      formattedText: formatted,
      rawDigits: newRawDigits,
      cursorOffset: newOffset,
    );
  }

  /// Deletes the digit before the cursor in [currentText] based on [selection]
  static CurrencyInputResult deleteKey({
    required String currentText,
    required TextSelection selection,
  }) {
    final rawDigits = extractRawDigits(currentText);
    if (rawDigits.isEmpty || rawDigits == '0') {
      return const CurrencyInputResult(
        formattedText: '0',
        rawDigits: '0',
        cursorOffset: 1,
      );
    }

    final startOffset = selection.isValid
        ? selection.start.clamp(0, currentText.length)
        : currentText.length;
    final endOffset = selection.isValid
        ? selection.end.clamp(0, currentText.length)
        : currentText.length;

    final startDigitIndex = countDigitsBeforeOffset(currentText, startOffset);
    final endDigitIndex = countDigitsBeforeOffset(currentText, endOffset);

    String newRawDigits;
    int newDigitsLeft;

    if (startDigitIndex != endDigitIndex) {
      // Range deletion
      final before = rawDigits.substring(0, startDigitIndex.clamp(0, rawDigits.length));
      final after = rawDigits.substring(endDigitIndex.clamp(0, rawDigits.length));
      newRawDigits = '$before$after';
      newDigitsLeft = startDigitIndex;
    } else if (startDigitIndex > 0) {
      // Single backspace
      final before = rawDigits.substring(0, (startDigitIndex - 1).clamp(0, rawDigits.length));
      final after = rawDigits.substring(startDigitIndex.clamp(0, rawDigits.length));
      newRawDigits = '$before$after';
      newDigitsLeft = startDigitIndex - 1;
    } else {
      // Cursor is at offset 0, nothing before it to delete
      return CurrencyInputResult(
        formattedText: CurrencyFormatter.format(rawDigits),
        rawDigits: rawDigits,
        cursorOffset: 0,
      );
    }

    if (newRawDigits.isEmpty) {
      newRawDigits = '0';
      newDigitsLeft = 1;
    }

    final formatted = CurrencyFormatter.format(newRawDigits);
    final newOffset = findOffsetForDigitCount(formatted, newDigitsLeft);

    return CurrencyInputResult(
      formattedText: formatted,
      rawDigits: newRawDigits,
      cursorOffset: newOffset,
    );
  }
}
