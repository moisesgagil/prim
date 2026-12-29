import 'dart:convert';

import 'package:http/http.dart';

import '../../API/endpoint.dart';
import '../../API/token.api.dart';
import '../../shared/header_value.dart';
import '../../shared/monitoring.dart';
import 'panama_endpoints.dart';

Future<Map<String, dynamic>?> fetchElectronicInvoiceInfo({required int orderId}) async {
  try {
    final uri = Uri.parse('${EndPoints.cInvoice}?\$filter=C_Order_ID eq $orderId&\$expand=FE_InvoiceResponseLog');
    final response = await get(uri, headers: {'Content-Type': 'application/json; charset=UTF-8', 'Authorization': Token.auth!});

    if (response.statusCode != 200) {
      CurrentLogMessage.add('FE query HTTP ${response.statusCode}', level: 'WARNING', tag: 'FE');
      return null;
    }

    final jsonResponse = json.decode(utf8.decode(response.bodyBytes));
    final List records = (jsonResponse['records'] as List?) ?? const [];
    if (records.isEmpty) return null;

    final invoice = records.firstWhere((record) {
      final logs = (record['FE_InvoiceResponseLog'] as List?) ?? const [];
      return record['RelatedInvoice_ID'] == null && logs.isNotEmpty;
    }, orElse: () => records.firstWhere((record) => record['RelatedInvoice_ID'] == null, orElse: () => records.first));
    final List logs = (invoice['FE_InvoiceResponseLog'] as List?) ?? const [];
    if (logs.isEmpty) return null;

    final logsSorted = [...logs]
      ..sort((a, b) {
        final aId = (a['id'] as num?)?.toInt() ?? 0;
        final bId = (b['id'] as num?)?.toInt() ?? 0;
        return bId.compareTo(aId);
      });

    final latest = logsSorted.first;

    final responseCode = latest['FE_ResponseCode']?.toString() ?? '';
    final responseMessage = latest['FE_ResponseMessage']?.toString() ?? '';
    final cufe = hasHeaderValue(latest['FE_ResponseCUFE'])
        ? latest['FE_ResponseCUFE'].toString()
        : invoice['FE_FiscalInvoiceNumber']?.toString() ?? '';
    final protocolo = latest['FE_NroProtocoloAutorizacion']?.toString() ?? '';
    final url = latest['FE_ResponseQR']?.toString() ?? '';

    return {
      'responseCode': responseCode,
      'responseMessage': responseMessage,
      'cufe': cufe,
      'protocolo': protocolo,
      'url': url,
      'cInvoiceID': invoice['id'],
      'invoice': invoice,
    };
  } catch (e) {
    CurrentLogMessage.add('FE_InvoiceResponseLog: $e', level: 'WARNING', tag: 'FE');
    return null;
  }
}

Future<Map<String, dynamic>> syncFEProcess({required int cInvoiceID}) async {
  try {
    final Map<String, dynamic> body = {"C_Invoice_ID": cInvoiceID};

    final response = await post(
      Uri.parse(PanamaEndPoints.syncFE),
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
        'Authorization': Token.auth!,
      },
      body: jsonEncode(body),
    );
    if (response.statusCode == 200) {
      final jsonResponse = json.decode(utf8.decode(response.bodyBytes));
      if (jsonResponse['isError'] == true) {
        Monitoring.report('syncFE', 'erp_rejected', status: response.statusCode, recordId: cInvoiceID);
      }
      return {
        "success": true,
        "isError": jsonResponse["isError"],
        "summary": jsonResponse["summary"],
      };
    } else {
      throw Exception(
        'Error al sincronizar factura electrónica: ${response.statusCode}',
      );
    }
  } catch (e) {
    CurrentLogMessage.add(
      'Error al sincronizar factura electrónica:$e',
      level: 'ERROR',
      tag: 'syncFE',
    );
  }
  return {"success": false};
}
