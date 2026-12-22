# Plan: boletas electrónicas Chile (DTE 39 / 41) en Prim — rama CHL

Fecha: 2026-12-08 · Estado: **F0–F3 implementadas** (F3 el 2026-12-17: `lib/API/sii/sii_api.dart`, `boleta_print_flow.dart`, `pending_boleta_store.dart`, `sii_status_card.dart`); F4–F5 esperan al plugin
(sección 6).

> **Revisión 2026-12-08, contrastada con el código del plugin:**
> 1. El TED **sí se guarda**: `SiiGenerateDTEXML.fillDTEInfo()` crea en cada generación un
>    `CDS_DTE_ReceptionLog` con `C_Invoice_ID`, `XMLDTE` y `XMLTED`, y genera el PNG del timbre
>    (`crearTimbre` → proceso `GeneratePDF417Barcode`). La fuente del TED pasa a ser
>    `CDS_DTE_ReceptionLog.XMLTED` del último log de la factura.
> 2. El RUT del receptor sale de **`C_BPartner.TaxID` completo** (`12345678-9` o `…-K`).
>    `StringUtil.validarRUT` le quita puntos y espacios y exige `\d{6,8}-[\dK]`; no usa `dv` ni
>    `TaxIdDigit`. En Chile el RUT se guarda entero en `TaxID` y `dv` sale del flujo de clientes
>    (F0). Para consumidor final se usa el RUT genérico `66666666-6`.

Objetivo: que el POS de Prim emita e imprima **boleta electrónica (39)** y **boleta no afecta o
exenta electrónica (41)**, reemplazando en CHL la factura electrónica de Panamá.

---

## 0. Lo que se verificó y lo que no

Verificado contra el REST local (`https://localhost:8443/api/v1`, GardenAdmin, GardenWorld,
rol 102 "GardenWorld Admin", org 12 "Store Central", que es la org del C_POS 100).

**Hallazgo principal: el plugin SII no está instalado en el iDempiere local.** Ninguna tabla ni
columna del plugin existe en el REST (tablas → `404 Invalid table name`, columnas →
`400 … is not a valid column`). Por eso los nombres del plugin **solo se pudieron confirmar
contra su código fuente**, en la copia local
`idempieres/idempiere-13/source/Plugins/com.cdsoftware.siiintegration` (rama `10.MGM`,
`Bundle-Version: 10.0.0`, 2Packs hasta `2Pack_2.0.4`). Como otro desarrollador lo está
modificando, esa copia puede estar desactualizada. **Hay que repetir la verificación por REST
cuando el plugin esté instalado** (ver Anexo A).

| Nombre | Código del plugin / 2Pack | REST local |
|---|---|---|
| Tabla `CDS_DTE_DocReferenceType` (código en `Value`: 33, 34, 39, 41…) | ✔ | ✘ 404 |
| Tabla `CDS_DTE_Configuration` | ✔ | ✘ 404 |
| `CDS_DTE_Configuration.EconomicActivity`, `Acteco1..4`, `NroResol`, `ResolutionDate` | ✔ | ✘ |
| Tabla `CDS_DTE_ReceptionLog` | ✔ | ✘ 404 |
| `CDS_DTE_ReceptionLog.C_Invoice_ID`, `DTE_STATUS`, `DTE_TRACKID`, `DTE_ERROR`, `DTE_TIMESTAMP` | ✔ | ✘ |
| `CDS_DTE_ReceptionLog.XMLTED`, `timbrePNG_ID`, `GeneratePDF417Barcode` | ✔ `XMLTED` se llena en cada generación (`fillDTEInfo`); el PNG del timbre lo crea `GeneratePDF417Barcode` | ✘ |
| `C_Invoice.DTE_Folio` | ✔ (2Pack 2.0.0) | ✘ 400 |
| `C_DocType.CDS_DTE_DocReferenceType_ID` | ✔ | ✘ 400 |
| `C_DocType.CDS_DTE_SendXML` (si es `Y`, el plugin envía al SII al completar la factura) | ✔ | ✘ 400 |
| Proceso `SiiSendDTE` (slug REST esperado `siisenddte`) | ✔ `AD_Process.Value` | ✘ 404 |
| TED | en `CDS_DTE_ReceptionLog.XMLTED` (último log de la factura), no en `C_Invoice` | ✘ |
| RUT del receptor | `C_BPartner.TaxID` completo, sin puntos, formato `\d{6,8}-[\dK]` | ✔ `TaxID` existe |

Columnas estándar y de posintegration que sí existen (200 OK):

- `C_POS`: `C_DocType_ID`, `C_DocTypeRefund_ID`, `POS_Discount_Charge_ID`,
  `C_BPartnerCashTrx_ID`, `CDS_YappyConf_ID`.
- `C_DocType.C_DocTypeInvoice_ID` y `DocSubTypeSO`.
- `AD_OrgInfo.TaxID` y `C_Location_ID`.
- `M_PriceList.IsTaxIncluded`.
- `C_InvoiceTax`, vía `$expand` desde `C_Invoice`, con `TaxBaseAmt`, `TaxAmt` e `IsTaxIncluded`.
- `C_Currency` CLP: `StdPrecision = 0`, `CurSymbol = "Ch$"`.
- `C_BPartner.TaxIdDigit` y `LCO_TaxIdType_ID`.

Lo de Panamá no existe en el servidor de Chile:

- Tablas `FE_PAC_Config`, `FE_PAC` y `FE_InvoiceResponseLog` → 404.
- Proceso `factelecsyncinvoice` → 404.
- Columnas `C_BPartner.dv`, `C_BPartner.TipoClienteFE` y `AD_OrgInfo.dv` → 400.

Corrección a lo que se suponía: **`CDS_DTE_Configuration` no guarda ni el RUT ni la razón
social.** Según `EncabezadoBuilder.java`, el plugin arma el emisor así:

| Dato del emisor | Fuente |
|---|---|
| RUT | `AD_OrgInfo.TaxID` |
| Razón social | `AD_Org.Name`, truncado a 40 caracteres |
| Giro | `CDS_DTE_Configuration.EconomicActivity` |
| Actecos | `CDS_DTE_Configuration.Acteco1..4` |
| Dirección, comuna y ciudad | `C_Location` de `AD_OrgInfo`: `Address1`, `Address3` (comuna, obligatoria) y `City` |

La configuración se busca por la `AD_Org_ID` de la factura y, si no hay, por la org `0`.

Comportamiento del REST verificado que condiciona el diseño: si una consulta incluye en
`$select`/`$expand` una columna o tabla que no existe, **falla la consulta completa**
(400/404). Por eso nunca se deben mezclar campos SII en las consultas existentes.

### Datos de GardenWorld relevantes para probar

- C_POS 100 → `C_DocType_ID` 135 "POS Order" (`WR`) → `C_DocTypeInvoice_ID` 117 "AR Invoice
  Indirect". No tiene tipo de devolución, cargo de descuento ni socio "consumidor final".
- La lista de precios 101 "Standard" está en USD con `IsTaxIncluded = false`. Una boleta
  necesita precios con IVA incluido.
- Impuestos: no hay IVA 19 %. Sí hay "Exempt" (109, `IsTaxExempt`).
- `LCO_TaxIdType` no tiene registros en GardenWorld.

---

## 1. Inventario de dependencias de la FE de Panamá

### 1.1 Capa API

| Archivo | Qué hay |
|---|---|
| `lib/API/fe.api.dart` | `feReferenceId`, `selectFEConfig`, `FESession`, `loadFESession()`, que lee `FE_PAC_Config` y `FE_PAC` |
| `lib/API/endpoint.dart:10-11` | `EndPoints.fePACConfig`, `EndPoints.fePAC` |
| `lib/API/endpoint.dart:213-214` | `Processes.syncFE` → `factelecsyncinvoice` |
| `lib/API/lpa_config.dart` | `TipoClienteFE` (Contribuyente, Consumidor Final, Gobierno, Extranjero) |

### 1.2 Sesión, login y debug

| Archivo | Qué hay |
|---|---|
| `lib/views/Auth/auth_funtions.dart:18` | `FESession.reset()` en `handle401` |
| `lib/views/Auth/auth_funtions.dart:204` | `loadFESession()` en cada login |
| `lib/views/Auth/config_view.dart:211` | `FESession.reset()` |
| `lib/shared/custom_app_menu.dart:216` | `FESession.reset()` al cerrar sesión |
| `lib/views/Home/settings/degub_view.dart:401-408` | Filas `hasFEConfig`, `FE_PAC_Config_ID`, `FE_PAC_ID`, `FE_LegalName`, `FE_Resolution`, etc. |

### 1.3 Impresión (`lib/views/Home/order/my_order_print_generator.dart`)

| Líneas | Qué hay |
|---|---|
| 19 | `hasPrintableFE()`: depende de `FESession` y de la URL del QR |
| 78-79, 222-223, 486-487 | Encabezado `RUC:` / `DV:` (ticket regalo, carta y POS) |
| 153-353 | `generateOrderTicket`: logo `dgi.png`, título "Comprobante Auxiliar de Factura Electrónica", QR, bloque FE con protocolo, URL `dgi-fep.mef.gob.pa` y CUFE; moneda `B/.` (159) |
| 356-407 | `fetchElectronicInvoiceInfo`: `C_Invoice?$expand=FE_InvoiceResponseLog` con `FE_ResponseCode`, `FE_ResponseMessage`, `FE_ResponseCUFE`, `FE_FiscalInvoiceNumber`, `FE_NroProtocoloAutorizacion` y `FE_ResponseQR` |
| 409-670 | `generatePOSTicket`: igual que el anterior más `buildPACFooter`; `B/.` (427), "Neto sin ITBMS" e `ITBMS` (603-606); impuesto recalculado como `neto × tasa` (supone precios sin impuesto) |
| 695-721 | `buildPACFooter`: leyenda del PAC (RUC y resolución del proveedor autorizado) |
| 723-727 | `electronicInvoiceCUFE` |

### 1.4 Detalle de orden y proceso de sincronización

| Archivo | Qué hay |
|---|---|
| `lib/views/Home/order/my_order_detail.dart:167` | `_syncFEConfirmation` |
| `lib/views/Home/order/my_order_detail.dart:260` | `feFuture = fetchElectronicInvoiceInfo(...)` |
| `lib/views/Home/order/my_order_detail.dart:919-1000` | `syncFE()`, QR en pantalla y botón "Reintentar FE" |
| `lib/views/Home/order/my_order_detail.dart:705` | `RUC:` en la vista previa |
| `lib/views/Home/order/order_funtions.dart:908-939` | `syncFEProcess()`: POST a `factelecsyncinvoice` con `C_Invoice_ID` |

### 1.5 Otros elementos de Panamá fuera de la FE, pero que afectan a la boleta o a Chile

| Archivo | Qué hay |
|---|---|
| `lib/views/Home/order/my_order.dart:983` | `B/.` |
| `lib/views/Home/report/close_cash_print_carta_funtions.dart:14, 97-98` | `B/.`, `RUC:`, `DV:` |
| `lib/views/Home/report/close_cash_print_pos_funtions.dart:14, 65-66` | `B/.`, `RUC:`, `DV:` |
| `lib/views/Home/invoice/invoice_payment_print_generator.dart:25-26` | `RUC:`, `DV:` (recibo de pago a facturas) |
| `lib/views/Auth/auth_funtions.dart:274` | `POSPrinter.headerDV = record['dv']` (lee `AD_OrgInfo.dv`) |
| `lib/views/Home/settings/org_settings_card.dart:153, 479, 512, 674` y `settings_funtions.dart:213, 333, 383` | Campo `AD_OrgInfo.dv`, que **no existe en Chile** |
| `lib/views/Home/bpartner/bpartner_repository.dart:15` | `$select` con `dv` y `TipoClienteFE`. **Hoy la sincronización de clientes falla en Chile** (verificado: `400 dv is not a valid column of table C_BPartner`) |
| `lib/views/Home/bpartner/bpartner_funtions.dart:37, 41, 71, 188, 244` | Envía `dv` y `TipoClienteFE` al crear o editar clientes |
| `bpartner_new.dart:35, 201`, `bpartner_details.dart:41, 55-57, 156, 258`, `bpartner_view.dart:162-163` | UI de tipo de cliente y DV |
| `assets/img/dgi.png` | Logo de la DGI |
| `test/fe_print_test.dart` | Pruebas de `loadFESession`, CUFE, PAC y tickets con FE |

### 1.6 Textos en `lib/localization/app_locale.dart`

Claves de Panamá (es y en):

- `ticketUsingCUFE`
- `pacResolutionDate`, `pacResolutionNumber`, `pacQualifiedProvider`, `pacTaxId`,
  `pacValidatedBy`, `pacValidationLegend`
- `ticketElectronicInvoiceAuxiliaryTitle`, `ticketElectronicInvoiceTitle`,
  `ticketInvoiceAccessKeyConsultation`, `ticketAuthorizationProtocolLabel`,
  `ticketScanInvoiceQRCode`, `ticketNetBeforeITBMSLabel`
- `syncFETitle`, `syncFEBody`, `retryFE`, `electronicBill`
- `customerType`, `dv`
- `identificationNumber` y `printerTaxId`: dicen "RUC"
- `printerDv`

Claves **sin uso** en el código: `ticketElectronicInvoiceNumberLabel` y
`ticketElectronicInvoiceQRCodeLabel`.

---

## 2. Propuesta: capa fiscal Chile aislada en `lib/API/sii/`

En CHL se **elimina** la FE de Panamá (secciones 1.1 a 1.4 y 1.6) y se reemplaza por esta capa.
Solo esta capa conoce nombres del plugin SII.

```
lib/API/sii/
  sii_fields.dart        // ÚNICO archivo con nombres de tablas, columnas, procesos y códigos del plugin
  sii_capabilities.dart  // detecta qué partes del plugin existen en el servidor
  sii_session.dart       // datos del emisor y tipo de DTE del POS, cargados al login (reemplaza FESession)
  sii_document.dart      // estado SII de una factura: folio, TED, último log
  sii_api.dart           // consultas REST, siempre separadas de las consultas estándar
```

### 2.1 `sii_fields.dart` (constantes)

Boceto ilustrativo; los nombres salen de la sección 0.

```dart
class SiiTables {
  static const docReferenceType = 'CDS_DTE_DocReferenceType';
  static const configuration    = 'CDS_DTE_Configuration';
  static const receptionLog     = 'CDS_DTE_ReceptionLog';
}

class SiiColumns {
  // Columnas agregadas a tablas estándar
  static const invoiceFolio   = 'DTE_Folio';                    // C_Invoice
  static const docTypeDteRef  = 'CDS_DTE_DocReferenceType_ID';  // C_DocType
  static const docTypeSendXml = 'CDS_DTE_SendXML';              // C_DocType

  // CDS_DTE_DocReferenceType
  static const dteCode = 'Value';

  // CDS_DTE_Configuration
  static const cfgGiro           = 'EconomicActivity';
  static const cfgActecos        = ['Acteco1', 'Acteco2', 'Acteco3', 'Acteco4'];
  static const cfgResolutionNo   = 'NroResol';
  static const cfgResolutionDate = 'ResolutionDate';

  // CDS_DTE_ReceptionLog
  static const logInvoice   = 'C_Invoice_ID';
  static const logStatus    = 'DTE_STATUS';
  static const logTrackId   = 'DTE_TRACKID';
  static const logError     = 'DTE_ERROR';
  static const logTimestamp = 'DTE_TIMESTAMP';
}

/// Dónde está el TED (timbre): último CDS_DTE_ReceptionLog de la factura.
/// Confirmar con el desarrollador del plugin (P2).
class SiiTed {
  static const String table = 'CDS_DTE_ReceptionLog';
  static const String column = 'XMLTED';
  static const String invoiceLink = 'C_Invoice_ID';
  static const String newestFirst = 'Created desc';
}

class SiiProcesses {
  static const sendDte = 'siisenddte'; // SIN VERIFICAR por REST
}

class SiiDteCodes {
  static const boleta       = '39';
  static const boletaExenta = '41';
}

class SiiPrintConfig {
  static const pollDelays = [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 3), Duration(seconds: 4)];
}
```

`SiiTed` guarda la tabla, la columna y el criterio para elegir el registro. Si el otro
desarrollador mueve el TED, por ejemplo a una columna de `C_Invoice`, basta con cambiar las
constantes.

### 2.2 Funcionar sin el plugin (avisar, no romper)

- **Sondeo al login** (`sii_capabilities.dart`), tolerante a errores, con resultado en
  `SiiCapabilities`:
  - `GET models/CDS_DTE_DocReferenceType?$top=1` → `docRefTypes` (404 = falta).
  - `GET models/C_DocType?$top=1&$select=CDS_DTE_DocReferenceType_ID` → `docTypeLink` (400 = falta).
  - `GET models/C_Invoice?$top=1&$select=DTE_Folio` → `folio`.
  - `GET models/CDS_DTE_ReceptionLog?$top=1` → `receptionLog`.
  - `GET models/<SiiTed.table>?$top=1&$select=<SiiTed.column>` → `ted`.
  - `GET models/CDS_DTE_Configuration?$top=1` → `configuration`.
- **Nunca** se agregan columnas o tablas SII a las consultas existentes (`fetchOrderById`,
  `fetchOrdersPage`, etc.). La capa SII hace sus propias consultas, y solo si la capacidad
  correspondiente existe.
- Si falta algo, la venta funciona igual: se completa la orden y se imprime un **comprobante
  interno** (sección 5), con un aviso visible: "Facturación electrónica SII no disponible en
  este servidor". Ese aviso también aparece en `degub_view.dart`, que reemplaza las filas
  `FE_*` por las capacidades SII.
- Todo error de la capa SII se registra con `CurrentLogMessage.add(..., tag: 'SII')` y no
  lanza excepciones hacia la UI.

### 2.3 `SiiSession` (reemplaza `FESession`)

Se carga después de `_loadPOSData`, en el mismo lugar donde hoy se llama `loadFESession()`, y
se limpia donde hoy está `FESession.reset()`. Contiene:

- **Emisor**:
  - RUT: `AD_OrgInfo.TaxID` de `Token.organitation` (ya se carga para `POSPrinter`).
  - Razón social: `AD_Org.Name`. **Hoy el ticket usa el nombre del tenant**
    (`AD_Client_ID.identifier`, `auth_funtions.dart:269`), así que hay que alinearlo con lo que
    envía el plugin.
  - Dirección: `Address1`, `Address3` (comuna) y `City`.
  - Si `configuration` existe: giro, actecos, `NroResol` y `ResolutionDate`. Se elige la
    configuración de la org o, si no hay, la de la org 0, igual que el plugin y que el
    `selectFEConfig` actual.
- **Tipo de DTE del POS**: `posDteCode` (`'39'`, `'41'` o `null`), según la sección 3.2.

---

## 3. Flujo de venta

### 3.1 Configuración en iDempiere (sin código en Prim)

1. Crear dos tipos de documento de factura (`DocBaseType ARI`):
   - "Boleta Electrónica" con `CDS_DTE_DocReferenceType_ID` → 39 y `CDS_DTE_SendXML = Y`.
   - "Boleta Exenta Electrónica" → 41.
2. Usar como tipo de orden del POS uno con `DocSubTypeSO = WR` (POS Order) cuyo
   `C_DocTypeInvoice_ID` apunte a la boleta. Al completar la orden, iDempiere genera la
   factura con ese tipo; el plugin (`InvoiceEvent.afterComplete`) la envía al SII y asigna el
   folio desde `CDS_DTE_Folio` (CAF). Además, **sobrescribe `DocumentNo` con el folio**.
3. `C_POS.C_DocType_ID` → esa orden WR.
4. Lista de precios del POS con `IsTaxIncluded = Y` y en CLP. Impuestos IVA 19 % y Exento.
5. Datos del emisor:
   - `AD_OrgInfo.TaxID` con el RUT.
   - `C_Location.Address3` con la comuna. El plugin falla si está vacía.
   - `CDS_DTE_Configuration` de la org.
   - CAF de certificación para 39 y 41.

### 3.2 Cómo lo resuelve el POS

- **Sin cambios** en la elección del tipo de orden: Prim ya envía
  `C_DocTypeTarget_ID = POS.docTypeID`, que viene de `C_POS.C_DocType_ID`
  (`order_funtions.dart`, `postInvoice`).
- **Nuevo, solo de lectura**: al login, `SiiSession` resuelve la cadena
  `C_DocType(POS.docTypeID).C_DocTypeInvoice_ID → C_DocType.CDS_DTE_DocReferenceType_ID → CDS_DTE_DocReferenceType.Value`
  y guarda `posDteCode`. Se hace con consultas separadas, protegidas por `SiiCapabilities`.
  - Si el plugin existe pero `posDteCode == null` → aviso: "Este POS no emite boletas
    electrónicas; revise el tipo de documento".
  - Si es `33`, `34` u otro código → aviso: "El POS está configurado para facturas, no
    boletas".
- **39 o 41**:
  - Recomendado: 39 por defecto (una boleta 39 puede llevar líneas exentas).
  - Para ventas 100 % exentas, pedir al desarrollador del plugin un cambio automático de 39 a
    41, análogo al que ya existe de 33 a 34 (`SiiGenerateDTEXML.getTipoDTE`).
  - Alternativa sin tocar el plugin: un C_POS dedicado con su propia orden WR → boleta 41.
  - **No** decidirlo en Prim.
- **Receptor**: la boleta va a consumidor final por defecto, con
  `C_POS.C_BPartnerCashTrx_ID` como socio genérico y `TaxID = 66666666-6`. El POS 100 hoy no
  lo tiene; hay que configurarlo. Todo cliente que reciba un DTE necesita el RUT completo en
  `TaxID` (`12345678-9`); si no lo tiene, el plugin falla al generar el XML.
- **Después de vender**: igual que hoy, `fetchOrderById`. Luego se identifica la factura de la
  orden (la que no tiene `RelatedInvoice_ID`; la lógica ya está en
  `fetchElectronicInvoiceInfo`) y `sii_api` consulta su estado SII.
- **Montos**: con `IsTaxIncluded = Y`, `LineNetAmt` ya incluye el IVA. El ticket debe dejar de
  calcular `neto × tasa` y usar `C_InvoiceTax` (`TaxBaseAmt`, `TaxAmt`, `IsTaxIncluded`), que
  se consulta vía `$expand` desde `C_Invoice` (verificado).
- **Tiempos**: según el código, el plugin envía al SII de forma **síncrona** dentro de la
  completación de la factura (`afterComplete` → `SiiSendDTE`). La respuesta de
  `windows/sales-order` puede tardar más, así que conviene revisar los timeouts.
- **Fuera de alcance de este plan**:
  - Devoluciones: nota de crédito 61 que referencia la boleta (el plugin crea
    `CDS_DTE_Reference` a partir de `RelatedInvoice_ID`).
  - Factura 33 desde el POS.

---

## 4. Ticket de boleta (`generatePOSTicket`, rollo de 75 mm)

Se reescribe el ticket POS para Chile.

**Se elimina**: logo DGI, QR, CUFE, URL DGI, pie del PAC, `RUC:`/`DV:`, `ITBMS` y `B/.`.

**Moneda**: se formatea con la precisión de la moneda de la lista de precios (CLP = 0
decimales) y separador de miles chileno. Se imprime `$`; el `CurSymbol` de CLP es "Ch$", así
que el símbolo va en una constante de configuración.

| Elemento | Fuente | Verificado por REST |
|---|---|---|
| Razón social | `AD_Org.Name` (igual que el plugin) | ✔ (tabla estándar) |
| RUT emisor (formato `12.345.678-9`) | `AD_OrgInfo.TaxID` | ✔ |
| Giro | `CDS_DTE_Configuration.EconomicActivity` | ✘ plugin no instalado |
| Dirección, comuna y ciudad | `AD_OrgInfo.C_Location_ID` → `Address1`, `Address3`, `City` | ✔ |
| Tipo de documento | Texto fijo por código: 39 "BOLETA ELECTRÓNICA", 41 "BOLETA NO AFECTA O EXENTA ELECTRÓNICA" (nuevas claves en `app_locale`) | — |
| Folio (`N° …`) | `C_Invoice.DTE_Folio` | ✘ |
| Fecha de emisión | `C_Invoice.DateInvoiced` | ✔ (estándar) |
| Detalle | Líneas: cantidad, descripción y total con IVA | ✔ |
| Totales | 39: Total, más Neto e IVA (19 %) contenidos según `C_InvoiceTax`, y Exento si hay líneas exentas. 41: Total exento | ✔ `C_InvoiceTax` |
| Timbre PDF417 | TED de `CDS_DTE_ReceptionLog.XMLTED`, último log de la factura | ✘ plugin no instalado |
| Leyendas bajo el timbre | "Timbre Electrónico SII", "Res. N° {NroResol} de {año de ResolutionDate}", "Verifique documento: www.sii.cl" | `NroResol`/`ResolutionDate` ✘ |
| Pago, vuelto, atendido por, `Header1-4` y `Footer1-4` de `CDS_POSPrinterConfig` | Se mantienen | ✔ |

Notas técnicas del timbre:

- `pdf` 3.12.0 y `barcode` 2.2.9, que son las versiones de `pubspec.lock`, traen
  `pw.BarcodeWidget.fromBytes` y `Barcode.pdf417(securityLevel: Pdf417SecurityLevel.level5)`.
  No hace falta otra dependencia.
- El TED se codifica como bytes **ISO-8859-1** (`latin1.encode`), no como `String`/UTF-8.
- Validar contra el instructivo vigente del SII el nivel de corrección (5) y el tamaño
  impreso (entre 2×5 cm y 4×9 cm).
- Validar con contabilidad si es obligatorio mostrar el IVA contenido. La propuesta es
  mostrarlo siempre en la 39.

Sin timbre o sin folio, **no** se imprime nada que parezca una boleta (sección 5).

El ticket carta (`generateOrderTicket`) y los de cierre de caja solo necesitan quitar lo de
Panamá (`RUC`/`DV`/`B/.`). No forman parte de la boleta.

---

## 5. Si el folio o el TED no han llegado al imprimir

Estados en `sii_document.dart` (`SiiDocStatus`):

| Estado | Condición |
|---|---|
| `notAvailable` | Faltan capacidades del plugin |
| `notElectronic` | `posDteCode == null` |
| `pendingFolio` | Sin `DTE_Folio` |
| `pendingTed` | Con folio, pero sin `CDS_DTE_ReceptionLog` con `XMLTED` para la factura |
| `ready` | Folio y TED disponibles |
| `rejected` | El último `CDS_DTE_ReceptionLog` trae `DTE_ERROR` o un `DTE_STATUS` de rechazo. Los códigos exactos de `DTE_STATUS` se confirman con el desarrollador del plugin |

Flujo después de vender (`my_order_new.dart`, donde hoy se pregunta si imprimir):

1. Consultar el estado SII de la factura con reintentos cortos (`SiiPrintConfig.pollDelays`,
   unos 10 s en total) y un indicador "Obteniendo folio y timbre…".
2. `ready` → imprimir la boleta completa.
3. Si sigue en otro estado, mostrar un diálogo con:
   - **Reintentar**: vuelve a consultar.
   - **Imprimir comprobante provisorio**: ticket con el detalle y el total, sin folio ni
     timbre, con la leyenda **"DOCUMENTO NO VÁLIDO COMO BOLETA — pendiente de timbre
     electrónico"**.
   - **Más tarde**.
   - En `notAvailable`/`notElectronic` el diálogo explica la causa y solo ofrece el
     comprobante provisorio.
4. Registrar la venta como **"boleta pendiente de impresión"** en Hive (id de orden, id de
   factura, fecha), como `HeldTicketStore`/`OrderHistoryRepository`.
5. En el historial y el detalle de la orden, reemplazar el bloque FE de Panamá
   (`my_order_detail.dart:919-1000`) por:
   - insignia "Boleta pendiente";
   - folio y estado SII del último `CDS_DTE_ReceptionLog` (`DTE_STATUS`, `DTE_TRACKID`,
     `DTE_ERROR`);
   - botón **"Reimprimir boleta"**, que vuelve a consultar e imprime cuando el estado es
     `ready`.
6. **Reintentar el envío al SII**: reemplaza `syncFEProcess`. Hace
   `POST processes/siisenddte` con `C_Invoice_ID`, con el mismo patrón que hoy. Se habilita
   **solo cuando el desarrollador del plugin confirme**:
   - el slug y los parámetros;
   - que es seguro repetirlo. En la copia local, `SiiGenerateDTEXML` solo pide un folio
     nuevo si `DTE_Folio` está vacío, así que no debería gastar folios.
7. Decisión de negocio pendiente: qué hacer si el timbre no llega nunca (contingencia). Prim
   solo avisa y deja la venta pendiente.

---

## 6. Orden de trabajo propuesto

| Fase | Contenido | Depende del plugin |
|---|---|---|
| F0 | Arreglar lo que hoy rompe en Chile: quitar `dv` y `TipoClienteFE` de `bpartner_repository.dart` y de los POST/PUT de clientes; quitar `AD_OrgInfo.dv` de ajustes. El RUT se guarda completo en `TaxID` (`12345678-9`, sin puntos), normalizado y validado en Prim | No |
| F1 | `lib/API/sii/` con constantes, capacidades y `SiiSession`. Quitar `fe.api.dart`, `lpa_config.dart`, endpoints FE y filas FE del debug | No |
| F2 | Ticket POS chileno: emisor, CLP, montos desde `C_InvoiceTax`; comprobante provisorio | No (folio/TED opcionales) |
| F3 | Estados, reintentos, pendientes en Hive y reimpresión | Parcial |
| F4 | Timbre PDF417 desde `CDS_DTE_ReceptionLog.XMLTED` | Sí |
| F5 | Reintento de envío y estado del log en el detalle | Sí |
| Pruebas | Reemplazar `test/fe_print_test.dart` por pruebas de la capa SII con `MockClient`: plugin ausente (404/400), sin folio, con folio sin TED, completo, rechazado; y pruebas del ticket | — |

---

## 7. Preguntas abiertas

**Para el desarrollador del plugin:**

- **P1.** ¿El plugin soporta 39/41? La copia local solo tiene lógica explícita para 33/34, y
  envía con `EnvioDTE` por el servicio de facturas (`DTEUpload`). No hay clases `EnvioBOLETA`,
  y los stubs `cl.sii.sdi.oia.comprobanteboleta` no se usan.
- **P2.** Confirmar que el TED seguirá en `CDS_DTE_ReceptionLog.XMLTED` (último log por
  `C_Invoice_ID`). Así lo hace hoy el código.
- **P3.** El bundle es 10.0.0 (rama `10.MGM`) y el servidor local es iDempiere 13. ¿Hay versión
  para 13? Sin ella no se puede verificar nada por REST.
- **P4.** ¿Implementará el cambio automático de 39 a 41 para ventas 100 % exentas?
- **P5.** ¿Cuáles son los valores posibles de `DTE_STATUS`, cuál es el slug REST de `SiiSendDTE`
  y qué parámetros recibe?

**Para Moisés:**

- **P6.** ~~¿`TaxIdDigit` o `dv`?~~ **Resuelta**: ninguno de los dos. El RUT va completo en
  `C_BPartner.TaxID`.
- **P7.** ¿Qué datos de prueba se cargan en GardenWorld (RUT, comuna, IVA 19 %, lista de precios
  CLP con IVA incluido, CAF de certificación)? ¿Y qué contingencia se define si no llega el
  timbre?

---

## Anexo A. Cómo repetir la verificación

Con un token de la org 12 (`POST /api/v1/auth/tokens` con `parameters`), todas estas consultas
deben responder **200** cuando el plugin esté instalado:

```
GET /api/v1/models/CDS_DTE_DocReferenceType?$select=Value,Name
GET /api/v1/models/CDS_DTE_Configuration?$select=EconomicActivity,Acteco1,NroResol,ResolutionDate
GET /api/v1/models/CDS_DTE_ReceptionLog?$top=1&$select=C_Invoice_ID,DTE_STATUS,DTE_TRACKID,DTE_ERROR,DTE_TIMESTAMP
GET /api/v1/models/C_Invoice?$top=1&$select=DTE_Folio
GET /api/v1/models/C_DocType?$top=1&$select=CDS_DTE_DocReferenceType_ID,CDS_DTE_SendXML
GET /api/v1/processes/siisenddte
```

Resultado del 2026-12-08: todas devolvieron 404 o 400.
