import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../API/pos.api.dart';
import '../../API/token.api.dart';
import '../../localization/app_locale.dart';
import '../../shared/document_number_barcode.dart';
import '../../shared/format_date.dart';
import '../../shared/header_value.dart';
import '../money.dart';
import 'boleta_ticket.dart';
import 'rut.dart';
import 'sii/sii_document.dart';
import 'sii/sii_session.dart';
import 'sii/sii_stamp.dart';

/// Timbre electrónico y sus leyendas. El instructivo del SII pide PDF417 con corrección de errores
/// nivel 5, entre 5x2 y 9x4 cm; en el rollo ocupa todo el ancho útil (6,5 x 2,6 cm).
pw.Widget _siiStamp(Uint8List stamp, SiiEmitter? emitter) {
  const ratio = 2.5;
  const width = 65 * PdfPageFormat.mm;
  String text(String key) => AppLocale.es[key] as String;
  final number = emitter?.resolutionNumber;
  final date = emitter?.resolutionDate;
  final style = pw.TextStyle(fontSize: 7);
  return pw.Column(
    children: [
      pw.BarcodeWidget.fromBytes(
        data: stamp,
        barcode: pw.Barcode.pdf417(
          securityLevel: pw.Pdf417SecurityLevel.level5,
          moduleHeight: 3,
          preferredRatio: ratio,
        ),
        width: width,
        height: width / ratio,
        drawText: false,
      ),
      pw.SizedBox(height: 4),
      pw.Text(text(AppLocale.siiStampLabel), style: style),
      if (number != null && date != null)
        pw.Text(
          text(AppLocale.siiResolutionLabel).replaceAll('{number}', number).replaceAll('{year}', '${date.year}'),
          style: style,
        ),
      pw.Text(text(AppLocale.siiVerifyLabel), style: style),
      pw.SizedBox(height: 6),
    ],
  );
}

/// Ticket POS chileno (rollo de 75 mm): boleta si el SII ya entregó folio y timbre ([sii]);
/// si no, comprobante provisorio.
///
/// El emisor es la organización del pedido ([SiiSession.emitterFor]); se puede pasar [emitter]
/// para no consultarlo. Los montos salen de [BoletaTicket] (ver sus reglas).
Future<Uint8List> generateBoletaTicket(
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

  // Antes de dibujar: si el timbre no se puede imprimir, no hay boleta.
  final stamp = ticket.isProvisional ? null : siiStampBytes(sii!);
  if (stamp != null && (ticket.emitter?.resolutionNumber == null || ticket.emitter?.resolutionDate == null)) {
    CurrentLogMessage.add(
      'Boleta ${sii!.folio}: falta el número o la fecha de la resolución SII en la configuración del emisor.',
      level: 'WARNING',
      tag: 'SII',
    );
  }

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
    children: [pw.Text(label, style: style), pw.Text(Money.current.printed(amount), style: style)],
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
            if (hasHeaderValue(emitterData?.legalName)) centered(emitterData!.legalName!, style: boldStyle),
            if (hasHeaderValue(headerRut)) centered('${fiscal(AppLocale.ticketRutLabel)}: $headerRut'),
            if (hasHeaderValue(emitterData?.giro)) centered('${fiscal(AppLocale.ticketGiroLabel)}: ${emitterData!.giro}'),
            if (hasHeaderValue(headerAddress)) centered(headerAddress!),
            if (hasHeaderValue(headerPhone)) centered('${t(AppLocale.ticketPhoneShortLabel)}: $headerPhone'),
            if (hasHeaderValue(headerEmail)) centered(headerEmail!),
            if (hasHeaderValue(POSPrinter.header1)) centered(POSPrinter.header1!),
            if (hasHeaderValue(POSPrinter.header2)) centered(POSPrinter.header2!),
            if (hasHeaderValue(POSPrinter.header3)) centered(POSPrinter.header3!),
            if (hasHeaderValue(POSPrinter.header4)) centered(POSPrinter.header4!),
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
                          pw.Text('${Money.current.printed(line.unitPrice)} x ${formatTicketNumber(line.quantity)}', maxLines: 1, style: smallTextStyle),
                          if (line.hasDiscount)
                            pw.Text(
                              t(AppLocale.ticketListPriceDiscount)
                                  .replaceAll('{price}', Money.current.printed(line.listPrice))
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
                      child: pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text(Money.current.printed(line.total), maxLines: 1)),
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
                  '${Money.current.printed(payment['PayAmt'] as num?)}',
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

            if (stamp != null) _siiStamp(stamp, ticket.emitter),
            documentNumberBarcode(ticket.documentNo, isPOS: true),

            if (hasHeaderValue(POSPrinter.footer1)) centered(POSPrinter.footer1!),
            if (hasHeaderValue(POSPrinter.footer2)) centered(POSPrinter.footer2!),
            if (hasHeaderValue(POSPrinter.footer3)) centered(POSPrinter.footer3!),
            if (hasHeaderValue(POSPrinter.footer4)) centered(POSPrinter.footer4!),

            pw.SizedBox(height: 56),
          ],
        );
      },
    ),
  );

  return pdf.save();
}

/// Hoja carta. Igual que la boleta, no recalcula el IVA: neto e impuestos salen de iDempiere.
Future<Uint8List> generateChileLetter(Map<String, dynamic> order, {required BuildContext context}) async {
  String t(String key) => key.getString(context);
  String fiscal(String key) => AppLocale.es[key] as String;
  String str(dynamic value) => value?.toString() ?? '';

  final money = Money.current;
  final ticket = BoletaTicket.fromOrder(order);
  final lines = ((order['C_OrderLine'] as List?) ?? const []).whereType<Map>().toList();
  final servedBy = str(order['SalesRep_ID']?['name']);
  final headerRut = Rut.format(POSPrinter.headerTaxID) ?? POSPrinter.headerTaxID;
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  pw.Widget centered(String text, {pw.TextStyle? style}) => pw.Text(text, textAlign: pw.TextAlign.center, style: style);

  final pdf = pw.Document();
  pdf.addPage(
    pw.MultiPage(
      build: (_) => [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (POSPrinter.logo != null)
              pw.Center(child: pw.Image(pw.MemoryImage(POSPrinter.logo!), width: 100, height: 100, fit: pw.BoxFit.contain)),
            pw.SizedBox(height: 4),
            if (hasHeaderValue(POSPrinter.headerName)) centered(POSPrinter.headerName!),
            if (hasHeaderValue(POSPrinter.headerAddress)) centered(POSPrinter.headerAddress!),
            if (hasHeaderValue(headerRut)) centered('${fiscal(AppLocale.ticketRutLabel)}: $headerRut'),
            if (hasHeaderValue(POSPrinter.headerPhone)) centered('${t(AppLocale.ticketPhoneShortLabel)}: ${POSPrinter.headerPhone}'),
            if (hasHeaderValue(POSPrinter.headerEmail)) centered(POSPrinter.headerEmail!),
            pw.SizedBox(height: 12),
            centered(str(order['doctypetarget']?['name']), style: bold.copyWith(fontSize: 14)),
            pw.SizedBox(height: 18),
            pw.Text('${t(AppLocale.ticketOrderNumberLabel)}: ${ticket.documentNo}'),
            pw.Text('${t(AppLocale.ticketDateLabel)}: ${formatIdempiereDateUI(str(order['DateOrdered']))}'),
            if (servedBy.isNotEmpty) pw.Text('${t(AppLocale.ticketSalesRepresentativeLabel)}: $servedBy'),
            if (ticket.customerRut != null) pw.Text('${fiscal(AppLocale.ticketRutLabel)}: ${ticket.customerRut}'),
            pw.Text('${t(AppLocale.ticketCustomerLabel)}: ${ticket.customerName ?? t(AppLocale.ticketCashCustomerLabel)}'),
            if (ticket.customerAddress != null) pw.Text('${t(AppLocale.ticketAddressLabel)}: ${ticket.customerAddress}'),
            if (ticket.customerPhone != null) pw.Text('${t(AppLocale.ticketPhoneLabel)}: ${ticket.customerPhone}'),
          ],
        ),
        pw.SizedBox(height: 12),
        if (lines.isNotEmpty) ...[
          pw.TableHelper.fromTextArray(
            headers: [
              t(AppLocale.ticketProductLabel),
              t(AppLocale.ticketDescriptionLabel),
              t(AppLocale.ticketQuantityTimesPriceLabel),
              t(AppLocale.ticketTaxLabel),
              t(AppLocale.ticketTotalLabel),
            ],
            data: [
              for (final (index, line) in ticket.lines.indexed)
                [
                  line.name,
                  line.description ?? '',
                  '${formatTicketNumber(line.quantity)} x ${money.printed(line.unitPrice)}',
                  '${formatTicketNumber((lines[index]['C_Tax_ID']?['Rate'] as num?) ?? 0)}%',
                  money.printed(line.total),
                ],
            ],
            headerStyle: bold.copyWith(fontSize: 12),
            cellStyle: const pw.TextStyle(fontSize: 10),
            columnWidths: const {
              0: pw.FixedColumnWidth(110),
              1: pw.FlexColumnWidth(3),
              2: pw.FixedColumnWidth(95),
              3: pw.FixedColumnWidth(60),
              4: pw.FixedColumnWidth(75),
            },
            cellAlignments: const {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 20),
        ],
        if (ticket.net != null) pw.Text('${fiscal(AppLocale.ticketNetLabel)}: ${money.printed(ticket.net)}', style: bold),
        for (final tax in ticket.taxes)
          pw.Text(
            '${fiscal(AppLocale.ticketVatLabel).replaceAll('{rate}', formatTicketNumber(tax.rate))}: ${money.printed(tax.amount)}',
            style: bold,
          ),
        if (ticket.exempt != null) pw.Text('${fiscal(AppLocale.ticketExemptLabel)}: ${money.printed(ticket.exempt)}', style: bold),
        pw.Text('${t(AppLocale.ticketGrandTotalLabel)}: ${money.printed(ticket.total)}', style: bold.copyWith(fontSize: 13)),
        pw.SizedBox(height: 16),
        documentNumberBarcode(ticket.documentNo, isPOS: false),
        for (final footer in [POSPrinter.footer1, POSPrinter.footer2, POSPrinter.footer3, POSPrinter.footer4])
          if (hasHeaderValue(footer)) centered(footer!),
      ],
    ),
  );
  return pdf.save();
}
