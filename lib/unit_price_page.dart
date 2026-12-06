import 'package:flutter/material.dart';

import 'amber.dart';
import 'app_menu.dart';
import 'l10n/app_localizations.dart';
import 'logic.dart';
import 'number_format.dart';

class UnitPricePage extends StatefulWidget {
  const UnitPricePage({super.key, this.focusNode});

  final FocusNode? focusNode; // first price field

  @override
  State<UnitPricePage> createState() => _UnitPricePageState();
}

class _UnitPricePageState extends State<UnitPricePage> {
  final _rows = [
    for (var i = 0; i < 2; i++)
      (TextEditingController(), TextEditingController()),
  ];
  Seps? _seps;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final old = _seps, now = _seps = seps(context);
    if (old == null || old == now) return;
    for (final (p, q) in _rows) {
      p.text = convertSeps(p.text, old, now);
      q.text = convertSeps(q.text, old, now);
    }
  }

  @override
  void dispose() {
    for (final (p, q) in _rows) {
      p.dispose();
      q.dispose();
    }
    super.dispose();
  }

  String _letter(int i) => String.fromCharCode(65 + i % 26);

  // Typing in the last row appends a blank one, without moving the focus.
  void _onTyped(int i, String v) => setState(() {
    if (i == _rows.length - 1 && v.isNotEmpty) {
      _rows.add((TextEditingController(), TextEditingController()));
    }
  });

  void _clearAll() {
    final saved = [for (final (p, q) in _rows) (p.text, q.text)];
    setState(() {
      while (_rows.length > 2) {
        final (p, q) = _rows.removeLast();
        p.dispose();
        q.dispose();
      }
      for (final (p, q) in _rows) {
        p.clear();
        q.clear();
      }
    });
    if (saved.every((r) => r.$1.isEmpty && r.$2.isEmpty)) return;
    showUndo(context, () {
      if (!mounted) return;
      setState(() {
        while (_rows.length < saved.length) {
          _rows.add((TextEditingController(), TextEditingController()));
        }
        for (var i = 0; i < saved.length; i++) {
          _rows[i].$1.text = saved[i].$1;
          _rows[i].$2.text = saved[i].$2;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final res = unitPrices([
      for (final (p, q) in _rows)
        (
          parseNum(ungroup(context, p.text)),
          parseNum(ungroup(context, q.text)),
        ),
    ]);
    final bestIdx = res.best.isEmpty
        ? null
        : res.best.reduce((a, b) => a < b ? a : b);
    final bestUnit = bestIdx == null ? null : res.units[bestIdx];
    final currency = currencySymbol(context);
    const kb = TextInputType.numberWithOptions(decimal: true);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        children: [
          PageBar(
            leading: TextButton(onPressed: _clearAll, child: Text(l.clearAll)),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _rows.length; i++)
                    Card(
                      key: ObjectKey(_rows[i].$1),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: res.best.contains(i)
                            ? BorderSide(color: amberInk(s), width: 2)
                            : BorderSide.none,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: s.secondaryContainer,
                                  foregroundColor: s.onSecondaryContainer,
                                  child: Text(
                                    _letter(i),
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: trimSeparator(
                                    _rows[i].$1,
                                    TextField(
                                      controller: _rows[i].$1,
                                      focusNode: i == 0
                                          ? widget.focusNode
                                          : null,
                                      keyboardType: kb,
                                      inputFormatters: [
                                        numberChars(),
                                        priceFormatter(context, _rows[i].$1),
                                      ],
                                      onChanged: (v) => _onTyped(i, v),
                                      decoration: InputDecoration(
                                        labelText: l.price,
                                        prefixText: '$currency ',
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _rows[i].$2,
                                    keyboardType: kb,
                                    inputFormatters: [
                                      numberChars(),
                                      decimalFormatter(context),
                                    ],
                                    onChanged: (v) => _onTyped(i, v),
                                    decoration: InputDecoration(
                                      labelText: l.quantity,
                                    ),
                                  ),
                                ),
                                if (_rows.length > 2)
                                  IconButton(
                                    tooltip: l.removeRow,
                                    icon: const Icon(Icons.close),
                                    onPressed: () => setState(() {
                                      final (p, q) = _rows.removeAt(i);
                                      p.dispose();
                                      q.dispose();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                if (res.best.contains(i)) ...[
                                  Icon(
                                    Icons.star_rounded,
                                    size: 18,
                                    color: amberInk(s),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l.bestPrice,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: amberInk(s),
                                    ),
                                  ),
                                ] else if (res.units[i] != null &&
                                    bestUnit != null &&
                                    bestUnit > 0)
                                  Text(
                                    l.vsBest(
                                      fmt(
                                        context,
                                        (res.units[i]! / bestUnit - 1) * 100,
                                        digits: 1,
                                      ),
                                      _letter(bestIdx!),
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: s.onSurfaceVariant,
                                    ),
                                  ),
                                const Spacer(),
                                Text(
                                  l.unitPrice,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: s.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  res.units[i] == null
                                      ? '—'
                                      : fmt(context, res.units[i]!, digits: 4),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontFeatures: tabularFigures,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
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
