import 'package:primware/localization/app_locale.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter/services.dart';
import '../../../shared/format_date.dart';
import '../../../shared/document_number_barcode.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import '../../../API/pos.api.dart';
import 'order_line_helper.dart';
import '../../../API/sii/sii_document.dart';
import '../../../API/sii/sii_session.dart';
import '../../../API/token.api.dart';
import '../../../shared/clp.dart';
import '../../../shared/rut.dart';
import 'boleta_ticket.dart';

bool _hasHeaderValue(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isNotEmpty && text != '?';
}

class GiftInvoiceLabels {
  const GiftInvoiceLabels({
    required this.title,
    required this.orderNumber,
    required this.date,
    required this.servedBy,
    required this.identification,
    required this.customer,
    required this.address,
    required this.phone,
    required this.product,
    required this.quantity,
  });

  final String title;
  final String orderNumber;
  final String date;
  final String servedBy;
  final String identification;
  final String customer;
  final String address;
  final String phone;
  final String product;
  final String quantity;
}

Future<Uint8List> generateGiftOrderTicket(Map<String, dynamic> order, {required GiftInvoiceLabels labels}) =>
    _generateGiftInvoice(order, labels: labels, isPOS: false);

Future<Uint8List> generateGiftPOSTicket(Map<String, dynamic> order, {required GiftInvoiceLabels labels}) =>
    _generateGiftInvoice(order, labels: labels, isPOS: true);

Future<Uint8List> _generateGiftInvoice(Map<String, dynamic> order, {required GiftInvoiceLabels labels, required bool isPOS}) async {
  final pdf = pw.Document();
  final lines = (order['C_OrderLine'] as List?) ?? const [];
  String str(dynamic value) => value?.toString() ?? '';
  final docNo = str(order['DocumentNo']);
  final date = formatIdempiereDateUI(str(order['DateOrdered']));
  final servedBy = str(order['SalesRep_ID']?['name']);
  final taxID = str(order['bpartner']?['taxID']);
  final phone = str(order['bpartner']?['phone']);
  final customerName = str(order['bpartner']?['name']);
  final customerLocation = str(order['bpartner']?['location']);
  final baseTextStyle = pw.TextStyle(fontSize: isPOS ? 8 : 10);

  List<pw.Widget> merchantHeader() => [
    if (POSPrinter.logo != null)
      pw.Center(
        child: pw.Image(pw.MemoryImage(POSPrinter.logo!), width: isPOS ? 60 : 100, height: isPOS ? 60 : 100, fit: pw.BoxFit.contain),
      ),
    if (_hasHeaderValue(POSPrinter.headerName)) pw.Text(POSPrinter.headerName!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.headerAddress)) pw.Text(POSPrinter.headerAddress!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.headerTaxID)) pw.Text('RUC: ${POSPrinter.headerTaxID}', textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.headerPhone)) pw.Text('${labels.phone}: ${POSPrinter.headerPhone}', textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.headerEmail)) pw.Text(POSPrinter.headerEmail!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.header1)) pw.Text(POSPrinter.header1!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.header2)) pw.Text(POSPrinter.header2!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.header3)) pw.Text(POSPrinter.header3!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.header4)) pw.Text(POSPrinter.header4!, textAlign: pw.TextAlign.center),
  ];

  List<pw.Widget> customerDetails() => [
    pw.Text('${labels.orderNumber}: $docNo'),
    pw.Text('${labels.date}: $date'),
    if (servedBy.isNotEmpty) pw.Text('${labels.servedBy}: $servedBy'),
    if (taxID.isNotEmpty) pw.Text('${labels.identification}: $taxID'),
    if (customerName.isNotEmpty) pw.Text('${labels.customer}: $customerName'),
    if (customerLocation.isNotEmpty) pw.Text('${labels.address}: $customerLocation'),
    if (phone.isNotEmpty) pw.Text('${labels.phone}: $phone'),
  ];

  List<pw.Widget> footer() => [
    if (_hasHeaderValue(POSPrinter.footer1)) pw.Text(POSPrinter.footer1!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.footer2)) pw.Text(POSPrinter.footer2!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.footer3)) pw.Text(POSPrinter.footer3!, textAlign: pw.TextAlign.center),
    if (_hasHeaderValue(POSPrinter.footer4)) pw.Text(POSPrinter.footer4!, textAlign: pw.TextAlign.center),
  ];

  final content = <pw.Widget>[
    ...merchantHeader(),
    pw.SizedBox(height: 12),
    pw.Text(
      labels.title,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: isPOS ? 12 : 16),
    ),
    pw.SizedBox(height: 14),
    ...customerDetails(),
    pw.SizedBox(height: 12),
    if (lines.isNotEmpty)
      pw.Table.fromTextArray(
        headers: [labels.product, labels.quantity],
        data: lines.map((rawLine) {
          final line = rawLine as Map;
          final name = orderLineDisplayName(line);
          final rawQuantity = line['QtyOrdered'] ?? line['QtyEntered'] ?? 0;
          final quantity = rawQuantity is num ? rawQuantity.toDouble() : double.tryParse(rawQuantity.toString()) ?? 0.0;
          return [name, quantity.toStringAsFixed(quantity % 1 == 0 ? 0 : 2)];
        }).toList(),
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: isPOS ? 8 : 11),
        cellStyle: pw.TextStyle(fontSize: isPOS ? 7 : 10),
        columnWidths: {0: const pw.FlexColumnWidth(5), 1: pw.FixedColumnWidth(isPOS ? 32 : 55)},
        cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
      ),
    pw.SizedBox(height: 14),
    documentNumberBarcode(docNo, isPOS: isPOS),
    ...footer(),
    if (isPOS) pw.SizedBox(height: 56),
  ];

  final theme = pw.ThemeData.withFont(base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()).copyWith(defaultTextStyle: baseTextStyle);

  if (isPOS) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80.copyWith(marginTop: 8, marginBottom: 8, width: 75 * PdfPageFormat.mm),
        theme: theme,
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: content),
      ),
    );
  } else {
    pdf.addPage(pw.MultiPage(theme: theme, build: (_) => content));
  }
  return pdf.save();
}

Future<Uint8List> generateOrderTicket(Map<String, dynamic> order, {required BuildContext context}) async {
  // Currency formatter
  final NumberFormat nf = NumberFormat.currency(locale: 'en_US', symbol: 'B/.', decimalDigits: 2);

  final pdf = pw.Document();
  final List lines = (order['C_OrderLine'] as List?) ?? const [];

  // Header fields (as in generatePOSTicket)
  String str(dynamic v) => v?.toString() ?? '';
  bool hasHeaderValue(dynamic value) => _hasHeaderValue(value);
  String docTypename = order['doctypetarget']?['name'] ?? '';
  final docNo = str(order['DocumentNo']);
  final date = formatIdempiereDateUI(str(order['DateOrdered']));
  final servedBy = str(order['SalesRep_ID']?['name'] ?? '');
  final taxID = str(order['bpartner']?['taxID'] ?? '');
  final phone = str(order['bpartner']?['phone'] ?? '');
  final customerName = str(order['bpartner']?['name'] ?? AppLocale.ticketCashCustomerLabel.getString(context));
  final customeLocation = str(order['bpartner']?['location'] ?? '');

  pdf.addPage(
    pw.MultiPage(
      build: (pdfContext) => <pw.Widget>[
        // Header + General info with QR at top-right (if FE exists)
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 3,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  POSPrinter.logo != null
                      ? pw.Center(child: pw.Image(pw.MemoryImage(POSPrinter.logo!), width: 100, height: 100, fit: pw.BoxFit.contain))
                      : pw.SizedBox(),
                  pw.SizedBox(height: 4),
                  if (hasHeaderValue(POSPrinter.headerName)) pw.Text(POSPrinter.headerName!, textAlign: pw.TextAlign.center),
                  if (hasHeaderValue(POSPrinter.headerAddress)) pw.Text(POSPrinter.headerAddress!, textAlign: pw.TextAlign.center),
                  if (hasHeaderValue(POSPrinter.headerTaxID)) pw.Text('RUC: ${POSPrinter.headerTaxID}', textAlign: pw.TextAlign.center),
                  if (hasHeaderValue(POSPrinter.headerPhone))
                    pw.Text(
                      '${AppLocale.ticketPhoneShortLabel.getString(context)}: ${POSPrinter.headerPhone}',
                      textAlign: pw.TextAlign.center,
                    ),
                  if (hasHeaderValue(POSPrinter.headerEmail)) pw.Text(POSPrinter.headerEmail!, textAlign: pw.TextAlign.center),
                  pw.SizedBox(height: 12),
                  pw.Text(
                    docTypename,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14),
                  ),
                  pw.SizedBox(height: 18),

                  // Order details
                  pw.Text('${AppLocale.ticketOrderNumberLabel.getString(context)}: $docNo'),
                  pw.Text('${AppLocale.ticketDateLabel.getString(context)}: $date'),
                  if (servedBy.isNotEmpty) pw.Text('${AppLocale.ticketSalesRepresentativeLabel.getString(context)}: $servedBy'),
                  if (taxID.isNotEmpty) pw.Text('${AppLocale.ticketIdentificationNumberLabel.getString(context)}: $taxID'),
                  pw.Text('${AppLocale.ticketCustomerLabel.getString(context)}: $customerName'),
                  if (customeLocation.isNotEmpty) pw.Text('${AppLocale.ticketAddressLabel.getString(context)}: $customeLocation'),
                  if (phone.isNotEmpty) pw.Text('${AppLocale.ticketPhoneLabel.getString(context)}: $phone'),
                ],
              ),
            ),
          ],
        ),

        pw.SizedBox(height: 12),
        // Products table
        if (lines.isNotEmpty) ...[
          pw.Table.fromTextArray(
            headers: [
              AppLocale.ticketProductLabel.getString(context),
              AppLocale.ticketDescriptionLabel.getString(context),
              AppLocale.ticketQuantityTimesPriceLabel.getString(context),
              AppLocale.ticketTaxLabel.getString(context),
              AppLocale.ticketSubtotalLabel.getString(context),
              AppLocale.ticketTotalLabel.getString(context),
            ],
            data: lines.map((line) {
              final name = orderLineDisplayName(line as Map);
              final qty = (line['QtyOrdered'] ?? 0);
              final price = (line['PriceActual'] as num?)?.toDouble() ?? 0.0;
              final rate = (line['C_Tax_ID']?['Rate'] as num?)?.toDouble() ?? 0.0;
              final net = (line['LineNetAmt'] as num?) ?? 0;
              final tax = (net * rate / 100);
              final total = net + tax;
              final description = line['Description']?.toString() ?? '';
              return [name, description, "$qty x ${nf.format(price)}", "${rate.toStringAsFixed(0)}%", nf.format(net), nf.format(total)];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
            cellStyle: pw.TextStyle(fontSize: 10),
            columnWidths: {
              0: pw.FixedColumnWidth(95), // Producto
              1: pw.FlexColumnWidth(3), // Descripción
              2: pw.FixedColumnWidth(90), // Cant. x Precio
              3: pw.FixedColumnWidth(40), // Impuesto
              4: pw.FixedColumnWidth(65), // Subtotal
              5: pw.FixedColumnWidth(65), // Total
            },
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 20),
        ],
        // Totals section
        pw.Text(
          "${AppLocale.ticketNetTotalLabel.getString(context)}: ${nf.format(order['TotalLines'])}",
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          "${AppLocale.ticketGrandTotalLabel.getString(context)}: ${nf.format(order['GrandTotal'])}",
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
        ),
        pw.SizedBox(height: 16),
        documentNumberBarcode(docNo, isPOS: false),
        if (hasHeaderValue(POSPrinter.footer1)) pw.Text(POSPrinter.footer1!, textAlign: pw.TextAlign.center),
        if (hasHeaderValue(POSPrinter.footer2)) pw.Text(POSPrinter.footer2!, textAlign: pw.TextAlign.center),
        if (hasHeaderValue(POSPrinter.footer3)) pw.Text(POSPrinter.footer3!, textAlign: pw.TextAlign.center),
        if (hasHeaderValue(POSPrinter.footer4)) pw.Text(POSPrinter.footer4!, textAlign: pw.TextAlign.center),
      ],
    ),
  );
  return pdf.save();
}

/// Ticket POS chileno (rollo de 75 mm): boleta si el SII ya entregó folio y timbre ([sii]);
/// si no, comprobante provisorio.
///
/// El emisor es la organización del pedido ([SiiSession.emitterFor]); se puede pasar [emitter]
/// para no consultarlo. Los montos salen de [BoletaTicket] (ver sus reglas).
Future<Uint8List> generatePOSTicket(
  Map<String, dynamic> order, {
  required BuildContext context,
  SiiEmitter? emitter,
  SiiDocument? sii,
}) async {
  // Textos de la interfaz resueltos antes de cualquier await (no se usa context después).
  final texts = Localizations.localeOf(context).languageCode == 'en' ? AppLocale.en : AppLocale.es;
  String t(String key) => (texts[key] ?? AppLocale.es[key]) as String;
  // Textos fiscales: siempre en español.
  String fiscal(String key) => AppLocale.es[key] as String;

  final orgId = order['AD_Org_ID'] is Map ? order['AD_Org_ID']['id'] as int? : order['AD_Org_ID'] as int?;
  final ticket = BoletaTicket.fromOrder(order, emitter: emitter ?? await SiiSession.emitterFor(orgId), sii: sii);

  if (ticket.emitter == null) {
    CurrentLogMessage.add(
      'Ticket ${ticket.documentNo}: no se pudieron leer los datos del emisor (org $orgId); se usan los del encabezado de la sesión.',
      level: 'WARNING',
      tag: 'ticket',
    );
  }
  if (!ticket.hasTaxBreakdown) {
    CurrentLogMessage.add(
      'Ticket ${ticket.documentNo}: la orden no trae C_InvoiceTax ni C_OrderTax; se imprime solo el total.',
      level: 'WARNING',
      tag: 'ticket',
    );
  }

  String str(dynamic v) => v?.toString() ?? '';
  final date = formatIdempiereDateUI(str(order['DateOrdered']));
  final servedBy = str(order['SalesRep_ID']?['name'] ?? '');
  final payments = (order['payments'] as List?) ?? const [];

  // Encabezado: datos del emisor si se pudieron leer; si no, los del login (sin razón social,
  // porque POSPrinter.headerName es el nombre del tenant).
  final emitterData = ticket.emitter;
  final headerRut = emitterData != null ? emitterData.formattedRut : Rut.format(POSPrinter.headerTaxID) ?? POSPrinter.headerTaxID;
  final headerAddress = emitterData != null ? emitterData.fullAddress : POSPrinter.headerAddress;
  final headerPhone = emitterData != null ? emitterData.phone : POSPrinter.headerPhone;
  final headerEmail = emitterData != null ? emitterData.email : POSPrinter.headerEmail;

  final baseTextStyle = pw.TextStyle(fontSize: 8);
  final smallTextStyle = pw.TextStyle(fontSize: 6);
  final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final theme = pw.ThemeData.withFont(base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()).copyWith(defaultTextStyle: baseTextStyle);

  pw.Widget centered(String text, {pw.TextStyle? style}) => pw.Text(text, textAlign: pw.TextAlign.center, style: style);
  pw.Widget amountRow(String label, num amount, {pw.TextStyle? style}) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [pw.Text(label, style: style), pw.Text(formatClp(amount), style: style)],
  );

  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.roll80.copyWith(marginTop: 8, marginBottom: 8, width: 75 * PdfPageFormat.mm),
      theme: theme,
      build: (pdfContext) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (POSPrinter.logo != null)
              pw.Center(child: pw.Image(pw.MemoryImage(POSPrinter.logo!), width: 60, height: 60, fit: pw.BoxFit.contain)),
            pw.SizedBox(height: 4),

            // Emisor
            if (_hasHeaderValue(emitterData?.legalName)) centered(emitterData!.legalName!, style: boldStyle),
            if (_hasHeaderValue(headerRut)) centered('${fiscal(AppLocale.ticketRutLabel)}: $headerRut'),
            if (_hasHeaderValue(emitterData?.giro)) centered('${fiscal(AppLocale.ticketGiroLabel)}: ${emitterData!.giro}'),
            if (_hasHeaderValue(headerAddress)) centered(headerAddress!),
            if (_hasHeaderValue(headerPhone)) centered('${t(AppLocale.ticketPhoneShortLabel)}: $headerPhone'),
            if (_hasHeaderValue(headerEmail)) centered(headerEmail!),
            if (_hasHeaderValue(POSPrinter.header1)) centered(POSPrinter.header1!),
            if (_hasHeaderValue(POSPrinter.header2)) centered(POSPrinter.header2!),
            if (_hasHeaderValue(POSPrinter.header3)) centered(POSPrinter.header3!),
            if (_hasHeaderValue(POSPrinter.header4)) centered(POSPrinter.header4!),
            pw.SizedBox(height: 10),

            // Tipo de documento
            centered(ticket.title, style: boldStyle),
            if (ticket.isProvisional) centered(fiscal(AppLocale.boletaProvisionalNotice), style: smallTextStyle),
            pw.SizedBox(height: 12),

            // Venta y cliente
            pw.Text('${t(AppLocale.ticketReceiptNumberLabel)}: ${ticket.documentNo}'),
            pw.Text('${t(AppLocale.ticketDateLabel)}: $date'),
            if (servedBy.isNotEmpty) pw.Text('${t(AppLocale.ticketServedByLabel)}: $servedBy'),
            pw.Text('${t(AppLocale.ticketCustomerLabel)}: ${ticket.customerName ?? t(AppLocale.ticketCashCustomerLabel)}'),
            if (ticket.customerRut != null) pw.Text('${fiscal(AppLocale.ticketRutLabel)}: ${ticket.customerRut}'),
            if (ticket.customerAddress != null) pw.Text('${t(AppLocale.ticketAddressLabel)}: ${ticket.customerAddress}'),
            if (ticket.customerPhone != null) pw.Text('${t(AppLocale.ticketPhoneLabel)}: ${ticket.customerPhone}'),
            pw.SizedBox(height: 12),

            // Detalle
            if (ticket.lines.isNotEmpty) ...[
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 20,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(t(AppLocale.ticketItemLabel), maxLines: 1),
                        pw.Text(t(AppLocale.ticketPriceTimesQuantityLabel), maxLines: 1, style: smallTextStyle),
                      ],
                    ),
                  ),
                  pw.Expanded(
                    flex: 15,
                    child: pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text(t(AppLocale.ticketSubtotalLabel), maxLines: 1)),
                  ),
                ],
              ),
              pw.Divider(),
              pw.SizedBox(height: 6),
              for (final line in ticket.lines)
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      flex: 20,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(line.name, overflow: pw.TextOverflow.span),
                          pw.Text('${formatClp(line.unitPrice)} x ${formatTicketNumber(line.quantity)}', maxLines: 1, style: smallTextStyle),
                          if (line.hasDiscount)
                            pw.Text(
                              t(AppLocale.ticketListPriceDiscount)
                                  .replaceAll('{price}', formatClp(line.listPrice))
                                  .replaceAll('{discount}', formatTicketNumber(line.discount)),
                              maxLines: 1,
                              style: smallTextStyle.copyWith(fontStyle: pw.FontStyle.italic),
                            ),
                          if (line.description != null)
                            pw.Text(line.description!, maxLines: 1, style: smallTextStyle.copyWith(fontStyle: pw.FontStyle.italic)),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      flex: 15,
                      child: pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text(formatClp(line.total), maxLines: 1)),
                    ),
                  ],
                ),
              pw.SizedBox(height: 6),
              pw.Divider(),
              pw.Text('${t(AppLocale.ticketItemCountLabel)}: ${ticket.lines.length}'),
              pw.SizedBox(height: 12),
            ],

            // Formas de pago
            if (payments.isNotEmpty) ...[
              pw.Text(t(AppLocale.ticketPaymentMethodsLabel), style: boldStyle),
              for (final payment in payments)
                pw.Text(
                  '- ${payment['C_POSTenderType_ID']?['identifier'] ?? t(AppLocale.ticketOtherPaymentMethod)}: '
                  '${formatClp(payment['PayAmt'] as num?)}',
                ),
              pw.SizedBox(height: 10),
            ],

            // Totales: neto e IVA de C_InvoiceTax / C_OrderTax, sin recalcular
            if (ticket.net != null) amountRow(fiscal(AppLocale.ticketNetLabel), ticket.net!),
            for (final tax in ticket.taxes)
              amountRow(fiscal(AppLocale.ticketVatLabel).replaceAll('{rate}', formatTicketNumber(tax.rate)), tax.amount),
            if (ticket.exempt != null) amountRow(fiscal(AppLocale.ticketExemptLabel), ticket.exempt!),
            pw.SizedBox(height: 4),
            amountRow(
              fiscal(AppLocale.ticketTotalLabel).toUpperCase(),
              ticket.total,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
            ),
            pw.SizedBox(height: 10),

            documentNumberBarcode(ticket.documentNo, isPOS: true),

            if (_hasHeaderValue(POSPrinter.footer1)) centered(POSPrinter.footer1!),
            if (_hasHeaderValue(POSPrinter.footer2)) centered(POSPrinter.footer2!),
            if (_hasHeaderValue(POSPrinter.footer3)) centered(POSPrinter.footer3!),
            if (_hasHeaderValue(POSPrinter.footer4)) centered(POSPrinter.footer4!),

            pw.SizedBox(height: 56),
          ],
        );
      },
    ),
  );

  return pdf.save();
}
