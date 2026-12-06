import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'about.dart';
import 'l10n/app_localizations.dart';

/// null = follow the system language.
final localeNotifier = ValueNotifier<Locale?>(null);
const _prefKey = 'locale';

/// dec: '.' or ',', null = follow the language. group: thousands separator on.
/// cents: price fields fill from the right (1 → 0.01, 12 → 0.12).
typedef NumberStyle = ({String? dec, bool group, bool cents});
final numberStyle = ValueNotifier<NumberStyle>((
  dec: null,
  group: false,
  cents: false,
));
const _decKey = 'decimalSep';
const _groupKey = 'grouping';
const _centsKey = 'priceCents';

Future<void> loadLocale() async {
  try {
    final p = await SharedPreferences.getInstance();
    final code = p.getString(_prefKey);
    if (code != null) localeNotifier.value = Locale(code);
    final dec = p.getString(_decKey);
    numberStyle.value = (
      dec: dec == '.' || dec == ',' ? dec : null,
      group: p.getBool(_groupKey) ?? false,
      cents: p.getBool(_centsKey) ?? false,
    );
  } catch (_) {
    // shortcut: a broken prefs store just means the defaults are used.
  }
}

Future<void> _setNumberStyle(NumberStyle style) async {
  numberStyle.value = style;
  try {
    final p = await SharedPreferences.getInstance();
    final dec = style.dec;
    dec == null ? await p.remove(_decKey) : await p.setString(_decKey, dec);
    await p.setBool(_groupKey, style.group);
    await p.setBool(_centsKey, style.cents);
  } catch (_) {
    // Not saved: the choice still applies until the app closes.
  }
}

Future<void> _setLocale(String? code) async {
  localeNotifier.value = code == null ? null : Locale(code);
  try {
    final p = await SharedPreferences.getInstance();
    code == null ? await p.remove(_prefKey) : await p.setString(_prefKey, code);
  } catch (_) {
    // Not saved: the choice still applies until the app closes.
  }
}

/// "Cleared" with an Undo action. Each page restores its own state in [undo].
void showUndo(BuildContext context, VoidCallback undo) {
  final l = AppLocalizations.of(context);
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.cleared),
        action: SnackBarAction(label: l.undo, onPressed: undo),
      ),
    );
}

/// The fixed top row of every page: an optional [leading] action on the left
/// and the [AppMenu] on the right, at the same height on every tab.
class PageBar extends StatelessWidget {
  const PageBar({super.key, this.leading});

  final Widget? leading;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Row(children: [?leading, const Spacer(), const AppMenu()]),
  );
}

/// The burger menu every page shows in its top row: language, number format
/// and About.
class AppMenu extends StatelessWidget {
  const AppMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final current = localeNotifier.value?.languageCode;
    return PopupMenuButton<String>(
      tooltip: l.menu,
      icon: const Icon(Icons.menu),
      onSelected: (v) {
        final style = numberStyle.value;
        switch (v) {
          case 'about':
            showAbout(context);
          case 'group':
            _setNumberStyle((
              dec: style.dec,
              group: !style.group,
              cents: style.cents,
            ));
          case 'cents':
            _setNumberStyle((
              dec: style.dec,
              group: style.group,
              cents: !style.cents,
            ));
          case 'dec:system' || 'dec:.' || 'dec:,':
            final dec = v.substring(4);
            _setNumberStyle((
              dec: dec == 'system' ? null : dec,
              group: style.group,
              cents: style.cents,
            ));
          default:
            _setLocale(v == 'system' ? null : v);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(enabled: false, child: Text(l.language)),
        CheckedPopupMenuItem(
          value: 'system',
          checked: current == null,
          child: Text(l.systemDefault),
        ),
        CheckedPopupMenuItem(
          value: 'en',
          checked: current == 'en',
          child: const Text('English'),
        ),
        CheckedPopupMenuItem(
          value: 'pt',
          checked: current == 'pt',
          child: const Text('Português'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(enabled: false, child: Text(l.numberFormat)),
        for (final (value, dec, label) in [
          ('dec:system', null, l.systemDefault),
          ('dec:.', '.', l.decimalDot),
          ('dec:,', ',', l.decimalComma),
        ])
          CheckedPopupMenuItem(
            value: value,
            checked: numberStyle.value.dec == dec,
            child: Text(label),
          ),
        CheckedPopupMenuItem(
          value: 'group',
          checked: numberStyle.value.group,
          child: Text(l.thousandsSeparator),
        ),
        CheckedPopupMenuItem(
          value: 'cents',
          checked: numberStyle.value.cents,
          child: Text(l.priceCents),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'about',
          child: Row(
            children: [
              const Icon(Icons.info_outline),
              const SizedBox(width: 12),
              Text(l.about),
            ],
          ),
        ),
      ],
    );
  }
}
