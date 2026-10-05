import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saku/core/utils/currency_input_helper.dart';

void main() {
  group('CurrencyInputHelper Tests', () {
    test('1. Inserting number at start (before first digit)', () {
      // Current: "815.000", cursor at offset 0 (|815.000)
      final result = CurrencyInputHelper.insertKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 0),
        key: '1',
      );

      // Should become "1.815.000" with cursor right after '1' (offset 1: 1|.815.000)
      expect(result.rawDigits, equals('1815000'));
      expect(result.formattedText, equals('1.815.000'));
      expect(result.cursorOffset, equals(1));
    });

    test('2. Inserting number in middle (e.g. before digit 5 in 815.000)', () {
      // Current: "815.000", user taps between '1' and '5' (offset 2: 81|5.000)
      final result = CurrencyInputHelper.insertKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 2),
        key: '1',
      );

      // Should insert '1' after '81' -> "8115000" -> "8.115.000"
      // New cursor should be right after the inserted '1' (after "8.11", offset 4: 8.11|5.000)
      expect(result.rawDigits, equals('8115000'));
      expect(result.formattedText, equals('8.115.000'));
      expect(result.cursorOffset, equals(4));
    });

    test('3. Inserting number at the end of string', () {
      // Current: "815.000", cursor at offset 7 (815.000|)
      final result = CurrencyInputHelper.insertKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 7),
        key: '5',
      );

      // Should become "8.150.005" with cursor at end (offset 9: 8.150.005|)
      expect(result.rawDigits, equals('8150005'));
      expect(result.formattedText, equals('8.150.005'));
      expect(result.cursorOffset, equals(9));
    });

    test('4. Inserting "000" in middle of amount', () {
      // Current: "815.000", cursor at offset 2 (81|5.000)
      final result = CurrencyInputHelper.insertKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 2),
        key: '000',
      );

      // "81" + "000" + "5000" -> "810005000" -> "810.005.000"
      // 5 digits to the left ("81000") -> offset after '810.00' = 6
      expect(result.rawDigits, equals('810005000'));
      expect(result.formattedText, equals('810.005.000'));
      expect(result.cursorOffset, equals(6));
    });

    test('5. Deleting single character before cursor in middle', () {
      // Current: "815.000", cursor after '1' (offset 2: 81|5.000)
      final result = CurrencyInputHelper.deleteKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 2),
      );

      // Deletes '1' -> raw "85000" -> formatted "85.000"
      // Cursor after '8' (offset 1: 8|5.000)
      expect(result.rawDigits, equals('85000'));
      expect(result.formattedText, equals('85.000'));
      expect(result.cursorOffset, equals(1));
    });

    test('6. Deleting across a dot separator', () {
      // Current: "815.000", cursor right after '.' (offset 4: 815.|000)
      // Digits before offset 4 is 3 ('8', '1', '5')
      final result = CurrencyInputHelper.deleteKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 4),
      );

      // Deletes the 3rd digit ('5') -> raw "81000" -> formatted "81.000"
      // 2 digits to the left ('8', '1') -> offset 2 (81|.000)
      expect(result.rawDigits, equals('81000'));
      expect(result.formattedText, equals('81.000'));
      expect(result.cursorOffset, equals(2));
    });

    test('7. Deleting at start of text does nothing', () {
      final result = CurrencyInputHelper.deleteKey(
        currentText: '815.000',
        selection: const TextSelection.collapsed(offset: 0),
      );

      expect(result.rawDigits, equals('815000'));
      expect(result.formattedText, equals('815.000'));
      expect(result.cursorOffset, equals(0));
    });

    test('8. Inserting when text is initially "0"', () {
      final result = CurrencyInputHelper.insertKey(
        currentText: '0',
        selection: const TextSelection.collapsed(offset: 1),
        key: '5',
      );

      expect(result.rawDigits, equals('5'));
      expect(result.formattedText, equals('5'));
      expect(result.cursorOffset, equals(1));
    });

    test('9. Range selection replacement', () {
      // Current: "815.000", selecting "15" (start: 1, end: 3 -> 8[15].000)
      final result = CurrencyInputHelper.insertKey(
        currentText: '815.000',
        selection: const TextSelection(baseOffset: 1, extentOffset: 3),
        key: '99',
      );

      // "8" + "99" + "000" -> "899000" -> "899.000"
      // Digits to left: 1 + 2 = 3 ("899") -> offset 3 (899|.000)
      expect(result.rawDigits, equals('899000'));
      expect(result.formattedText, equals('899.000'));
      expect(result.cursorOffset, equals(3));
    });
  });
}
