// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appTitle => 'EasyCalc';

  @override
  String get tabCalc => 'Calculadora';

  @override
  String get tabUnitPrice => 'Preço unitário';

  @override
  String get tabPercent => 'Desconto';

  @override
  String get error => 'Erro';

  @override
  String get about => 'Sobre';

  @override
  String get menu => 'Menu';

  @override
  String get language => 'Idioma';

  @override
  String get systemDefault => 'Padrão do sistema';

  @override
  String get numberFormat => 'Formato numérico';

  @override
  String get decimalDot => 'Ponto: 1.5';

  @override
  String get decimalComma => 'Vírgula: 1,5';

  @override
  String get thousandsSeparator => 'Separador de milhar';

  @override
  String get priceCents => 'Centavos automáticos';

  @override
  String get close => 'Fechar';

  @override
  String version(String v) {
    return 'Versão $v';
  }

  @override
  String author(String name) {
    return 'Autor: $name';
  }

  @override
  String license(String name) {
    return 'Licença: $name';
  }

  @override
  String get appDescription =>
      'Calculadora, comparação de preço unitário e descontos.';

  @override
  String get history => 'Histórico';

  @override
  String get clearHistory => 'Limpar histórico';

  @override
  String get noHistory => 'Nenhum cálculo ainda';

  @override
  String get linkCopied => 'Link copiado';

  @override
  String get cleared => 'Limpo';

  @override
  String get undo => 'Desfazer';

  @override
  String get historyHint =>
      'Toque para editar a conta. Mantenha pressionado para inserir o resultado.';

  @override
  String get backspace => 'Apagar';

  @override
  String get price => 'Preço';

  @override
  String get quantity => 'Qtd.';

  @override
  String get unitPrice => 'Preço unitário';

  @override
  String get clearAll => 'Limpar tudo';

  @override
  String get removeRow => 'Remover item';

  @override
  String get bestPrice => 'Melhor preço';

  @override
  String vsBest(String pct, String letter) {
    return '+$pct% vs $letter';
  }

  @override
  String get calculated => 'Calculado';

  @override
  String get orWord => 'ou';

  @override
  String get discountTitle => 'Desconto';

  @override
  String get fillTwoHint => 'Preencha dois campos quaisquer.';

  @override
  String get discount => 'Percentual (%)';

  @override
  String get discountAmount => 'Valor';

  @override
  String get finalPrice => 'Preço final';
}
