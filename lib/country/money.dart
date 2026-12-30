import 'package:intl/intl.dart';

import 'country_module.dart';

/// Lo que el país cambia al mostrar montos. Los valores nulos se toman de `C_Currency`.
class MoneyStyle {
  const MoneyStyle({
    this.screenSymbol,
    this.printSymbol,
    this.decimals,
    this.group = ',',
    this.decimal = '.',
    this.plainPrints = false,
    this.signFirst = false,
  });

  final String? screenSymbol;
  final String? printSymbol;

  /// Solo si el servidor no responde los decimales de la moneda.
  final int? decimals;
  final String group;
  final String decimal;

  /// El cierre de caja y el recibo de pago se imprimen sin separador de miles.
  final bool plainPrints;

  /// Signo antes del símbolo en los negativos: `-$1.500` en vez de `$-1.500`.
  final bool signFirst;
}

/// Único formateador de montos de la app y redondeo de los que se envían al servidor.
///
/// La moneda es la del país o, si [CountryModule.moneyFromPriceList], la de la lista de precios del
/// POS, que se lee al iniciar sesión.
class Money {
  Money({required this.style, this.isoCode, String? symbol, int? decimals})
    : decimals = decimals ?? style.decimals ?? 2,
      screenSymbol = style.screenSymbol ?? symbol ?? '\$',
      printSymbol = style.printSymbol ?? symbol ?? '\$';

  /// [isoCode], [symbol] y [decimals] son `ISO_Code`, `CurSymbol` y `StdPrecision`.
  factory Money.of({String? isoCode, String? symbol, int? decimals}) => Money(
    style: CountryModule.current.moneyStyle(isoCode),
    isoCode: isoCode,
    symbol: symbol,
    decimals: decimals,
  );

  static Money current = Money.of();

  /// Vuelve a la moneda por defecto del país.
  static void reset() => current = Money.of();

  final MoneyStyle style;
  final String? isoCode;
  final int decimals;
  final String screenSymbol;
  final String printSymbol;

  late final NumberFormat _format = NumberFormat(decimals > 0 ? '#,##0.${'0' * decimals}' : '#,##0', 'en_US');
  late final int _scale = _pow10(decimals);

  static int _pow10(int exponent) => exponent <= 0 ? 1 : 10 * _pow10(exponent - 1);

  /// Monto con separador de miles y sin símbolo.
  String amount(num? value) {
    final text = _format.format(value ?? 0);
    if (style.group == ',' && style.decimal == '.') return text;
    return text.replaceAllMapped(RegExp('[,.]'), (match) => match[0] == ',' ? style.group : style.decimal);
  }

  /// Monto en pantalla; acepta el texto de un campo editable.
  String screen(Object? value) =>
      _withSymbol(screenSymbol, value is num ? value : num.tryParse(value?.toString().replaceAll(',', '.') ?? ''));

  /// Monto en documentos impresos.
  String printed(num? value) => _withSymbol(printSymbol, value);

  String _withSymbol(String symbol, num? value) {
    final text = amount(value);
    return style.signFirst && text.startsWith('-') ? '-$symbol${text.substring(1)}' : '$symbol$text';
  }

  /// Cierre de caja y recibo de pago impresos (ver [MoneyStyle.plainPrints]).
  String printedPlain(num? value) => style.plainPrints ? '$printSymbol${fixed(value ?? 0)}' : printed(value);

  /// Texto para los campos editables: sin símbolo ni miles, y con punto decimal.
  String fixed(num value) => value.toStringAsFixed(decimals);

  /// Valor del servidor para un campo editable: tal como llega, salvo que la moneda no use
  /// decimales ("19000.0" no se podría editar).
  String editable(Object? value) {
    final number = decimals == 0 ? num.tryParse('$value') : null;
    return number == null ? value?.toString() ?? '' : fixed(number);
  }

  /// Redondeo half-up estable (evita 8.414999 => 8.41) a los decimales de la moneda.
  double round(num value) => ((value * _scale + (value >= 0 ? 1e-9 : -1e-9)).round()) / _scale;

  /// Monto en la unidad mínima de la moneda (centésimos en Panamá, pesos en Chile).
  int toUnits(num value) => (value * _scale + 1e-7).round();
  int toUnitsFloor(num value) => (value * _scale).floor();
  double fromUnits(int units) => units / _scale;
}
