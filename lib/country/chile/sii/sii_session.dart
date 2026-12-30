import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../rut.dart';
import '../../../API/endpoint.dart';
import '../../../API/pos.api.dart';
import '../../../API/token.api.dart';
import 'sii_api.dart';
import 'sii_capabilities.dart';
import 'sii_fields.dart';

/// Emisor de la boleta: una organización de iDempiere.
///
/// Mismas fuentes que usa el plugin SII: razón social = `AD_Org.Name`, RUT =
/// `AD_OrgInfo.TaxID`, dirección = `C_Location` (`Address1`, `Address3` = comuna, `City`).
/// Giro, actecos y resolución vienen de la configuración SII, solo si el plugin está instalado.
class SiiEmitter {
  const SiiEmitter({
    required this.orgId,
    this.legalName,
    this.rut,
    this.address,
    this.comuna,
    this.city,
    this.phone,
    this.email,
    this.giro,
    this.actecos = const [],
    this.resolutionNumber,
    this.resolutionDate,
  });

  final int orgId;
  final String? legalName;

  /// Tal como está en el servidor (normalmente sin puntos). Para imprimir, [formattedRut].
  final String? rut;
  final String? address;
  final String? comuna;
  final String? city;
  final String? phone;
  final String? email;
  final String? giro;
  final List<String> actecos;
  final String? resolutionNumber;
  final DateTime? resolutionDate;

  /// `76.543.210-3`; si el RUT del servidor no es válido se devuelve sin cambios.
  String? get formattedRut => Rut.format(rut) ?? rut;

  /// Calle, comuna y ciudad en una línea.
  String get fullAddress => [address, comuna, city].whereType<String>().join(', ');

  /// Datos que la boleta necesita y no están en el servidor. Se registran en el log; el ticket
  /// imprime lo que haya, sin inventar nada.
  List<String> get missing => [
    if (legalName == null) 'AD_Org.Name',
    if (!Rut.isValid(rut)) 'AD_OrgInfo.TaxID (RUT válido)',
    if (address == null) 'C_Location.Address1',
    if (comuna == null) 'C_Location.Address3 (comuna)',
  ];
}

/// Datos SII de la sesión: qué partes del plugin existen ([SiiCapabilities]), el emisor de cada
/// organización usada y el tipo de DTE que emite el POS.
///
/// Se carga al iniciar sesión (después de los datos del POS) y se limpia al cerrarla. Nunca
/// lanza excepciones: lo que falte queda en `null` y se registra en el log con tag `SII`.
class SiiSession {
  SiiSession._();

  static const Duration requestTimeout = Duration(seconds: 10);

  static final Map<int, SiiEmitter> _emitters = {};
  static String? _posDteCode;
  static int _generation = 0;

  /// Emisor de la organización con la que se inició sesión.
  static SiiEmitter? get emitter {
    final orgId = Token.organitation;
    return orgId == null ? null : _emitters[orgId];
  }

  /// Código SII del documento que genera el POS (`39`, `41`, …), o `null` si el plugin no está
  /// instalado o el tipo de documento del POS no tiene DTE.
  static String? get posDteCode => _posDteCode;

  static void reset() {
    _generation++;
    _emitters.clear();
    _posDteCode = null;
    SiiCapabilities.reset();
    SiiApi.reset();
  }

  static Future<void> load({http.Client? client}) async {
    reset();
    final generation = _generation;
    await SiiCapabilities.load(client: client);
    if (generation != _generation || Token.auth == null || Base.baseURL == null) return;

    final transport = client ?? http.Client();
    try {
      final orgId = Token.organitation;
      if (orgId != null) await _loadEmitter(transport, orgId, generation);
      final code = await _loadPosDteCode(transport);
      if (generation != _generation) return;
      _posDteCode = code;

      if (SiiCapabilities.canIssueDte && code == null) {
        CurrentLogMessage.add(
          'Este POS no emite boletas electrónicas: el tipo de factura de su tipo de documento no tiene DTE.',
          level: 'WARNING',
          tag: 'SII',
        );
      } else if (code != null && !SiiDteCodes.boletas.contains(code)) {
        CurrentLogMessage.add(
          'El POS está configurado para el DTE $code, no para boletas (39/41).',
          level: 'WARNING',
          tag: 'SII',
        );
      }
    } finally {
      if (client == null) transport.close();
    }
  }

  /// Emisor de [orgId] (la organización del pedido). Usa lo cargado al iniciar sesión o lo
  /// consulta una vez y lo guarda. Devuelve `null` si no hay sesión o el servidor falla.
  static Future<SiiEmitter?> emitterFor(int? orgId, {http.Client? client}) async {
    final id = orgId ?? Token.organitation;
    if (id == null) return null;
    final cached = _emitters[id];
    if (cached != null) return cached;
    if (Token.auth == null || Base.baseURL == null) return null;

    final transport = client ?? http.Client();
    try {
      return await _loadEmitter(transport, id, _generation);
    } finally {
      if (client == null) transport.close();
    }
  }

  /// Razón social, RUT, dirección y contacto de la organización en una sola consulta.
  static Uri emitterUri(int orgId) => Uri.parse(
    '${EndPoints.adOrg}/$orgId?\$select=Name'
    '&\$expand=AD_OrgInfo(\$select=TaxID,Phone,Phone2,EMail,C_Location_ID;'
    '\$expand=C_Location_ID(\$select=Address1,Address3,City))',
  );

  /// Configuraciones SII candidatas: las de la organización y las globales (org 0).
  static Uri configurationUri(int orgId) {
    final columns = [
      'AD_Org_ID',
      'IsActive',
      SiiColumns.configGiro,
      ...SiiColumns.configActecos,
      SiiColumns.configResolutionNumber,
      SiiColumns.configResolutionDate,
    ].join(',');
    return Uri.parse(
      '${EndPoints.model(SiiTables.configuration)}?\$filter=AD_Org_ID eq $orgId or AD_Org_ID eq 0&\$select=$columns',
    );
  }

  /// La configuración activa de la organización gana a la global; entre iguales, el menor ID.
  static Map? selectConfiguration(List records, int orgId) {
    final active = records.whereType<Map>().where((r) => r['IsActive'] != false).toList()
      ..sort((a, b) => (_refId(a['id']) ?? 0).compareTo(_refId(b['id']) ?? 0));
    for (final org in [orgId, 0]) {
      for (final record in active) {
        if (_refId(record['AD_Org_ID']) == org) return record;
      }
    }
    return null;
  }

  static Map<String, String> _headers() => {
    'Content-Type': 'application/json; charset=UTF-8',
    'Authorization': Token.auth ?? '',
  };

  static Future<Map?> _getJson(http.Client transport, Uri uri, String what) async {
    try {
      final response = await transport.get(uri, headers: _headers()).timeout(requestTimeout);
      if (response.statusCode == 200) {
        final body = json.decode(utf8.decode(response.bodyBytes));
        if (body is Map) return body;
      }
      CurrentLogMessage.add('SII $what: HTTP ${response.statusCode}', level: 'WARNING', tag: 'SII');
    } on TimeoutException {
      CurrentLogMessage.add('SII $what: timeout', level: 'WARNING', tag: 'SII');
    } catch (e) {
      CurrentLogMessage.add('SII $what: $e', level: 'WARNING', tag: 'SII');
    }
    return null;
  }

  static Future<SiiEmitter?> _loadEmitter(http.Client transport, int orgId, int generation) async {
    final org = await _getJson(transport, emitterUri(orgId), 'emisor org $orgId');
    if (org == null) return null;

    final infos = org['AD_OrgInfo'];
    final info = infos is List && infos.isNotEmpty && infos.first is Map ? infos.first as Map : const {};
    final location = info['C_Location_ID'] is Map ? info['C_Location_ID'] as Map : const {};

    Map? config;
    if (SiiCapabilities.has(SiiCapability.configuration)) {
      final result = await _getJson(transport, configurationUri(orgId), 'configuración org $orgId');
      config = selectConfiguration((result?['records'] as List?) ?? const [], orgId);
      if (config == null) {
        CurrentLogMessage.add('SII: no hay configuración del emisor para la org $orgId ni global.', level: 'WARNING', tag: 'SII');
      }
    }

    final emitter = SiiEmitter(
      orgId: orgId,
      legalName: _text(org['Name']),
      rut: _text(info['TaxID']),
      address: _text(location['Address1']),
      comuna: _text(location['Address3']),
      city: _text(location['City']),
      phone: _text(info['Phone']) ?? _text(info['Phone2']),
      email: _text(info['EMail']),
      giro: _text(config?[SiiColumns.configGiro]),
      actecos: [for (final column in SiiColumns.configActecos) ?_text(config?[column])],
      resolutionNumber: _text(config?[SiiColumns.configResolutionNumber]),
      resolutionDate: DateTime.tryParse(_text(config?[SiiColumns.configResolutionDate]) ?? ''),
    );

    if (generation != _generation) return emitter; // la sesión cambió: no se guarda
    _emitters[orgId] = emitter;
    final missing = emitter.missing;
    if (missing.isNotEmpty) {
      CurrentLogMessage.add('SII emisor org $orgId: faltan ${missing.join(', ')}', level: 'WARNING', tag: 'SII');
    }
    return emitter;
  }

  /// `C_DocType` del POS → su `C_DocTypeInvoice_ID` → tipo de DTE de ese documento → código.
  static Future<String?> _loadPosDteCode(http.Client transport) async {
    final orderDocTypeId = POS.docTypeID;
    if (!SiiCapabilities.canIssueDte || orderDocTypeId == null) return null;

    final orderDocType = await _getJson(
      transport,
      Uri.parse('${EndPoints.cDocType}/$orderDocTypeId?\$select=C_DocTypeInvoice_ID'),
      'tipo de documento del POS',
    );
    final invoiceDocTypeId = _refId(orderDocType?['C_DocTypeInvoice_ID']);
    if (invoiceDocTypeId == null) return null;

    final invoiceDocType = await _getJson(
      transport,
      Uri.parse('${EndPoints.cDocType}/$invoiceDocTypeId?\$select=${SiiColumns.docTypeDteReference}'),
      'DTE del tipo de factura',
    );
    final referenceId = _refId(invoiceDocType?[SiiColumns.docTypeDteReference]);
    if (referenceId == null) return null;

    final reference = await _getJson(
      transport,
      Uri.parse('${EndPoints.model(SiiTables.docReferenceType)}/$referenceId?\$select=${SiiColumns.dteCode}'),
      'código DTE',
    );
    return _text(reference?[SiiColumns.dteCode]);
  }

  static String? _text(dynamic value) {
    final raw = value is Map ? value['identifier'] : value;
    final text = raw?.toString().trim() ?? '';
    return text.isEmpty || text == '?' || text == 'null' ? null : text;
  }

  static int? _refId(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is Map) return _refId(value['id']);
    return int.tryParse(value?.toString() ?? '');
  }
}
