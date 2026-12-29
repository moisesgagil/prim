import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../API/pos.api.dart';
import '../../../country/country_module.dart';
import '../../../shared/document_number_barcode.dart';
import '../../../shared/format_date.dart';
import '../../../shared/header_value.dart';
import 'order_line_helper.dart';

// El ticket POS y la carta son de cada país: las vistas los piden con `CountryModule.current`.
// Los de Panamá se exportan aquí solo para que los tests de la etapa 1a no cambien.
export '../../../country/panama/fe_api.dart' show fetchElectronicInvoiceInfo;
export '../../../country/panama/panama_tickets.dart';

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
    if (hasHeaderValue(POSPrinter.headerName)) pw.Text(POSPrinter.headerName!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.headerAddress)) pw.Text(POSPrinter.headerAddress!, textAlign: pw.TextAlign.center),
    for (final line in CountryModule.current.issuerLines(hasHeaderValue)) pw.Text(line, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.headerPhone)) pw.Text('${labels.phone}: ${POSPrinter.headerPhone}', textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.headerEmail)) pw.Text(POSPrinter.headerEmail!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.header1)) pw.Text(POSPrinter.header1!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.header2)) pw.Text(POSPrinter.header2!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.header3)) pw.Text(POSPrinter.header3!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.header4)) pw.Text(POSPrinter.header4!, textAlign: pw.TextAlign.center),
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
    if (hasHeaderValue(POSPrinter.footer1)) pw.Text(POSPrinter.footer1!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.footer2)) pw.Text(POSPrinter.footer2!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.footer3)) pw.Text(POSPrinter.footer3!, textAlign: pw.TextAlign.center),
    if (hasHeaderValue(POSPrinter.footer4)) pw.Text(POSPrinter.footer4!, textAlign: pw.TextAlign.center),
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
