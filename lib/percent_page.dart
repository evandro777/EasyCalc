import 'package:flutter/material.dart';

import 'amber.dart';
import 'app_menu.dart';
import 'l10n/app_localizations.dart';
import 'logic.dart';
import 'number_format.dart';

class PercentPage extends StatelessWidget {
  const PercentPage({super.key, this.focusNode});

  final FocusNode? focusNode; // first field

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        children: [
          const PageBar(),
          Expanded(
            // Sits a little above the middle instead of leaving the page empty.
            child: Align(
              alignment: const Alignment(0, -0.35),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                children: [
                  SolverCard(
                    title: l.discountTitle,
                    labels: [
                      l.price,
                      l.discount,
                      l.discountAmount,
                      l.finalPrice,
                    ],
                    solve: solveDiscount,
                    money: 2,
                    prices: const {0, 2, 3},
                    anchor: 0,
                    focusNode: focusNode,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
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
    final saved = [for (final c in _c) c.text];
    final auto = {..._auto}, order = [..._order];
    for (final c in _c) {
      c.clear();
    }
    setState(() {
      _auto = {};
      _order.clear();
    });
    if (saved.every((t) => t.isEmpty)) return;
    showUndo(context, () {
      if (!mounted) return;
      for (var i = 0; i < saved.length; i++) {
        _c[i].text = saved[i];
      }
      setState(() {
        _auto = auto;
        _order
          ..clear()
          ..addAll(order);
      });
    });
  }

  Widget _field(int i) => widget.prices.contains(i)
      ? trimSeparator(_c[i], _textField(i))
      : _textField(i);

  Widget _textField(int i) {
    final l = AppLocalizations.of(context);
    final s = Theme.of(context).colorScheme;
    final computed = _auto.contains(i);
    final currency = i == widget.money ? currencySymbol(context) : null;
    return TextField(
      controller: _c[i],
      // The answer reads larger than the inputs.
      style: i == _c.length - 1
          ? Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontFeatures: tabularFigures)
          : null,
      focusNode: i == 0 ? widget.focusNode : null,
      onChanged: (_) => _changed(i),
      inputFormatters: [
        numberChars(signed: true),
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
                        triggerMode:
                            TooltipTriggerMode.tap, // touch has no hover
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

  Widget _word(String t) => Text(
    t,
    style: Theme.of(context).textTheme.headlineSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );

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
                TextButton(onPressed: _clear, child: Text(l.clearAll)),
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
                  padding: const EdgeInsets.fromLTRB(8, 15, 8, 0),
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
