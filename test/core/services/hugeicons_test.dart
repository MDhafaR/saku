import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';

void main() {
  test('Available HugeIcons constants test', () {
    expect(HugeIcons.strokeRoundedCheckmarkCircle02, isNotNull);
    expect(HugeIcons.strokeRoundedArrowUpRight01, isNotNull);
    expect(HugeIcons.strokeRoundedArrowDownLeft01, isNotNull);
    expect(HugeIcons.strokeRoundedSlidersHorizontal, isNotNull);
    expect(HugeIcons.strokeRoundedCreditCard, isNotNull);
    expect(HugeIcons.strokeRoundedHandCoins, isNotNull);
    expect(HugeIcons.strokeRoundedSettings01, isNotNull);
  });

  testWidgets('HugeIcon widget test', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HugeIcon(
            icon: HugeIcons.strokeRoundedRestaurant01,
            color: Colors.blue,
            size: 24,
          ),
        ),
      ),
    );

    expect(find.byType(HugeIcon), findsOneWidget);
  });
}
