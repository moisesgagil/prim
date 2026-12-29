# Plan: Panamá y Chile en la rama Global

Fecha: 2026-12-23 · Estado: **etapa 1 terminada (1a: tests; 1b: módulo de Panamá en `lib/country/`), 1b en revisión**.
Las rutas y líneas de la sección 3 son las de antes de la 1b. La interfaz real está en `lib/country/country_module.dart`.

## 1. Resumen

- `Global` es hoy idéntica a `LPA` (`git diff LPA Global` no da diferencias).
- `LPA` y `CHL-2` se separaron el 24-11-2026 (`83f950e`). Desde ahí `LPA` cambió 47 archivos y
  `CHL-2` 50; **14 los cambiaron las dos**. `CHL-2` ya contiene todo `CHL`.
- Propuesta: un módulo por país detrás de una interfaz común. Primero se mueve Panamá sin cambiar
  su comportamiento y al final se agrega Chile.
- Decisiones de Moisés (2026-12-23), detalle en la sección 7: **D1** sí a ambas; **D2** sí, en la etapa 2;
  **D3** mantener el cálculo actual hasta comparar órdenes reales; **D4** Moisés pasa los datos antes de
  la etapa 2; **D5** sí; **D6** "Número".
- La etapa 1 va en dos partes: **1a**, tests que fijan Panamá sin mover código (`test/panama/`); **1b**,
  mover el código sin modificar esos tests. Si uno falla, se corrige el código.

Tres hallazgos cambian el alcance de lo previsto:

1. **Guardar el diálogo de servidor borra las ventas en espera.** `login_view.dart:147` hace
   `prefs.clear()`, que elimina todo SharedPreferences: ventas en espera, favoritos, filtros y,
   en Chile, las boletas pendientes. Pasa aunque no se cambie nada. Se corrige en la etapa 3.
2. **La pantalla de venta suma el impuesto aunque el precio ya lo incluya.** Ni `LPA` ni `CHL-2`
   leen `M_PriceList.IsTaxIncluded`. Con la lista "Chile CLP", un producto de $19.000 se muestra
   y se cobra como $22.610, mientras iDempiere registra $19.000. Sale de leer el código y las órdenes del servidor; falta verlo en el simulador.
3. **Chile está incompleto también en `CHL-2`.** Ticket carta, ticket regalo, recibos de facturas y
   cierre de caja siguen imprimiendo `RUC` y/o `B/.` (sección 3.4).

## 2. Qué se verificó

Base antes de empezar: `flutter analyze` sin problemas; `flutter test`, 62 aprobados y 5 omitidos.
Con `TZ=America/Panama` corren los 67 y pasan.

Consultas de solo lectura al iDempiere local (2026-12-23, GardenWorld, org 12, C_POS 100):

| Qué | Resultado |
|---|---|
| Lista de precios del POS | "Chile CLP", `IsTaxIncluded = true`, `PricePrecision = 0` |
| `M_PriceList` con `$expand=C_Currency_ID($select=ISO_Code,CurSymbol,StdPrecision)` | Funciona (200) |
| Símbolos | CLP `Ch$` (0 decimales), PAB **`B`** (2), USD `$` (2) |
| `$expand` de `C_OrderTax` con `C_Tax_ID` anidado | Funciona. Orden 80012: base 15.966 + IVA 3.034 = 19.000 |
| `AD_OrgInfo?$expand=C_Location_ID` (ya se pide en el login) | Trae `C_Country_ID` con `id` e `identifier` |
| País anidado dentro de `C_Location_ID` | **400**: no se puede expandir un segundo nivel. `CountryCode` (`CL`/`PA`) requiere leer `C_Country/<id>` |
| `FE_PAC*`, `FE_InvoiceResponseLog`, `factelecsyncinvoice` | 404 |
| `FE_tipoDocumento`, `C_BPartner.dv`, `TipoClienteFE`, `AD_OrgInfo.dv` | 400 |
| `CDS_DTE_*`, `DTE_Folio` | 404 / 400: el plugin SII sigue sin instalarse |

**No verificado:** nada contra un servidor de Panamá. No sé qué moneda (PAB o USD), símbolo,
`IsTaxIncluded` ni `IsDocumentLevel` usan sus listas e impuestos reales.

## 3. Inventario de diferencias

### 3.1 Solo Panamá: pasa a su módulo

| Tema | Dónde está | Si se ejecuta en Chile |
|---|---|---|
| Sesión PAC | `lib/API/fe.api.dart`; se carga en `auth_funtions.dart:204` y se limpia en `auth_funtions.dart`, `config_view.dart` y `custom_app_menu.dart` | 404; se atrapa |
| `TipoClienteFE` y `dv` del cliente | `lpa_config.dart` y `bpartner/` (`_repository`, `_funtions`, `_new`, `_details`, `_view`) | **400: no carga ningún cliente** |
| `FE_tipoDocumento` en un `$select` | `auth_funtions.dart:636` (login sin POS) | **400: lista de tipos de documento vacía** |
| `FE_tipoDocumento` leído de la respuesta | `auth_funtions.dart:424-471`, `order_funtions.dart:435, 821`, `pos.api.dart` | Inofensivo: queda en `null` |
| Consulta FE, CUFE, QR, DGI, pie del PAC, ITBMS | `my_order_print_generator.dart` | 404 en cada ticket |
| Sincronizar FE y QR en pantalla | `my_order_detail.dart:167, 260, 919-1000`; `order_funtions.dart:951` | 404 |
| `dv` de la organización | `settings_funtions.dart:213, 383`, `org_settings_card.dart`, `POSPrinter.headerDV` | Por probar: probable error al guardar si se llena el campo |
| Filas FE de la vista de debug | `degub_view.dart:401-408` | Vacías |
| Logo DGI | `assets/img/dgi.png` (borrado en `CHL-2`) | — |

`settings/`, `degub_view.dart` y los encabezados `RUC`/`DV` no estaban en la lista de la etapa 1;
propongo incluirlos.

### 3.2 Solo Chile (`CHL-2`): se porta en la etapa 4

| Tema | Archivos |
|---|---|
| Capa SII | `lib/API/sii/` (5 archivos) y `EndPoints.model()` |
| RUT | `rut.dart`, `rut_field.dart` y `errorText` en `custom_textfield.dart` |
| Boleta | `boleta_ticket.dart`, `boleta_print_flow.dart`, `pending_boleta_store.dart`, `sii_status_card.dart` |
| Impuestos en la orden | `$expand` de `C_OrderTax` y `C_InvoiceTax` en `order_funtions.dart` |
| Interfaz | Etiqueta "Boleta pendiente" en el historial y tarjeta SII en el detalle |
| Tests | 7 archivos nuevos, 63 tests. `format_date_test.dart` ya es igual en las dos ramas |
| Documento | `docs/plan-boletas.md` |

`clp.dart` no se porta: lo reemplaza el formateador de la etapa 2.

### 3.3 Mejoras de LPA que CHL-2 no tiene: se conservan

`SaleTrace` y monitoreo, aviso de orden no confirmada, favoritos compartidos, caché de escritorio
y diagnóstico de inicio, cierre de caja con fecha del servidor, y omisión de `DateOrdered`/`DateTrx`.

### 3.4 Archivos que cambiaron las dos ramas

| Archivo | Qué hacer |
|---|---|
| `my_order_new.dart` | Conservar el control de orden no confirmada de `LPA`; dentro, imprimir por el módulo |
| `my_order_print_generator.dart` | El ticket POS se separa por país; carta y regalo comparten base |
| `order_funtions.dart` | Base `LPA`; el módulo aporta su parte del `$expand` |
| `auth_funtions.dart` | Base `LPA`. Panamá carga la FE **antes** de los datos del POS; Chile el SII **después**, porque necesita `POS.docTypeID` |
| `app_locale.dart` | Unir claves. Chocan `identificationNumber` (es/en) y `printerTaxId` (es) por RUC/RUT, y `ticketReceiptNumberLabel` ("Número" en `LPA`, "Recibo" en `CHL-2`) |
| `format_date.dart` | **Sin conflicto real**: el código es igual, solo cambian comentarios. Queda el de `LPA` |
| `endpoint`, `pos.api`, `custom_app_menu`, `config_view`, `bpartner_repository`, `my_order`, `close_cash_print_pos` | Base `LPA` más llamadas al módulo |

Pendiente también en `CHL-2`:

- `RUC` fijo: `my_order_print_generator.dart` (regalo y carta), los dos cierres de caja,
  `invoice_payment_print_generator.dart`, `invoice_details.dart`.
- `B/.` fijo: ticket carta, cierres, `my_order.dart`, `invoice_details.dart` y
  `invoice_payment_print_generator.dart`.
- El detalle de la orden recalcula `neto × tasa`: con IVA incluido muestra un impuesto falso.
- La búsqueda de clientes en facturas dice "Cédula" (`invoice_new.dart:463`).

### 3.5 Moneda y redondeo

Además de los archivos que nombra la etapa 2, hay montos fijos en:

- **`$` con 2 decimales:** `invoice_new.dart` (unos 15), `held_ticket_page.dart`,
  `my_order_detail.dart`.
- **`B/.`:** `my_order.dart:985`, `invoice_details.dart`, `invoice_payment_print_generator.dart`.

Redondeos a 2 decimales que llegan al servidor:

- `_r2` y `r2local` en `my_order_new.dart` (precio, descuento, pago, vuelto).
- `_roundMoney` y `_moneyToCents` en `invoice_funtions.dart` (pagos de facturas).
- `_baseDiscountForGross`, que busca la base del descuento centavo a centavo.

Cuidado: `_r2` también redondea **cantidades y porcentajes**. Esos siguen con 2 decimales en los
dos países; solo los montos usan la precisión de la moneda.

`CurSymbol` no sirve para imprimir **en ninguno de los dos países**: PAB trae `B` y Panamá imprime
`B/.`. El símbolo impreso lo define el módulo; de iDempiere se toman los decimales.

### 3.6 Datos guardados en el equipo

| Dato | Se separa por | Acción |
|---|---|---|
| Clientes e historial (`bpartner_cache_v1`, `order_history_cache_v1`) | Solo `AD_Client_ID` | Agregar servidor y localización |
| Productos y favoritos | Servidor + cliente | Sin cambios |
| Ventas en espera | Servidor, cliente, rol, usuario, org y POS | Sin cambios en la clave |
| Boletas pendientes (Chile) | Servidor, cliente, org y POS | Sin cambios en la clave |

La clave de ventas en espera y boletas **no debe cambiar**: cambiarla dejaría de encontrar las ya
guardadas.

## 4. Interfaz propuesta

Carpeta `lib/country/`, para no confundirla con `lib/localization/` (idiomas).

```
lib/country/
  country_module.dart     interfaz, módulo activo y registro
  money.dart              único formateador y redondeo de montos (etapa 2)
  panama/                 FE/PAC, RUC + DV, TipoClienteFE, tickets
  chile/                  SII, RUT, boletas (etapa 4)
```

```dart
abstract class CountryModule {
  static CountryModule current = PanamaModule(); // equipos sin valor guardado

  String get code;                       // 'PA' | 'CL', igual a C_Country.CountryCode
  MoneyStyle get moneyStyle;             // símbolo impreso y separadores
  Map<String, String> texts(String lang); // solo los textos que difieren

  // Sesión
  Future<void> onAuthenticated();        // Panamá: FE_PAC
  Future<void> onPosLoaded();            // Chile: SII
  void resetSession();

  // Consultas: cada país agrega solo columnas propias
  List<String> get partnerColumns;       // Panamá: dv, TipoClienteFE
  List<String> get docTypeColumns;       // Panamá: FE_tipoDocumento
  List<String> get orderExpands;         // Chile: C_OrderTax, C_InvoiceTax

  // Identificación fiscal: cliente y organización
  FiscalForm partnerForm(Map? partner);  // campos, validación, payload y caché
  FiscalForm organizationForm(Map settings);
  List<String> issuerLines();            // "RUC: …", "DV: …" / "RUT: …"

  // Documentos
  Future<void> printPosTicket(BuildContext context, Map<String, dynamic> order);
  Future<Uint8List> letterTicket(BuildContext context, Map<String, dynamic> order);
  Widget? orderFiscalPanel(Map<String, dynamic> order);   // QR FE / tarjeta SII
  Widget? orderBadge(Map<String, dynamic> order);         // "Boleta pendiente"
  List<(String, String)> debugRows();
}
```

- Las vistas llaman a `CountryModule.current` y no preguntan por el país.
- Cada método se agrega en la etapa que lo necesita, no todos de una vez.
- Yappy no entra al módulo: ya se activa solo si el C_POS lo tiene configurado.

## 5. Etapas

| Etapa | Entrega | Cómo se comprueba |
|---|---|---|
| **1. Módulo Panamá** | Interfaz y todo lo de 3.1 movido | Tests escritos **antes** de mover y sin cambios después: URLs, payload de crear/editar cliente, y contenido de los tickets POS, carta, regalo y cierres |
| **2. Moneda e impuestos** | Moneda leída al login, formateador único, redondeo según la moneda, precio con impuesto incluido | Los montos de Panamá no cambian. Tabla antes/después de cada `$` en pantalla para decidir |
| **3. Selector** | Localización en el diálogo, aviso si el país no coincide, cachés separadas, sin `prefs.clear()` | Equipo sin valor guardado queda en Panamá; las ventas en espera sobreviven a cambiar de servidor y volver |
| **4. Chile** | Todo lo de 3.2 y los pendientes de 3.4 | Tests de `CHL-2` y un test por país que falla si se pide una columna del otro |
| **5. Verificación** | Los dos países en la misma corrida, simulador, lista para retirar `LPA` y `CHL` | — |

Notas:

- **Etapa 1, tests.** Las funciones usan `get`/`post` globales de `http`, así que se interceptan con
  `http.runWithClient`, sin cambiar el código de la app. Para los tickets se compara el contenido
  descomprimido del PDF antes y después de mover.
- **Etapa 3, país.** El login ya trae `C_Country_ID`; se agrega una lectura de `C_Country/<id>` para
  obtener `CountryCode`. Si falla, no se avisa ni se bloquea. Es una consulta nueva también en Panamá.
- **Etapa 3, cachés.** Las entradas viejas de clientes e historial no indican su servidor. Propongo
  descartarlas: son copias y se descargan de nuevo.

## 6. Riesgos

| Riesgo | Cómo se controla |
|---|---|
| Cambiar algo de Panamá sin notarlo | Tests previos de la etapa 1; ninguna etapa mezcla mover código con cambiar comportamiento |
| No hay servidor de Panamá para probar | Antes de publicar, probar una venta con FE real, su reimpresión y un cierre |
| Una columna del otro país rompe una consulta | Test de URLs por país (etapa 4) |
| Cambio de redondeo en pagos y descuentos | Tests con los valores actuales a 2 decimales antes de generalizar |
| Sigan entrando cambios a `LPA` o `CHL-2` | Al iniciar cada etapa, comparar contra `4b27532` (LPA) y `03371f8` (CHL-2) |
| Plugin SII sin instalar y sin soporte confirmado de 39/41 | Chile solo puede imprimir comprobantes provisorios; ver preguntas abiertas de `plan-boletas.md` |
| Errores de los dos países en el mismo monitoreo | Agregar la localización como etiqueta en `monitoring.dart` (etapa 3) |

## 7. Decisiones para Moisés

| # | Decisión | Recomendación | Antes de |
|---|---|---|---|
| **D1** | ¿`lib/country/` como nombre, e incluir en la etapa 1 `settings/`, debug y encabezados `RUC`/`DV`? | Sí a ambas | Etapa 1 |
| **D2** | ¿Corregir el precio con impuesto incluido en la pantalla de venta? | Sí, según `IsTaxIncluded`. Con `false`, el cálculo queda como hoy | Etapa 2 |
| **D3** | ¿El ticket de Panamá toma neto e ITBMS de `C_InvoiceTax`/`C_OrderTax`? | Mantener el cálculo actual hasta comparar órdenes reales | Etapa 2 |
| **D4** | ¿Qué moneda, `IsTaxIncluded` e `IsDocumentLevel` usa Panamá en producción? | Pasarme los valores o un acceso de solo lectura | Etapa 2 |
| **D5** | ¿Descartar la caché vieja de clientes e historial? | Sí | Etapa 3 |
| **D6** | En Chile, ¿"Número" o "Recibo" en el ticket? | "Número", como `LPA`, y así no hay diferencia | Etapa 4 |

**Sobre D3.** Usar los impuestos de iDempiere puede cambiar lo que se imprime en Panamá:

- *Redondeo.* Tres líneas de 1.05 al 7 %: hoy se redondea por línea y da 0.21; si el impuesto se
  calcula por documento, iDempiere da 0.22.
- *Precio con impuesto incluido.* En un precio de 10.70, hoy se imprimiría ITBMS 0.75; lo correcto
  es 0.70.

El total impreso no cambia, porque ya viene de `GrandTotal`. Además habría que pedir `C_OrderTax` y
`C_InvoiceTax` en las consultas de órdenes de Panamá, que hoy no los piden.
