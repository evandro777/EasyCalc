import 'package:easycalc/app_menu.dart';
import 'package:easycalc/calculator_page.dart';
import 'package:easycalc/l10n/app_localizations.dart';
import 'package:easycalc/main.dart';
import 'package:easycalc/percent_page.dart';
import 'package:easycalc/unit_price_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Widget page) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: page),
);

void main() {
  // Don't depend on the host's region; the app locale decides.
  numberLocale = () => null;

  test('the number locale follows POSIX precedence', () {
    expect(
      localeFromEnv({'LANG': 'en_US.UTF-8', 'LC_NUMERIC': 'pt_BR.UTF-8'}),
      'pt_BR',
    );
    expect(localeFromEnv({'LC_ALL': '', 'LANG': 'de_DE@euro'}), 'de_DE');
    expect(localeFromEnv({}), isNull);
  });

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
    // Each tab focuses its first field; the hidden calculator loses focus.
    bool firstFocused(Type page) => t
        .widget<EditableText>(
          find
              .descendant(
                of: find.byType(page),
                matching: find.byType(EditableText),
              )
              .first,
        )
        .focusNode
        .hasFocus;
    await ctrlTab();
    expect(calcFocused(), isFalse);
    expect(firstFocused(UnitPricePage), isTrue);
    await ctrlTab();
    expect(firstFocused(PercentPage), isTrue);
    await t.tap(find.byType(NavigationDestination).first);
    await t.pumpAndSettle();
    expect(calcFocused(), isTrue);
  });

  testWidgets('typing in the last row appends one and keeps focus', (t) async {
    await t.pumpWidget(app(const UnitPricePage()));
    final price = find.widgetWithText(TextField, 'Price');
    await t.enterText(price.at(1), '5');
    await t.pump();
    expect(price, findsNWidgets(3));
    final typed = find.descendant(
      of: price.at(1),
      matching: find.byType(EditableText),
    );
    expect(t.widget<EditableText>(typed).focusNode.hasFocus, isTrue);
    await t.enterText(price.at(1), '55');
    await t.pump();
    expect(price, findsNWidgets(3));
    await t.tap(find.text('Clear all'));
    await t.pump();
    expect(price, findsNWidgets(2));
  });

  testWidgets('Add item sits above the cards and focuses the new row', (
    t,
  ) async {
    t.view.physicalSize = const Size(400, 500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(const UnitPricePage()));
    final add = find.text('Add item');
    expect(
      t.getBottomLeft(add).dy,
      lessThan(t.getTopLeft(find.widgetWithText(TextField, 'Price').first).dy),
    );
    for (var n = 3; n <= 10; n++) {
      // The header scrolls away with the list; bring it back to tap again.
      await t.scrollUntilVisible(
        add,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(add);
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
      expect(t.getRect(price).bottom, lessThanOrEqualTo(500));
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

  group('Number format', () {
    tearDown(() => numberStyle.value = (dec: null, group: false, cents: false));

    TextEditingController ctl(WidgetTester t, [int i = 0]) =>
        t.widget<TextField>(find.byType(TextField).at(i)).controller!;

    testWidgets('grouped results keep their value when reused', (t) async {
      numberStyle.value = (dec: ',', group: true, cents: false);
      await t.pumpWidget(app(const CalculatorPage()));
      Future<void> press(String keys) async {
        for (final k in keys.split('')) {
          await t.tap(find.widgetWithText(FilledButton, k));
          await t.pump();
        }
      }

      await press('1234,5×2=');
      expect(ctl(t).text, '2.469');
      await press('+1');
      expect(ctl(t).text, '2469+1');
      await press('=');
      expect(ctl(t).text, '2.470');

      // A typed dot is a decimal mark, not a thousands separator.
      await t.enterText(find.byType(TextField), '1.5');
      expect(ctl(t).text, '1,5');
    });

    testWidgets('the menu changes and saves the preference', (t) async {
      SharedPreferences.setMockInitialValues({
        'decimalSep': ',',
        'grouping': true,
      });
      await loadLocale();
      expect(numberStyle.value, (dec: ',', group: true, cents: false));
      await t.pumpWidget(app(const CalculatorPage()));
      Future<void> pick(String label) async {
        await t.tap(find.byIcon(Icons.menu));
        await t.pumpAndSettle();
        // The row, not its text: the text itself ignores pointers.
        await t.tap(find.widgetWithText(CheckedPopupMenuItem<String>, label));
        await t.pumpAndSettle();
      }

      await pick('Thousands separator');
      await pick('Dot: 1.5');
      final p = await SharedPreferences.getInstance();
      expect(p.getString('decimalSep'), '.');
      expect(p.getBool('grouping'), isFalse);
      expect(numberStyle.value, (dec: '.', group: false, cents: false));
    });

    testWidgets('price fields fill from the cents when enabled', (t) async {
      numberStyle.value = (dec: ',', group: true, cents: true);
      await t.pumpWidget(app(const UnitPricePage()));
      Future<void> type(int i, String s) async {
        await t.enterText(find.byType(TextField).at(i), s);
      }

      await type(0, '1');
      expect(ctl(t).text, '0,01');
      await type(0, '0,012');
      expect(ctl(t).text, '0,12');
      await type(0, '0,121');
      expect(ctl(t).text, '1,21');
      await type(0, '1234567');
      expect(ctl(t).text, '12.345,67');
      await type(0, '');
      expect(ctl(t).text, '');
      // A typed separator moves the decimal point and ends the mask.
      await type(0, '1');
      await type(0, '0,01,');
      expect(ctl(t).text, '1,');
      await type(0, '1,2');
      expect(ctl(t).text, '1,2');
      await type(0, '1,23');
      await type(0, '1,234');
      expect(ctl(t).text, '1,234');
      await type(0, '');
      await type(0, '5');
      expect(ctl(t).text, '0,05');
      await type(0, '110');
      await type(0, '1,10,');
      expect(ctl(t).text, '110,');
      await type(0, '110,321');
      expect(ctl(t).text, '110,321');
      await type(0, '');
      // Leaving the field drops a dangling separator.
      await t.tap(find.byType(TextField).at(0));
      await type(0, '10');
      await type(0, '0,10,');
      expect(ctl(t).text, '10,');
      await t.tap(find.byType(TextField).at(1));
      await t.pump();
      expect(ctl(t).text, '10');
      await type(0, '');
      // Quantity is not a price.
      await type(1, '12');
      expect(ctl(t, 1).text, '12');
    });

    testWidgets('solved fields are grouped and still parse', (t) async {
      numberStyle.value = (dec: ',', group: true, cents: false);
      await t.pumpWidget(app(const PercentPage()));
      await t.enterText(find.byType(TextField).at(0), '2000');
      await t.enterText(find.byType(TextField).at(1), '10');
      expect(ctl(t, 3).text, '1.800');
      await t.enterText(find.byType(TextField).at(3), '1.500');
      expect(ctl(t, 3).text, '1500');
      expect(ctl(t, 2).text, '500');
    });

    testWidgets('changing the preference converts typed text', (t) async {
      await t.pumpWidget(const EasyCalcApp());
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '1234.5');
      numberStyle.value = (dec: ',', group: true, cents: false);
      await t.pumpAndSettle();
      expect(ctl(t).text, '1234,5');
      expect(find.text('= 1.234,5'), findsOneWidget);
    });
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

    testWidgets('inline history: tap restores, long-press reuses', (t) async {
      await t.pumpWidget(app(const CalculatorPage()));
      for (final k in ['1', '2', '×', '3', '=']) {
        await press(t, k);
      }
      await t.tap(find.text('12×3 = 36'));
      await t.pump();
      expect(ctl(t).text, '12×3');
      await press(t, 'C');
      await t.longPress(find.text('12×3 = 36'));
      await t.pump();
      expect(ctl(t).text, '36');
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
