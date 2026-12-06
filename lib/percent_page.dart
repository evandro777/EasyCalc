import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'amber.dart';
import 'app_menu.dart';
import 'l10n/app_localizations.dart';
import 'logic.dart';

/// Rebuilds everything that formats numbers when the preference changes.
class NumberStyleScope extends InheritedNotifier<ValueNotifier<NumberStyle>> {
  NumberStyleScope({super.key, required super.child})
    : super(notifier: numberStyle);
}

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

Seps seps(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<NumberStyleScope>();
  final style = numberStyle.value;
  var dec = style.dec;
  if (dec == null) {
    // Unknown locales ("C") fall back to the UI language.
    final locale = Intl.verifiedLocale(
      numberLocale() ?? '', // null would mean intl's default, en_US
      NumberFormat.localeExists,
      onFailure: (_) => Localizations.localeOf(context).toString(),
    );
    // Only '.' and ',' can be typed and parsed.
    dec = NumberFormat('0.#', locale).format(0.5).contains(',') ? ',' : '.';
  }
  return (dec: dec, group: style.group ? (dec == ',' ? '.' : ',') : null);
}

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

class PercentPage extends StatelessWidget {
  const PercentPage({super.key, this.focusNode});

  final FocusNode? focusNode; // first field

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Align(alignment: Alignment.centerRight, child: AppMenu()),
        SolverCard(
          title: l.discountTitle,
          labels: [l.price, l.discount, l.discountAmount, l.finalPrice],
          solve: solveDiscount,
          money: 2,
          prices: const {0, 2, 3},
          anchor: 0,
          focusNode: focusNode,
        ),
      ],
    );
  }
}

/// Linked fields: fill any two and the others are computed.
class SolverCard extends StatefulWidget {
  const SolverCard({
    super.key,
    required this.title,
    required this.labels,
    required this.solve,
    this.money,
    this.prices = const {},
    this.anchor,
    this.focusNode,
  });

  final FocusNode? focusNode; // for field 0

  final String title;
  final List<String> labels;

  /// Gets one value per field (two non-null) and returns them all, or null.
  final List<double>? Function(List<double?>) solve;
  final int? money; // field shown with the currency symbol
  final Set<int> prices; // fields that take the cents mask
  final int? anchor; // once typed, never recomputed

  @override
  State<SolverCard> createState() => _SolverCardState();
}

class _SolverCardState extends State<SolverCard> {
  late final _c = List.generate(
    widget.labels.length,
    (_) => TextEditingController(),
  );
  final _order = <int>[]; // user-edited fields, most recent last
  var _auto = <int>{}; // fields currently holding a computed value
  Seps? _seps;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final old = _seps, now = _seps = seps(context);
    if (old == null || old == now) return;
    for (final c in _c) {
      c.text = convertSeps(c.text, old, now);
    }
  }

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed(int i) {
    _order
      ..remove(i)
      ..add(i);
    _auto.remove(i);
    final v = [for (final c in _c) parseNum(ungroup(context, c.text))];
    // Inputs: the two latest edited fields holding a number; a typed anchor stays.
    final latest = _order.reversed.where((k) => v[k] != null).toList();
    if (latest.remove(widget.anchor)) latest.insert(0, widget.anchor!);
    final inputs = latest.take(2).toSet();
    if (inputs.length < 2) {
      for (final k in _auto) {
        _c[k].clear(); // an input was cleared: drop stale results
      }
      _order.removeWhere(_auto.contains);
      setState(() => _auto = {});
      return;
    }
    final targets = {
      for (var k = 0; k < _c.length; k++)
        if (!inputs.contains(k)) k,
    };
    final r = widget.solve([
      for (var k = 0; k < _c.length; k++) inputs.contains(k) ? v[k] : null,
    ]);
    for (final k in targets) {
      _c[k].text = r == null
          ? '—'
          : fmt(
              context,
              r[k],
              fixed: numberStyle.value.cents && widget.prices.contains(k),
            );
    }
    _order.removeWhere(targets.contains);
    setState(() => _auto = targets);
  }

  void _clear() {
    for (final c in _c) {
      c.clear();
    }
    setState(() {
      _auto = {};
      _order.clear();
    });
  }

  Widget _field(int i) => widget.prices.contains(i)
      ? trimSeparator(_c[i], _textField(i))
      : _textField(i);

  Widget _textField(int i) {
    final l = AppLocalizations.of(context);
    final s = Theme.of(context).colorScheme;
    final computed = _auto.contains(i);
    final currency = i == widget.money
        ? NumberFormat.simpleCurrency(
            locale: Localizations.localeOf(context).toString(),
          ).currencySymbol
        : null;
    return TextField(
      controller: _c[i],
      focusNode: i == 0 ? widget.focusNode : null,
      onChanged: (_) => _changed(i),
      inputFormatters: [
        widget.prices.contains(i)
            ? priceFormatter(context, _c[i])
            : decimalFormatter(context),
      ],
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(
        labelText: widget.labels[i],
        filled: computed,
        fillColor: s.tertiaryContainer.withValues(alpha: 0.6),
        // Not prefixIcon: its width is taken from the floating label too.
        prefix: computed || currency != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (computed)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Tooltip(
                        message: l.calculated,
                        child: Icon(
                          Icons.drag_handle,
                          size: 18,
                          color: amberInk(s),
                        ),
                      ),
                    ),
                  if (currency != null) Text('$currency '),
                ],
              )
            : null,
      ),
    );
  }

  Widget _word(String t) =>
      Text(t, style: Theme.of(context).textTheme.titleMedium);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l.clear,
                  icon: const Icon(Icons.backspace_outlined),
                  onPressed: _clear,
                ),
              ],
            ),
            Text(
              l.fillTwoHint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top padding matches the group's, so price and % line up.
                Expanded(
                  flex: 2, // the group needs more room: labels, R$ and decimals
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: _field(0),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 23, 8, 0),
                  child: _word('−'),
                ),
                // The two ways to state the same discount.
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(1),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            l.orWord,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted),
                          ),
                        ),
                        _field(2),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _word('='),
                const SizedBox(width: 8),
                Expanded(child: _field(3)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
