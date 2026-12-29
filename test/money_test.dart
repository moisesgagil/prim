import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/country/country_module.dart';
import 'package:primware/country/money.dart';
import 'package:primware/country/panama/panama_module.dart';
import 'package:primware/shared/formater.dart';
import 'package:primware/views/Auth/auth_funtions.dart';
import 'package:primware/views/Auth/login_view.dart';
import 'package:primware/views/Home/invoice/invoice_funtions.dart';
import 'package:primware/views/Home/order/sale_math.dart';

import 'panama/apoyo.dart';
import 'panama/login_test.dart' show respuestasDeLogin;
import 'panama/venta_test.dart' show descuento, efectivo, linea, tarjeta, vender;

// Copia literal de las fórmulas anteriores a la etapa 2 (siempre 2 decimales e impuesto aparte).
double _r2(num v) {
  final x = v * 100.0;
  final adj = v >= 0 ? 1e-9 : -1e-9;
  return ((x + adj).round()) / 100.0;
}

double _totalAnterior(double subtotal, Map<int, List<double>> grupos, int idDescuento, double tasa, double base) {
  final copia = {for (final e in grupos.entries) e.key: [...e.value]};
  final grupo = copia.putIfAbsent(idDescuento, () => [0.0, tasa]);
  grupo[0] = _r2(grupo[0] - base);
  grupo[1] = tasa;
  final impuesto = _r2(copia.values.map((g) => _r2(g[0] * g[1] / 100)).fold(0.0, (a, b) => a + b));
  return _r2(subtotal - base + impuesto);
}

double _baseAnterior(double bruto, double tasa, double Function(double) efectivo) {
  if (bruto <= 0) return 0.0;
  final aproximado = (bruto / (1 + tasa / 100) * 100).floor();
  double mejor = 0.0, mejorEfectivo = 0.0;
  for (var c = aproximado - 10; c <= aproximado + 10; c++) {
    if (c < 0) continue;
    final candidato = _r2(c / 100);
    final e = efectivo(candidato);
    if (e <= bruto && e > mejorEfectivo) {
      mejor = candidato;
      mejorEfectivo = e;
    }
  }
  return mejor;
}

const clp = MoneyStyle(screenSymbol: '\$', printSymbol: '\$', group: '.', decimal: ',');

/// País que lee la moneda y el impuesto incluido de la lista de precios, como hará Chile.
class _PaisConLista extends PanamaModule {
  @override
  bool get moneyFromPriceList => true;
  @override
  MoneyStyle moneyStyle(String? isoCode) => const MoneyStyle();
}

void _usarPaisConLista() {
  final anterior = CountryModule.current;
  CountryModule.current = _PaisConLista();
  addTearDown(() => CountryModule.current = anterior);
}

Future<void> main() async {
  await prepararEntorno();
  usarCachesEnMemoria();
  setUp(Money.reset);
  tearDown(Money.reset);

  test('Panamá formatea y redondea igual que antes', () {
    final m = Money.current;
    final formato = NumberFormat('#,##0.00', 'en_US');
    final azar = Random(7);
    for (var i = 0; i < 20000; i++) {
      final v = (azar.nextDouble() - 0.2) * pow(10, azar.nextInt(7));
      expect(m.round(v), _r2(v));
      expect(m.amount(v), formato.format(v));
      expect(m.screen(v), '\$${formato.format(v)}');
      expect(m.printedPlain(v), 'B/.${v.toStringAsFixed(2)}');
    }
    expect(m.screen(1234.5), r'$1,234.50');
    expect(m.printed(1234.5), 'B/.1,234.50');
    expect(m.screen('12.5'), r'$12.50');
    expect(m.screen(null), r'$0.00');
    expect(m.fixed(0), '0.00');
  });

  test('sin impuesto incluido, totales y descuentos dan lo mismo que antes', () {
    final azar = Random(11);
    final math = SaleMath(money: Money.of(isoCode: 'PAB', decimals: 2), taxIncluded: false);
    for (var i = 0; i < 5000; i++) {
      final grupos = <int, List<double>>{
        for (final id in [10, 11, 12].take(1 + azar.nextInt(3)))
          id: [_r2(azar.nextDouble() * pow(10, azar.nextInt(5))), const [7.0, 0.0, 10.0][id - 10]],
      };
      final subtotal = _r2(grupos.values.fold(0.0, (s, g) => s + g[0]));
      final idDescuento = 10 + azar.nextInt(4);
      final tasa = const [7.0, 0.0, 10.0, 15.0][idDescuento - 10];
      final previa = _r2(azar.nextDouble() * subtotal * 0.2);
      final bruto = _r2(azar.nextDouble() * subtotal * 0.5);
      double antes(double b) => _totalAnterior(subtotal, grupos, idDescuento, tasa, b);
      double ahora(double b) => math.totalWithDiscount(
        subtotal: subtotal,
        discountBase: b,
        groups: grupos.map((id, g) => MapEntry(id, TaxGroup(g[0], g[1]))),
        discountTaxId: idDescuento,
        discountTaxRate: tasa,
      );
      expect(ahora(bruto), antes(bruto));
      expect(
        math.discountBaseFor(bruto, tasa, (b) => _r2(ahora(previa) - ahora(previa + b))),
        _baseAnterior(bruto, tasa, (b) => _r2(antes(previa) - antes(previa + b))),
      );
    }
  });

  test('pesos chilenos: sin decimales y con los separadores del país', () {
    final m = Money(style: clp, isoCode: 'CLP', symbol: r'Ch$', decimals: 0);
    expect(m.screen(72910), r'$72.910');
    expect(m.screen(1234567), r'$1.234.567');
    expect(m.screen(19000.0), r'$19.000');
    expect(m.printedPlain(-1500), r'$-1.500');
    expect(m.fixed(19000.4), '19000');
    expect(m.editable(19000.0), '19000');
    expect(m.editable(null), '');
    expect(Money.current.editable(12.5), '12.5');
    expect(m.round(4750.5), 4751);
    // Sin ajustes del país se usa CurSymbol.
    expect(Money(style: const MoneyStyle(), isoCode: 'CLP', symbol: r'Ch$', decimals: 0).screen(19000), r'Ch$19,000');
  });

  test('impuesto incluido: no se suma otra vez', () {
    final math = SaleMath(money: Money(style: clp, decimals: 0), taxIncluded: true);
    // Orden 80012 de GardenWorld: 15.966 + 3.034 = 19.000.
    expect(math.money.round(math.tax(19000, 19)), 3034);
    expect(math.total(19000, 3034), 19000);
    double total(double b) =>
        math.totalWithDiscount(subtotal: 19000, discountBase: b, groups: const {1: TaxGroup(19000, 19)}, discountTaxId: 1, discountTaxRate: 19);
    expect(total(1000), 18000);
    expect(math.discountBaseFor(1000, 19, (b) => total(0) - total(b)), 1000);
  });

  test('campos de monto: solo dígitos si la moneda no tiene decimales', () {
    String escribir(TextInputFormatter f, String texto) =>
        f.formatEditUpdate(const TextEditingValue(text: '1'), TextEditingValue(text: texto)).text;
    expect(escribir(NumericTextFormatterWithDecimal(), '12.34'), '12.34');
    expect(escribir(NumericTextFormatterWithDecimal(), '12.345'), '1');
    expect(escribir(amountInputFormatter(), '12,5'), '12,5');
    Money.current = Money(style: clp, decimals: 0);
    expect(escribir(NumericTextFormatterWithDecimal(), '12.3'), '1');
    expect(escribir(NumericTextFormatterWithDecimal(), '19000'), '19000');
    expect(escribir(amountInputFormatter(), '19.000'), '19000');
  });

  test('pago de facturas: montos en la unidad de la moneda', () {
    List<Map<String, dynamic>> repartir(double pago, double factura) => buildFifoAllocationLines(
      payments: [{'id': 1, 'amount': pago}],
      invoices: [{'id': 9, 'amountToPay': factura, 'outstandingDebt': factura}],
      organizationId: 11,
      bPartnerId: 7,
    );
    expect(repartir(10.35, 10.35).single['Amount'], 10.35);
    expect(calculateRemainingInvoicePayment(10.35, [0.05]), 10.3);
    Money.current = Money(style: clp, decimals: 0);
    expect(repartir(19000, 19000).single['Amount'], 19000);
    expect(calculateRemainingInvoicePayment(19000.4, [0]), 19000);
  });

  testWidgets('venta en pesos con impuesto incluido', (tester) async {
    _usarPaisConLista();
    Money.current = Money(style: clp, isoCode: 'CLP', decimals: 0);
    POS.savePriceList(101, {'IsTaxIncluded': true});
    addTearDown(() => POS.savePriceList(101, {}));
    final (montos, orden) = await vender(
      tester,
      {efectivo: '20000', tarjeta: '5000', descuento: '1000'},
      [linea(1, 'Café', 2, 10700, 10700, 10)],
    );

    // 21.400 con ITBMS 7% incluido (el servidor falso usa los impuestos de Panamá).
    expect(montos, [
      r'2 x $10.700 = $21.400 (7% incl.)',
      r'Vuelto: $4.600',
      r'$20.000',
      r'$1.400',
      r'$1.400',
      r'$21.400',
      r'-$1.000',
      r'$20.400',
    ]);
    expect((orden['order-line'] as List).map((l) => l['PriceActual']), [10700, 1000]);
    expect((orden['pos-payment'] as List).map((p) => p['PayAmt']), [15400, 5000]);
  });

  group('login', () {
    const url =
        'GET /api/v1/models/C_Currency?\$filter=C_Currency_ID eq 228&\$select=ISO_Code,CurSymbol,StdPrecision';

    Future<ServidorFalso> entrar(WidgetTester tester, String iso, Object? moneda) async {
      POS.cPosID = 100;
      usuarioController.text = 'ana';
      claveController.text = 'clave';
      final context = await contexto(tester);
      final servidor = ServidorFalso({
        ...respuestasDeLogin(),
        'GET M_PriceList': registros([
          {
            'id': 101,
            'C_Currency_ID': {'id': 228, 'identifier': iso},
            'IsTaxIncluded': iso == 'CLP',
            'PricePrecision': iso == 'CLP' ? 0 : 4,
            'M_PriceList_Version': [{'id': 104}],
          },
        ]),
        'GET C_Currency': moneda,
      });
      expect(await servidor.usar(() => usuarioAuth(context: context, forceNewToken: true)), true);
      return servidor;
    }

    testWidgets('lee la moneda y si el precio incluye impuesto', (tester) async {
      _usarPaisConLista();
      final servidor = await entrar(tester, 'CLP', registros([
        {'id': 228, 'ISO_Code': 'CLP', 'CurSymbol': r'Ch$', 'StdPrecision': 0},
      ]));
      expect(servidor.urls, contains(url));
      expect(Money.current.isoCode, 'CLP');
      expect(Money.current.decimals, 0);
      expect(POS.isTaxIncluded(null), true);
    });

    testWidgets('Panamá no consulta la moneda ni usa IsTaxIncluded, venga lo que venga', (tester) async {
      final servidor = await entrar(tester, 'CLP', registros([]));
      expect(servidor.urls.where((u) => u.contains('C_Currency')), isEmpty);
      expect(Money.current.printed(1234.5), 'B/.1,234.50');
      expect(Money.current.screen(1234.5), r'$1,234.50');
      expect(POS.isTaxIncluded(null), false);
    });

    testWidgets('si C_Currency falla se usan los decimales de la lista', (tester) async {
      _usarPaisConLista();
      await entrar(tester, 'CLP', http.Response('error', 500));
      expect(Money.current.decimals, 0);
    });
  });
}
