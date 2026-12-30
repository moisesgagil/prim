import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:printing/printing.dart';

import '../../API/pos.api.dart';
import 'sii/sii_api.dart';
import 'sii/sii_capabilities.dart';
import 'sii/sii_document.dart';
import '../../API/token.api.dart';
import '../../localization/app_locale.dart';
import '../../shared/toast_message.dart';
import 'chile_tickets.dart';
import 'pending_boleta_store.dart';

enum _PendingChoice { retry, provisional, later }

/// Imprime en la impresora por defecto y, si no se puede, ofrece compartir el PDF.
Future<void> printTicketPdf(Uint8List bytes, {required String filename}) async {
  try {
    final printers = await Printing.listPrinters();
    final defaultPrinter = printers.firstWhere(
      (p) => p.isDefault,
      orElse: () => printers.isNotEmpty ? printers.first : throw Exception('No hay impresoras disponibles'),
    );
    await Printing.directPrintPdf(
      printer: defaultPrinter,
      usePrinterSettings: true,
      dynamicLayout: true,
      onLayout: (_) => bytes,
    );
  } catch (_) {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }
}

/// Ticket POS de una venta según su estado SII (plan de boletas, sección 5):
///
/// 1. Consulta folio y timbre con reintentos cortos, mostrando "Obteniendo folio y timbre…".
/// 2. Si están listos, imprime la boleta y saca la venta de las pendientes. Si no se pudo imprimir
///    (p. ej. un timbre dañado), avisa y la deja pendiente.
/// 3. Si no, pregunta: reintentar, imprimir comprobante provisorio o dejarlo para más tarde.
///    En los dos últimos casos la venta queda como boleta pendiente de impresión, salvo que el
///    servidor o el POS no emitan boletas (ahí solo se ofrece el comprobante provisorio).
Future<void> printPosBoleta(BuildContext context, Map<String, dynamic> order) async {
  final orderId = _refId(order['id']);
  final invoiceId = SiiApi.saleInvoiceId(order);
  final documentNo = order['DocumentNo']?.toString();
  final filename = 'Order_${documentNo ?? orderId ?? ''}.pdf';

  // Devoluciones: la nota de crédito (DTE 61) está fuera del alcance de las boletas; se imprime
  // el ticket como hasta ahora, sin consultar el SII.
  if (isReturnOrder(order)) {
    await _printTicket(context, order, null, filename);
    return;
  }

  while (true) {
    final document = await _fetchWithProgress(context, invoiceId);
    if (!context.mounted) return;

    if (document.isStamped) {
      final printed = await _printTicket(context, order, document, filename);
      if (orderId != null) {
        if (printed) {
          await PendingBoletaStore.instance.remove(orderId);
        } else {
          await PendingBoletaStore.instance.upsert(orderId: orderId, invoiceId: invoiceId, documentNo: documentNo);
        }
      }
      if (!printed && context.mounted) {
        ToastMessage.show(context: context, message: AppLocale.siiPrintError.getString(context), type: ToastType.failure);
      }
      return;
    }

    final choice = await _askWhatToDo(context, document);
    if (!context.mounted) return;
    if (choice == _PendingChoice.retry) continue;

    if (choice == _PendingChoice.provisional) {
      await _printTicket(context, order, document, filename);
    }
    if (document.canBecomeBoleta && orderId != null) {
      await PendingBoletaStore.instance.upsert(
        orderId: orderId,
        invoiceId: invoiceId,
        documentNo: documentNo,
        provisionalPrinted: choice == _PendingChoice.provisional,
      );
    }
    CurrentLogMessage.add(
      'Venta ${documentNo ?? orderId}: boleta ${document.status.name}'
      '${choice == _PendingChoice.provisional ? ', se imprimió comprobante provisorio' : ''}.',
      level: document.status == SiiDocStatus.rejected ? 'ERROR' : 'WARNING',
      tag: 'SII',
    );
    return;
  }
}

/// Orden de devolución del POS (mismo criterio que el detalle de la orden).
bool isReturnOrder(Map order) {
  final docType = order['doctypetarget'] is Map ? order['doctypetarget'] as Map : const {};
  final subtype = docType['subtype'];
  final subtypeCode = subtype is Map ? subtype['id'] : subtype;
  return subtypeCode?.toString() == 'RM' || (docType['id'] != null && docType['id'] == POS.docTypeRefundID);
}

/// Texto corto del estado, para el detalle y el historial.
String siiStatusLabel(BuildContext context, SiiDocStatus status) => switch (status) {
  SiiDocStatus.notAvailable => AppLocale.siiStateNotAvailable,
  SiiDocStatus.notElectronic => AppLocale.siiStateNotElectronic,
  SiiDocStatus.pendingFolio => AppLocale.siiStatePendingFolio,
  SiiDocStatus.pendingTed => AppLocale.siiStatePendingTed,
  SiiDocStatus.ready => AppLocale.siiStateReady,
  SiiDocStatus.rejected => AppLocale.siiStateRejected,
}.getString(context);

Future<SiiDocument> _fetchWithProgress(BuildContext context, int? invoiceId) async {
  // Sin plugin o sin factura no hay nada que esperar.
  if (!SiiCapabilities.canIssueDte || invoiceId == null) return SiiApi.fetchDocument(invoiceId);

  final navigator = Navigator.of(context, rootNavigator: true);
  var open = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (dialogContext) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: Theme.of(dialogContext).cardColor,
        content: Row(
          children: [
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 16),
            Expanded(child: Text(AppLocale.siiFetchingStamp.getString(dialogContext))),
          ],
        ),
      ),
    ),
  ).whenComplete(() => open = false);

  try {
    return await SiiApi.pollDocument(invoiceId, onAttempt: (_) => context.mounted);
  } finally {
    if (open && navigator.mounted) navigator.pop();
  }
}

Future<_PendingChoice?> _askWhatToDo(BuildContext context, SiiDocument document) {
  final status = document.status;
  final onlyProvisional = !document.canBecomeBoleta;

  final String title;
  final String body;
  switch (status) {
    case SiiDocStatus.notAvailable:
      title = AppLocale.siiNotAvailableTitle.getString(context);
      body = AppLocale.siiNotAvailableBody.getString(context);
    case SiiDocStatus.notElectronic:
      title = AppLocale.siiNotAvailableTitle.getString(context);
      body = AppLocale.siiNotElectronicBody.getString(context);
    case SiiDocStatus.rejected:
      title = AppLocale.siiRejectedTitle.getString(context);
      body = AppLocale.siiRejectedBody
          .getString(context)
          .replaceAll('{error}', document.error ?? document.logStatus ?? '-');
    case SiiDocStatus.pendingTed:
      title = AppLocale.siiPendingTitle.getString(context);
      body = AppLocale.siiPendingTedBody.getString(context).replaceAll('{folio}', document.folio ?? '');
    case SiiDocStatus.pendingFolio:
    case SiiDocStatus.ready:
      title = AppLocale.siiPendingTitle.getString(context);
      body = AppLocale.siiPendingFolioBody.getString(context);
  }

  return showDialog<_PendingChoice>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Theme.of(dialogContext).cardColor,
      icon: Icon(
        status == SiiDocStatus.rejected ? Icons.error_outline : Icons.hourglass_top,
        size: 40,
        color: status == SiiDocStatus.rejected ? Colors.red : Colors.orange,
      ),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(
        onlyProvisional ? body : '$body\n\n${AppLocale.siiPendingHint.getString(dialogContext)}',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actionsOverflowButtonSpacing: 8,
      actions: [
        if (onlyProvisional)
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocale.cancel.getString(dialogContext)),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, _PendingChoice.later),
            child: Text(AppLocale.siiLater.getString(dialogContext)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, _PendingChoice.retry),
            child: Text(AppLocale.retry.getString(dialogContext)),
          ),
        ],
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, _PendingChoice.provisional),
          child: Text(AppLocale.siiPrintProvisional.getString(dialogContext)),
        ),
      ],
    ),
  );
}

/// Devuelve si se generó y se envió a imprimir o compartir.
Future<bool> _printTicket(BuildContext context, Map<String, dynamic> order, SiiDocument? document, String filename) async {
  try {
    final bytes = await generateBoletaTicket(order, context: context, sii: document);
    await printTicketPdf(bytes, filename: filename);
    return true;
  } catch (e) {
    CurrentLogMessage.add('No se pudo imprimir el ticket $filename: $e', level: 'ERROR', tag: 'ticket');
    return false;
  }
}

int? _refId(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is Map) return _refId(value['id']);
  return int.tryParse(value?.toString() ?? '');
}
