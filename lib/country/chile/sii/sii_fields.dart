/// ÚNICO lugar de Prim con nombres del plugin SII (`com.cdsoftware.siiintegration`).
///
/// Otro desarrollador está modificando el plugin: si cambia un nombre, se corrige solo aquí.
/// Estado de verificación (2026-12-08): los nombres salen del código fuente y los 2Packs del
/// plugin (rama 10.MGM). El plugin aún NO está instalado en el iDempiere local, así que ninguno
/// está verificado por REST; ver `docs/plan-boletas.md`, Anexo A.
library;

/// Tablas propias del plugin.
class SiiTables {
  SiiTables._();

  /// Catálogo de tipos de DTE; el código SII (33, 39, 41…) está en [SiiColumns.dteCode].
  static const String docReferenceType = 'CDS_DTE_DocReferenceType';

  /// Configuración del emisor por organización (giro, actecos, resolución).
  static const String configuration = 'CDS_DTE_Configuration';

  /// Un registro por cada generación o envío del DTE de una factura.
  static const String receptionLog = 'CDS_DTE_ReceptionLog';
}

/// Columnas del plugin, en sus tablas o en tablas estándar.
class SiiColumns {
  SiiColumns._();

  // --- Agregadas a tablas estándar ---

  /// `C_Invoice`: folio asignado por el plugin. Al asignarlo, el plugin también reemplaza
  /// `DocumentNo` por el folio.
  static const String invoiceFolio = 'DTE_Folio';

  /// `C_DocType`: tipo de DTE del documento.
  static const String docTypeDteReference = 'CDS_DTE_DocReferenceType_ID';

  /// `C_DocType`: si es `Y`, el plugin envía el DTE al SII al completar la factura.
  static const String docTypeSendXml = 'CDS_DTE_SendXML';

  // --- CDS_DTE_DocReferenceType ---

  static const String dteCode = 'Value';
  static const String dteName = 'Name';

  // --- CDS_DTE_Configuration ---

  static const String configGiro = 'EconomicActivity';
  static const List<String> configActecos = ['Acteco1', 'Acteco2', 'Acteco3', 'Acteco4'];
  static const String configResolutionNumber = 'NroResol';
  static const String configResolutionDate = 'ResolutionDate';

  // --- CDS_DTE_ReceptionLog ---

  static const String logInvoice = 'C_Invoice_ID';
  static const String logStatus = 'DTE_STATUS';
  static const String logTrackId = 'DTE_TRACKID';
  static const String logError = 'DTE_ERROR';
  static const String logTimestamp = 'DTE_TIMESTAMP';
}

/// Dónde está el TED (timbre electrónico) de una factura.
///
/// Hoy el plugin lo guarda en el último `CDS_DTE_ReceptionLog` de la factura
/// (`SiiGenerateDTEXML.fillDTEInfo`). Pendiente de confirmar con el desarrollador del plugin
/// (pregunta P2 del plan).
class SiiTed {
  SiiTed._();

  static const String table = SiiTables.receptionLog;
  static const String column = 'XMLTED';
  static const String invoiceLink = SiiColumns.logInvoice;

  /// Orden para tomar el registro más reciente.
  static const String newestFirst = 'Created desc';
}

/// Procesos del plugin, por su slug REST (`/api/v1/processes/<slug>`).
class SiiProcesses {
  SiiProcesses._();

  /// `AD_Process.Value = SiiSendDTE`. Slug SIN VERIFICAR por REST (pregunta P5 del plan).
  static const String sendDte = 'siisenddte';
}

/// Códigos SII de los documentos que emite el POS.
class SiiDteCodes {
  SiiDteCodes._();

  static const String boleta = '39';
  static const String boletaExenta = '41';

  static const Set<String> boletas = {boleta, boletaExenta};
}

/// Valores de `CDS_DTE_ReceptionLog.DTE_STATUS` que Prim considera rechazo.
///
/// Según el código del plugin (rama 10.MGM), `DTE_STATUS` guarda dos cosas distintas:
/// - el `STATUS` numérico de la respuesta de `DTEUpload` (`SiiSendDTE`): `0` es carga correcta,
///   cualquier otro número es un error de carga;
/// - el estado del envío que devuelve la consulta al SII (`QueryDteStatus`): `EPR`, `RPR`,
///   `DOK`, `RCH`, etc.
/// Lista SIN CONFIRMAR con el desarrollador del plugin (pregunta P5 del plan).
class SiiStatusCodes {
  SiiStatusCodes._();

  /// Estados del envío que significan rechazo del SII.
  static const Set<String> rejected = {
    'RCH', // rechazado
    'RFR', // rechazado por error en la firma
    'RSC', // rechazado por error de schema
    'RCT', // rechazado por error en la carátula
  };

  static bool isRejected(String? status) {
    final value = status?.trim().toUpperCase() ?? '';
    if (value.isEmpty) return false;
    final uploadCode = int.tryParse(value);
    if (uploadCode != null) return uploadCode != 0;
    return rejected.contains(value);
  }
}

/// Ajustes de la consulta de folio y TED después de vender.
class SiiPrintConfig {
  SiiPrintConfig._();

  /// Esperas entre reintentos (unos 10 s en total).
  static const List<Duration> pollDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 4),
  ];
}
