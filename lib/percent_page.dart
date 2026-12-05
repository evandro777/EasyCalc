import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'amber.dart';
import 'app_menu.dart';
import 'l10n/app_localizations.dart';
import 'logic.dart';

String fmt(BuildContext context, double v, {int digits = 8}) {
  final s = NumberFormat(
    '0.${'#' * digits}',
    Localizations.localeOf(context).toString(),
  ).format(v);
  return s == '-0' ? '0' : s; // a tiny negative like -2.8e-17 rounds to "-0"
}

/// Turns a typed or pasted '.' or ',' into the locale decimal separator.
TextInputFormatter decimalFormatter(BuildContext context) {
  final sep = fmt(context, 0.5)[1];
  // 1:1 character swap, so the cursor and selection stay valid.
  return TextInputFormatter.withFunction(
    (_, v) => v.copyWith(text: v.text.replaceAll(RegExp('[.,]'), sep)),
  );
}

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
    this.anchor,
    this.focusNode,
  });

  final FocusNode? focusNode; // for field 0

  final String title;
  final List<String> labels;

  /// Gets one value per field (two non-null) and returns them all, or null.
  final List<double>? Function(List<double?>) solve;
  final int? money; // field shown with the currency symbol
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
    final v = [for (final c in _c) parseNum(c.text)];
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
      _c[k].text = r == null ? '—' : fmt(context, r[k]);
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

  Widget _field(int i) {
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
      inputFormatters: [decimalFormatter(context)],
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
