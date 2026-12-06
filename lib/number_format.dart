import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'app_menu.dart';

/// Rebuilds everything that formats numbers when the preference changes.
class NumberStyleScope extends InheritedNotifier<ValueNotifier<NumberStyle>> {
  NumberStyleScope({super.key, required super.child})
    : super(notifier: numberStyle);
}

/// Digits of equal width, so numbers line up and don't jitter while typing.
const tabularFigures = [FontFeature.tabularFigures()];

/// Number fields take digits and separators only ('-' too when [signed]);
/// `keyboardType` does not stop a desktop keyboard from typing "12a" or "1e3".
TextInputFormatter numberChars({bool signed = false}) =>
    signed ? _signedChars : _unsignedChars;

final _unsignedChars = FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'));
final _minusChars = FilteringTextInputFormatter.allow(RegExp(r'[\d.,-]'));
// A '-' anywhere but first makes the edit a no-op ("5-3" is no number).
final _signedChars = TextInputFormatter.withFunction((old, v) {
  final f = _minusChars.formatEditUpdate(old, v);
  return f.text.length < 2 || !f.text.substring(1).contains('-') ? f : old;
});

/// The decimal separator, and the thousands one (null = grouping off).
typedef Seps = ({String dec, String? group});

/// The locale that formats numbers, which can differ from the UI language
/// (Linux "Region" setting). Replaced in tests.
String? Function() numberLocale = () => Platform.isLinux
    ? localeFromEnv(Platform.environment)
    : PlatformDispatcher.instance.locale.toString();

/// POSIX precedence; "pt_BR.UTF-8@x" becomes "pt_BR".
String? localeFromEnv(Map<String, String> env) {
  for (final key in const ['LC_ALL', 'LC_NUMERIC', 'LANG']) {
    final value = env[key];
    if (value != null && value.isNotEmpty) {
      return value.split(RegExp('[.@]'))[0];
    }
  }
  return null;
}

/// The locale for separators and the currency symbol. Unknown locales ("C")
/// fall back to the UI language.
String _formatLocale(BuildContext context) =>
    Intl.verifiedLocale(
      numberLocale() ?? '', // null would mean intl's default, en_US
      NumberFormat.localeExists,
      onFailure: (_) => Localizations.localeOf(context).toString(),
    ) ??
    'en';

final _decByLocale = <String, String>{};

Seps seps(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<NumberStyleScope>();
  final style = numberStyle.value;
  // Only '.' and ',' can be typed and parsed.
  final dec =
      style.dec ??
      (_decByLocale[_formatLocale(context)] ??=
          NumberFormat('0.#', _formatLocale(context)).format(0.5).contains(',')
          ? ','
          : '.');
  return (dec: dec, group: style.group ? (dec == ',' ? '.' : ',') : null);
}

/// The currency symbol of the same locale that formats the numbers.
String currencySymbol(BuildContext context) =>
    NumberFormat.simpleCurrency(locale: _formatLocale(context)).currencySymbol;

/// [fixed] shows exactly 2 decimals (the price mask re-reads the digits).
String fmt(
  BuildContext context,
  double v, {
  int digits = 8,
  bool fixed = false,
}) {
  final (:dec, :group) = seps(context);
  final s =
      NumberFormat(
            '${group == null ? '0' : '#,##0'}.${fixed ? '00' : '#' * digits}',
            'en',
          )
          .format(v)
          .replaceAllMapped(RegExp('[.,]'), (m) => m[0] == '.' ? dec : group!);
  return s == '-0' ? '0' : s; // a tiny negative like -2.8e-17 rounds to "-0"
}

/// Drops thousands separators. Only computed results contain them, because
/// [editSeparators] removes them as soon as the user edits.
String ungroup(BuildContext context, String s) {
  final group = seps(context).group;
  return group == null ? s : s.replaceAll(group, '');
}

/// Rewrites text written with the [from] separators after the preference changes.
String convertSeps(String s, Seps from, Seps to) =>
    (from.group == null ? s : s.replaceAll(from.group!, '')).replaceAll(
      from.dec,
      to.dec,
    );

/// Applies a user edit: a typed '.' or ',' becomes the decimal separator, and
/// grouping is removed (from a pasted number too, if its groups are 3 digits).
TextEditingValue editSeparators(
  Seps seps,
  TextEditingValue old,
  TextEditingValue v,
) {
  if (old.text == v.text) return v;
  final (:dec, :group) = seps;
  final t = v.text, o = old.text;
  // The inserted range is t[start..end]; the rest was already there.
  final maxTail = v.selection.isValid ? t.length - v.selection.end : t.length;
  var tail = 0;
  while (tail < maxTail &&
      tail < o.length &&
      t[t.length - 1 - tail] == o[o.length - 1 - tail]) {
    tail++;
  }
  var start = 0;
  while (start < t.length - tail &&
      start < o.length - tail &&
      t[start] == o[start]) {
    start++;
  }
  final end = t.length - tail;
  final drop = <int>{};
  if (group != null) {
    final g = RegExp.escape(group);
    for (var i = 0; i < t.length; i++) {
      if (t[i] == group && (i < start || i >= end)) drop.add(i);
    }
    if (end - start > 1) {
      final grouped = RegExp('(?<=\\d)$g(?=\\d{3}(?!\\d))');
      for (final m in grouped.allMatches(t.substring(start, end))) {
        drop.add(start + m.start);
      }
    }
  }
  if (end - start > 1) {
    // A pasted "1,234.50" or "1.234,50": the last mark is the decimal one, so
    // the other kind inside that number is grouping.
    // The whole run counts, as it may begin in text that was already there.
    for (final m in RegExp(r'[\d.,]+').allMatches(t)) {
      if (m.end <= start || m.start >= end) continue;
      final run = m[0]!;
      final c = run.lastIndexOf(','), d = run.lastIndexOf('.');
      if (c < 0 || d < 0) continue;
      final other = c > d ? '.' : ',';
      for (var i = 0; i < run.length; i++) {
        if (run[i] == other) drop.add(m.start + i);
      }
    }
  }
  final out = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (drop.contains(i)) continue;
    out.write(t[i] == '.' || t[i] == ',' ? dec : t[i]);
  }
  int off(int x) => x < 0 ? x : x - drop.where((i) => i < x).length;
  return TextEditingValue(
    text: out.toString(),
    selection: v.selection.copyWith(
      baseOffset: off(v.selection.baseOffset),
      extentOffset: off(v.selection.extentOffset),
    ),
  );
}

TextInputFormatter decimalFormatter(BuildContext context) {
  final s = seps(context);
  return TextInputFormatter.withFunction((old, v) => editSeparators(s, old, v));
}

/// Keeps the digits and reads them as cents: "123" → "1,23", "5" → "0,05".
String maskCents(Seps seps, String text) {
  final digits = text
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp('^0+'), '');
  if (digits.isEmpty) return '';
  final p = digits.padLeft(3, '0');
  var int = p.substring(0, p.length - 2);
  final g = seps.group;
  if (g != null) {
    int = int.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => g);
  }
  return '$int${seps.dec}${p.substring(p.length - 2)}';
}

/// Fields (keyed by their controller) where a typed separator turned the mask
/// off, until the field is emptied or typed over.
final _free = Expando<bool>();

int _separators(String s) => RegExp('[.,]').allMatches(s).length;

/// [decimalFormatter], or the cents mask when that option is on. Typing a
/// separator in a masked [field] moves the decimal point there and the field
/// then behaves as if the mask were off.
TextInputFormatter priceFormatter(BuildContext context, Object field) {
  final s = seps(context);
  if (!numberStyle.value.cents) return decimalFormatter(context);
  return TextInputFormatter.withFunction((old, v) {
    final replaced =
        old.text.isNotEmpty &&
        old.selection.start == 0 &&
        old.selection.end == old.text.length;
    if (v.text.isEmpty || replaced) _free[field] = false;
    if (_free[field] ?? false) return editSeparators(s, old, v);
    if (_separators(v.text) > _separators(old.text)) {
      _free[field] = true;
      if (old.text.isEmpty || replaced) return editSeparators(s, old, v);
      var int = old.text.replaceAll(RegExp(r'\D'), '');
      int = int.replaceFirst(RegExp('^0+'), '');
      final t = '${int.isEmpty ? '0' : int}${s.dec}';
      return TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: t.length),
      );
    }
    final t = maskCents(s, v.text);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  });
}

/// Drops a dangling "10," from [c] when the focus leaves [child].
Widget trimSeparator(TextEditingController c, Widget child) => Focus(
  canRequestFocus: false,
  skipTraversal: true,
  onFocusChange: (focused) {
    if (!focused) c.text = c.text.replaceFirst(RegExp(r'[.,]$'), '');
  },
  child: child,
);
