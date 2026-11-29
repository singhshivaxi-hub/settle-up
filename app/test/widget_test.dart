import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:settle_up/core/theme/app_theme.dart';
import 'package:settle_up/core/utils/money.dart';
import 'package:settle_up/core/widgets/common.dart';
import 'package:settle_up/data/models/models.dart';

void main() {
  group('MoneyFmt', () {
    test('formats minor units with currency symbol', () {
      expect(MoneyFmt.format(123450, 'INR'), '₹1,234.50');
      expect(MoneyFmt.format(-500, 'USD'), r'$5.00');
      expect(MoneyFmt.format(150, 'JPY'), '¥150');
    });

    test('parses user input into minor units', () {
      expect(MoneyFmt.parse('1,234.5', 'INR'), 123450);
      expect(MoneyFmt.parse('0.1', 'USD'), 10);
      expect(MoneyFmt.parse('150', 'JPY'), 150);
      expect(MoneyFmt.parse('abc', 'INR'), isNull);
      expect(MoneyFmt.parse('-3', 'INR'), isNull);
    });

    test('round-trips through input format', () {
      expect(MoneyFmt.toInput(123450, 'INR'), '1234.5');
      expect(MoneyFmt.toInput(100000, 'INR'), '1000');
    });
  });

  testWidgets('BalanceText shows owed / owe / settled wording', (tester) async {
    Widget wrap(Widget w) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: w));

    await tester.pumpWidget(wrap(const BalanceText(balances: [Money('INR', 5000)])));
    expect(find.text('you are owed'), findsOneWidget);

    await tester.pumpWidget(wrap(const BalanceText(balances: [Money('INR', -5000)], subject: 'Priya')));
    expect(find.text('you owe Priya'), findsOneWidget);

    await tester.pumpWidget(wrap(const BalanceText(balances: [])));
    expect(find.text('settled up'), findsOneWidget);
  });
}
