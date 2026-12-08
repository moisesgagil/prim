import '../../../API/sii/sii_document.dart';
import '../../../API/sii/sii_session.dart';
import '../../../localization/app_locale.dart';
import '../../../shared/rut.dart';
import 'order_line_helper.dart';

/// Contenido del ticket POS chileno (boleta o comprobante provisorio), calculado a partir de la
/// orden normalizada de `fetchOrderById`/historial. No hace llamadas HTTP ni dibuja el PDF.
///
/// Reglas:
/// - El total de cada línea es `LineNetAmt` tal cual (con lista de precios con IVA incluido ya
///   trae el IVA y el descuento).
/// - Neto, IVA y exento salen de `C_InvoiceTax` de la factura de venta o, si aún no hay factura,
///   de `C_OrderTax`. Nunca se recalcula el IVA. Si no hay ninguno, solo se imprime el total.
class BoletaTicket {
  BoletaTicket._({
    required this.emitter,
    required this.sii,
    required this.documentNo,
    required this.customerName,
    required this.customerRut,
    required this.customerAddress,
    required this.customerPhone,
    required this.isGenericConsumer,
    required this.lines,
    required this.total,
    required this.taxes,
    required this.exemptTaxes,
    required this.taxSource,
  });

  factory BoletaTicket.fromOrder(Map order, {SiiEmitter? emitter, SiiDocument? sii}) {
    final bpartner = order['bpartner'] is Map ? order['bpartner'] as Map : const {};
    final rawRut = _text(bpartner['taxID']);
    final isGeneric = Rut.normalize(rawRut) == Rut.genericConsumer;

    final invoiceTaxes = _saleInvoiceTaxes(order);
    final orderTaxes = _taxRows(order['C_OrderTax']);
    final source = invoiceTaxes.isNotEmpty
        ? BoletaTaxSource.invoice
        : orderTaxes.isNotEmpty
        ? BoletaTaxSource.order
        : BoletaTaxSource.none;
    final taxes = source == BoletaTaxSource.invoice ? invoiceTaxes : orderTaxes;

    return BoletaTicket._(
      emitter: emitter,
      sii: sii,
      documentNo: _text(order['DocumentNo']) ?? '',
      customerName: _text(bpartner['name']),
      customerRut: rawRut == null ? null : Rut.format(rawRut) ?? rawRut,
      customerAddress: isGeneric ? null : _text(bpartner['location']),
      customerPhone: _text(bpartner['phone']),
      isGenericConsumer: isGeneric,
      lines: ((order['C_OrderLine'] as List?) ?? const []).whereType<Map>().map(BoletaTicketLine.fromOrderLine).toList(),
      total: (order['GrandTotal'] as num?) ?? 0,
      taxes: taxes.where((t) => !t.exempt).toList(),
      exemptTaxes: taxes.where((t) => t.exempt).toList(),
      taxSource: source,
    );
  }

  final SiiEmitter? emitter;
  final SiiDocument? sii;

  /// Número de la orden (el folio, cuando exista, viene en [sii]).
  final String documentNo;
  final String? customerName;

  /// RUT del cliente con puntos (`66.666.666-6`); si no es válido, tal como está.
  final String? customerRut;

  /// `null` para consumidor final (`66666666-6`).
  final String? customerAddress;
  final String? customerPhone;
  final bool isGenericConsumer;
  final List<BoletaTicketLine> lines;

  /// `GrandTotal` de la orden.
  final num total;

  /// Impuestos afectos (IVA), uno por tasa.
  final List<BoletaTaxLine> taxes;
  final List<BoletaTaxLine> exemptTaxes;
  final BoletaTaxSource taxSource;

  bool get hasTaxBreakdown => taxSource != BoletaTaxSource.none;

  /// Neto afecto: suma de `TaxBaseAmt` de los impuestos con IVA. `null` si no hay.
  num? get net => taxes.isEmpty ? null : taxes.fold<num>(0, (sum, t) => sum + t.base);

  /// Monto exento: suma de `TaxBaseAmt` de los impuestos exentos. `null` si no hay.
  num? get exempt => exemptTaxes.isEmpty ? null : exemptTaxes.fold<num>(0, (sum, t) => sum + t.base);

  /// Solo es boleta si el SII ya entregó folio y timbre; si no, es comprobante provisorio.
  bool get isProvisional => !(sii?.isStamped ?? false);

  /// Título fiscal. Siempre en español: es un documento tributario chileno. Solo caracteres
  /// Latin-1: la fuente estándar del PDF no dibuja, por ejemplo, la raya `–`.
  String get title {
    final document = sii;
    if (document == null || !document.isStamped) return _es(AppLocale.boletaProvisionalTitle);
    final key = document.dteCode == '41' ? AppLocale.boletaExemptTitle : AppLocale.boletaTitle;
    return _es(key).replaceAll('{folio}', document.folio!.trim());
  }

  static String _es(String key) => AppLocale.es[key] as String;

  /// Impuestos de la factura de venta: la que no es nota de crédito (`RelatedInvoice_ID`) ni
  /// está anulada o revertida.
  static List<BoletaTaxLine> _saleInvoiceTaxes(Map order) {
    for (final invoice in ((order['C_Invoice'] as List?) ?? const []).whereType<Map>()) {
      if (invoice['RelatedInvoice_ID'] != null) continue;
      final status = invoice['DocStatus'] is Map ? invoice['DocStatus']['id'] : invoice['DocStatus'];
      if (status == 'VO' || status == 'RE') continue;
      final rows = _taxRows(invoice['C_InvoiceTax']);
      if (rows.isNotEmpty) return rows;
    }
    return const [];
  }

  static List<BoletaTaxLine> _taxRows(dynamic rows) =>
      ((rows as List?) ?? const []).whereType<Map>().map(BoletaTaxLine.fromTaxRow).toList();
}

enum BoletaTaxSource {
  /// `C_InvoiceTax` de la factura de venta.
  invoice,

  /// `C_OrderTax` (la orden aún no tiene factura).
  order,

  /// La orden no trae impuestos (p. ej. guardada en caché antes de este cambio).
  none,
}

class BoletaTaxLine {
  const BoletaTaxLine({required this.rate, required this.base, required this.amount, required this.exempt, this.name});

  /// Fila de `C_InvoiceTax`/`C_OrderTax` con `C_Tax_ID` expandido (`Name`, `Rate`, `IsTaxExempt`).
  factory BoletaTaxLine.fromTaxRow(Map row) {
    final tax = row['C_Tax_ID'] is Map ? row['C_Tax_ID'] as Map : const {};
    final rate = (tax['Rate'] as num?) ?? 0;
    return BoletaTaxLine(
      name: _text(tax['Name'] ?? tax['identifier']),
      rate: rate,
      base: (row['TaxBaseAmt'] as num?) ?? 0,
      amount: (row['TaxAmt'] as num?) ?? 0,
      exempt: tax['IsTaxExempt'] == true || rate == 0,
    );
  }

  final String? name;
  final num rate;

  /// `TaxBaseAmt`: neto sin IVA.
  final num base;

  /// `TaxAmt`: IVA calculado por iDempiere.
  final num amount;
  final bool exempt;
}

class BoletaTicketLine {
  const BoletaTicketLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.total,
    this.listPrice,
    this.discount = 0,
    this.description,
  });

  factory BoletaTicketLine.fromOrderLine(Map line) {
    final name = orderLineDisplayName(line);
    final description = _text(line['Description']);
    return BoletaTicketLine(
      name: name,
      quantity: (line['QtyOrdered'] as num?) ?? 0,
      unitPrice: (line['PriceActual'] as num?) ?? 0,
      listPrice: line['PriceList'] as num?,
      discount: (line['Discount'] as num?) ?? 0,
      total: (line['LineNetAmt'] as num?) ?? 0,
      description: description == name ? null : description,
    );
  }

  final String name;
  final num quantity;

  /// `PriceActual`: precio unitario ya con descuento (e IVA, si la lista lo incluye).
  final num unitPrice;

  /// `PriceList`: precio de lista antes del descuento.
  final num? listPrice;

  /// `Discount` en %.
  final num discount;

  /// `LineNetAmt` tal cual.
  final num total;
  final String? description;

  bool get hasDiscount => discount > 0 && listPrice != null;
}

/// Número sin decimales si es entero; si no, hasta 3 decimales con coma (`1,5`).
String formatTicketNumber(num value) {
  if (value == value.roundToDouble()) return value.round().toString();
  var text = value.toStringAsFixed(3);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  return text.replaceAll('.', ',');
}

String? _text(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == '?' || text == 'null' ? null : text;
}
