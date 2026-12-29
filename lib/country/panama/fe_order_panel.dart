import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../localization/app_locale.dart';
import '../../theme/colors.dart';
import 'fe_api.dart';

/// QR de la factura electrónica y botón para reintentar el envío a la DGI.
/// [context] es el de la pantalla de la orden: se cierra al sincronizar con éxito.
Widget? feOrderPanel(BuildContext context, Map<String, dynamic>? fe, {required bool isMobile}) {
  if (fe == null || !(fe['url']?.isNotEmpty ?? false)) return null;
  final qrUrlData = fe['url']!;
  return Column(
    crossAxisAlignment: isMobile ? CrossAxisAlignment.center : CrossAxisAlignment.end,
    children: [
      Text(AppLocale.electronicBill.getString(context), style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
      const SizedBox(height: 6),
      if (fe['responseCode'] != null && fe['responseCode']!.isNotEmpty && fe['responseCode'] != '200') ...[
        Text(fe['responseMessage']!, style: const TextStyle(fontSize: 10, color: Colors.red)),
        const SizedBox(height: 6),
        ElevatedButton(
          onPressed: () => _syncFE(context, cInvoiceID: fe['cInvoiceID']),
          style: ElevatedButton.styleFrom(
            backgroundColor: ColorTheme.info,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          child: Text(AppLocale.retryFE.getString(context), style: const TextStyle(fontSize: 10, color: Colors.white)),
        ),
      ],

      InkWell(
        onTap: () {
          launchUrl(Uri.parse(qrUrlData));
        },
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: QrImageView(data: qrUrlData, size: 80),
        ),
      ),
    ],
  );
}

Future<void> _syncFE(BuildContext context, {required int cInvoiceID}) async {
  final bool? confirmComplete = await _confirmSync(context);
  if (confirmComplete == true) {
    final Map<String, dynamic> syncResult = await syncFEProcess(cInvoiceID: cInvoiceID);
    if (syncResult['success'] == true && syncResult['isError'] != true) {
      if (context.mounted) {
        Fluttertoast.showToast(
          msg: syncResult['summary'] ?? AppLocale.invoiceSentSuccess.getString(context),
          backgroundColor: Colors.green,
          textColor: Colors.white,
          gravity: ToastGravity.BOTTOM,
          toastLength: Toast.LENGTH_LONG,
        );
        Navigator.pop(context, true);
      }
    } else {
      if (context.mounted) {
        Fluttertoast.showToast(
          msg: syncResult['summary'] ?? AppLocale.invoiceSendError.getString(context),
          backgroundColor: Colors.red,
          textColor: Colors.white,
          gravity: ToastGravity.BOTTOM,
          toastLength: Toast.LENGTH_LONG,
        );
      }
    }
  }
}

// confirmación para sincronizar factura electrónica (FE)
Future<bool?> _confirmSync(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Theme.of(context).cardColor,
      title: Column(
        children: [
          Icon(Icons.error_outline, size: 45, color: Colors.red),
          SizedBox(height: 10),
          Text(
            AppLocale.syncFETitle.getString(context),
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
      content: Text(AppLocale.syncFEBody.getString(context), textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(AppLocale.no.getString(context))),
        ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: Text(AppLocale.yes.getString(context))),
      ],
    ),
  );
}
