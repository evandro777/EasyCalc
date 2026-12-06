// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'EasyCalc';

  @override
  String get tabCalc => 'Calculator';

  @override
  String get tabUnitPrice => 'Unit price';

  @override
  String get tabPercent => 'Discount';

  @override
  String get error => 'Error';

  @override
  String get about => 'About';

  @override
  String get menu => 'Menu';

  @override
  String get language => 'Language';

  @override
  String get systemDefault => 'System default';

  @override
  String get numberFormat => 'Number format';

  @override
  String get decimalDot => 'Dot: 1.5';

  @override
  String get decimalComma => 'Comma: 1,5';

  @override
  String get thousandsSeparator => 'Thousands separator';

  @override
  String get priceCents => 'Auto decimals for prices';

  @override
  String get close => 'Close';

  @override
  String version(String v) {
    return 'Version $v';
  }

  @override
  String author(String name) {
    return 'Author: $name';
  }

  @override
  String license(String name) {
    return 'License: $name';
  }

  @override
  String get appDescription =>
      'Calculator, unit price comparison and discounts.';

  @override
  String get history => 'History';

  @override
  String get clearHistory => 'Clear history';

  @override
  String get noHistory => 'No calculations yet';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get cleared => 'Cleared';

  @override
  String get undo => 'Undo';

  @override
  String get historyHint =>
      'Tap to edit the expression. Long-press to insert the result.';

  @override
  String get backspace => 'Delete';

  @override
  String get price => 'Price';

  @override
  String get quantity => 'Quantity';

  @override
  String get unitPrice => 'Unit price';

  @override
  String get clearAll => 'Clear all';

  @override
  String get removeRow => 'Remove item';

  @override
  String get bestPrice => 'Best price';

  @override
  String vsBest(String pct, String letter) {
    return '+$pct% vs $letter';
  }

  @override
  String get calculated => 'Calculated';

  @override
  String get orWord => 'or';

  @override
  String get discountTitle => 'Discount';

  @override
  String get fillTwoHint => 'Fill in any two fields.';

  @override
  String get discount => 'Percent (%)';

  @override
  String get discountAmount => 'Amount';

  @override
  String get finalPrice => 'Final price';
}
