import 'package:easycalc/calculator_page.dart';
import 'package:easycalc/l10n/app_localizations.dart';
import 'package:easycalc/main.dart';
import 'package:easycalc/percent_page.dart';
import 'package:easycalc/unit_price_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget page) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: page),
);

void main() {
  testWidgets('Ctrl+Tab and Ctrl+Shift+Tab cycle the tabs', (t) async {
    await t.pumpWidget(const EasyCalcApp());
    await t.pumpAndSettle();
    int tab() =>
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    Future<void> ctrlTab({bool shift = false}) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
    }

    bool calcFocused() => t
        .widget<EditableText>(
          find.byType(EditableText, skipOffstage: false).first,
        )
        .focusNode
        .hasFocus;
    expect(calcFocused(), isTrue);

    for (final expected in [1, 2, 0]) {
      await ctrlTab();
      expect(tab(), expected);
    }
    for (final expected in [2, 1, 0]) {
      await ctrlTab(shift: true);
      expect(tab(), expected);
    }
    // The hidden calculator must not keep the keyboard focus.
    await ctrlTab();
    expect(calcFocused(), isFalse);
  });

  testWidgets('Add item sits below the cards, stays in view, focuses new row', (
    t,
  ) async {
    t.view.physicalSize = const Size(400, 500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(const UnitPricePage()));
    final add = find.text('Add item');
    await t.ensureVisible(add);
    await t.pumpAndSettle();
    for (var n = 3; n <= 6; n++) {
      await t.tap(add); // fails if the button scrolled out of view
      await t.pumpAndSettle();
      final price = find.widgetWithText(TextField, 'Price').last;
      expect(
        t
            .widget<EditableText>(
              find.descendant(of: price, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
        reason: 'row $n',
      );
      expect(t.getRect(add).bottom, lessThanOrEqualTo(500));
      expect(t.getTopLeft(add).dy, greaterThan(t.getBottomLeft(price).dy));
    }
  });

  testWidgets('other tabs turn "," into the locale decimal separator', (
    t,
  ) async {
    for (final page in const [PercentPage(), UnitPricePage()]) {
      await t.pumpWidget(app(page));
      for (final i in [0, 1]) {
        await t.enterText(find.byType(TextField).at(i), '1,5');
        final field = t.widget<TextField>(find.byType(TextField).at(i));
        expect(field.controller!.text, '1.5');
      }
    }
  });

  group('Percentage cards', () {
    Finder field(int i) => find.byType(TextField).at(i);
    String text(WidgetTester t, int i) =>
        t.widget<TextField>(field(i)).controller!.text;

    // Discount card fields: 0 price, 1 percent, 2 amount, 3 final price.
    List<String> discount(WidgetTester t) => [
      for (var i = 0; i < 4; i++) text(t, i),
    ];

    testWidgets('any two discount fields compute the other two', (t) async {
      for (final (i, v, expected) in [
        (1, '10', ['100', '10', '10', '90']),
        (2, '15', ['100', '15', '15', '85']),
        (3, '80', ['100', '20', '20', '80']),
      ]) {
        await t.pumpWidget(app(PercentPage(key: UniqueKey())));
        await t.enterText(field(0), '100');
        await t.enterText(field(i), v);
        expect(discount(t), expected);
      }
    });

    testWidgets('a typed price stays; clearing drops results', (t) async {
      await t.pumpWidget(app(const PercentPage()));
      await t.enterText(field(0), '100');
      await t.enterText(field(1), '10');
      await t.enterText(field(2), '15'); // replaces the %, not the price
      expect(discount(t), ['100', '15', '15', '85']);
      await t.enterText(field(3), '60');
      expect(discount(t), ['100', '40', '40', '60']);
      await t.enterText(field(0), '200'); // keeps the final price
      expect(discount(t), ['200', '70', '140', '60']);
      await t.enterText(field(0), '');
      expect(discount(t), ['', '', '', '60']);
      await t.enterText(field(0), '80');
      expect(discount(t), ['80', '25', '20', '60']);
    });

    testWidgets('without a price, the discount and final give it', (t) async {
      await t.pumpWidget(app(const PercentPage()));
      await t.enterText(field(1), '20');
      await t.enterText(field(3), '80');
      expect(discount(t), ['100', '20', '20', '80']);
    });

    testWidgets('undefined result shows a dash', (t) async {
      await t.pumpWidget(app(const PercentPage()));
      await t.enterText(field(0), '0');
      await t.enterText(field(3), '5');
      expect(discount(t), ['0', '—', '—', '5']);
    });
  });

  group('Calculator editing', () {
    Future<void> press(WidgetTester t, String label) async {
      await t.tap(find.widgetWithText(FilledButton, label));
      await t.pump();
    }

    TextEditingController ctl(WidgetTester t) =>
        t.widget<TextField>(find.byType(TextField)).controller!;

    testWidgets('insert at the cursor, backspace, replace a selection', (
      t,
    ) async {
      await t.pumpWidget(app(const CalculatorPage()));
      await press(t, '1');
      await press(t, '2');
      ctl(t).selection = const TextSelection.collapsed(offset: 1);
      await press(t, '5');
      expect(ctl(t).text, '152');
      await t.tap(find.byIcon(Icons.backspace_outlined));
      await t.pump();
      expect(ctl(t).text, '12');
      ctl(t).selection = const TextSelection(baseOffset: 0, extentOffset: 2);
      await press(t, '9');
      expect(ctl(t).text, '9');
    });

    testWidgets('a tiny negative result shows 0, not -0', (t) async {
      await t.pumpWidget(app(const CalculatorPage()));
      for (final k in [
        '0',
        '.',
        '3',
        '−',
        '0',
        '.',
        '1',
        '−',
        '0',
        '.',
        '2',
        '=',
      ]) {
        await press(t, k);
      }
      expect(ctl(t).text, '0');
    });

    testWidgets('chained results keep full precision', (t) async {
      await t.pumpWidget(app(const CalculatorPage()));
      for (final k in ['1', '÷', '3', '=', '×', '3', '=']) {
        await press(t, k);
      }
      expect(ctl(t).text, '1');
    });
  });
}
