# CLAUDE.md — Prim (versión Chile)

App Flutter de ventas/POS (`primware`) integrada con iDempiere ERP por su API REST.

## Reglas de Git (obligatorias)

- **Git lo administra SOLO Moisés.** Claude **nunca** ejecuta `commit`, `push`, `pull`,
  `merge`, `rebase`, `cherry-pick`, `stash`, `checkout`/`switch`, ni crea o borra ramas.
  Tampoco ningún otro comando que cambie el índice, el árbol de trabajo vía git o el historial
  (`add`, `reset`, `restore`, `clean`, `tag`, etc.).
- Se permiten solo comandos de lectura: `git status`, `git diff`, `git log`, `git show`,
  `git branch --show-current`.
- Claude solo edita archivos en la rama que esté activa. Al terminar, **resume qué archivos
  cambió** (y por qué) para que Moisés decida qué hacer con ellos.

## Rama

- La versión Chile es la rama **`CHL`**. Las ramas **`LPA*` (Panamá) no se tocan.**
- Antes de editar, ejecutar `git branch --show-current`. Si la rama activa **no** es `CHL`,
  detenerse y avisar; no editar nada.

## Entorno de desarrollo

- Backend: **iDempiere 13 local**, REST oficial en `https://localhost:8443/api/v1`.
  - En la pantalla de configuración de la app la URL base va **sin** `/api/v1`
    (`https://localhost:8443`): todos los endpoints le agregan `/api/v1/...`.
  - Certificado self-signed: ya lo acepta `MyHttpOverrides` en [lib/main.dart](lib/main.dart)
    (solo aplica fuera de web).
- Login de prueba: usuario/clave `GardenAdmin` / `GardenAdmin`, cliente **GardenWorld**,
  **C_POS_ID = 100** (se ingresa junto a la URL en la configuración).
- Se prueba en el **simulador de iPhone** (`flutter run` con el simulador abierto).
- Otros comandos útiles: `flutter pub get`, `flutter analyze`, `flutter test`.

## Plugins en el servidor iDempiere

- **REST** (trekglobal): la API oficial que consume la app.
- **LCO detailednames**: tipos de identificación (`LCO_TaxIdType`) y nombres detallados.
- **posintegration**: tablas y procesos `CDS_*` (cierre de caja `CDS_CloseCash`,
  `CDS_POSPaymentTrace`, `CDS_POSPrinterConfig`, procesos `cds_closecash_process`,
  `cds-invoicecreatecreditmemo`, etc.).
- **Facturación electrónica Chile: plugin `com.cdsoftware.siiintegration`.**
  - Lo modifica **otro desarrollador**. Prim solo consume lo que el plugin exponga por REST;
    no se cambia desde aquí.
  - **No asumir nombres de tablas, columnas ni procesos sin verificarlos** contra el servidor.
  - Centralizar todos esos nombres en **un solo archivo de constantes** en `lib/API/`
    (aún no existe; nombre sugerido `lib/API/sii_fields.dart`). No repartir strings de columnas
    SII por las vistas.

## Facturación de Panamá: NO existe en Chile

Las tablas/conceptos `FE_PAC`, `FE_PAC_Config`, `FE_InvoiceResponseLog`, CUFE y la URL de
consulta de la DGI son de Panamá y **no existen en el iDempiere de Chile**. No usarlos como
modelo para la FE chilena. En esta rama todavía hay código heredado que los referencia:

- [lib/API/fe.api.dart](lib/API/fe.api.dart): `FESession` y `loadFESession()` (se llama al
  iniciar sesión en `usuarioAuth`). Si las tablas no existen, atrapa el error, lo registra
  como WARNING y deja `FESession.hasFEConfig = false`.
- [lib/API/endpoint.dart](lib/API/endpoint.dart): `EndPoints.fePAC`, `EndPoints.fePACConfig`,
  `Processes.syncFE` (`factelecsyncinvoice`).
- [lib/API/lpa_config.dart](lib/API/lpa_config.dart): `TipoClienteFE`.
- [lib/views/Home/order/my_order_print_generator.dart](lib/views/Home/order/my_order_print_generator.dart):
  expande `FE_InvoiceResponseLog`, imprime CUFE y URL DGI.
- [lib/views/Home/order/my_order_detail.dart](lib/views/Home/order/my_order_detail.dart) y
  `order_funtions.dart`: botón/proceso "sincronizar FE".
- [test/fe_print_test.dart](test/fe_print_test.dart).

## Arquitectura

### Estructura de `lib/`

- `main.dart`: inicializa localización (es/en, por defecto `es`), los repositorios Hive
  (productos, historial de órdenes, socios de negocio), la caché de `UserData`, el tema y los
  deep links `primware://login`. Arranca en `LoginPage`.
- `API/`: **no hay un cliente HTTP central**; aquí viven las URLs y el estado global en
  clases con campos `static`:
  - `endpoint.dart`: `Base` (`baseURL`, `prod`, `yappyURL`), `EndPoints` (modelos),
    clases parametrizadas (`GetRol`, `GetOrganization`, `GetWarehouse`, `GetCustomerData`,
    `GetDocumentActions`, …), `Processes` y `Charts`.
  - `token.api.dart`: `Token` (`preAuth`, `auth`, `client`, `rol`, `organitation`,
    `warehouseID`), `CurrentLogMessage` (log en memoria que muestra la vista de debug),
    `AppInfo`.
  - `pos.api.dart`: configuración del C_POS cargada al login (`POS`: lista de precios, tipos
    de documento, cargo de descuento, etc.), `Yappy`, `POSTenderType`, `POSPrinter`,
    `DocSubTypeSO`.
  - `user.api.dart`: `UserData` con caché en SharedPreferences.
  - `fe.api.dart`, `lpa_config.dart`: heredados de Panamá (ver sección anterior).
- `views/`:
  - `Auth/`: `login_view.dart`, `config_view.dart` (URL base + C_POS_ID, guardados en
    SharedPreferences como `baseURL` y `cPosID`) y `auth_funtions.dart` (flujo de login).
  - `Home/<módulo>/` para `bpartner`, `dashboard`, `invoice`, `order`, `product`, `report`
    (cierre de caja) y `settings` (incluye `degub_view.dart`, vista de debug). Convención por
    módulo:
    - `*_view.dart` / `*_details.dart` / `*_new.dart`: pantallas.
    - `*_funtions.dart` (así, sin "c"): llamadas HTTP y lógica del módulo.
    - `*_repository.dart`: caché local en Hive; `*_sync_controller.dart` / `*_sync_overlay.dart`:
      sincronización con overlay global.
    - `*_print_generator.dart` / `*_print_*`: PDF con los paquetes `pdf` y `printing`.
- `shared/`: widgets reutilizables (botones, campos, dropdowns, toasts, paginación, etc.).
- `theme/`: colores y temas claro/oscuro. `localization/app_locale.dart`: textos es/en, usados
  como `AppLocale.clave.getString(context)`.

### Cómo se arman los endpoints

- Todas las URLs son *getters* que interpolan `Base.baseURL` en el momento de la llamada:
  - Modelos: `'${Base.baseURL}/api/v1/models/<Tabla>'` (p. ej. `EndPoints.cOrder`).
  - Procesos: `'${Base.baseURL}/api/v1/processes/<slug>'` (`Processes.*`).
  - Gráficos: `'${Base.baseURL}/api/v1/charts/<id>/data'` (IDs cargados al login).
  - Batch transaccional: `EndPoints.batch` (`/api/v1/batch?transaction=true`).
  - Ventanas: `/api/v1/windows/payment-and-receipt`.
- Endpoints nuevos se agregan en `endpoint.dart` siguiendo ese patrón (getter estático o clase
  con campo `endPoint` si llevan parámetros).
- Las consultas usan parámetros OData del REST de iDempiere (`$filter`, `$select`, `$expand`,
  `$orderby`, `$top`, `$skip`), escapados como `\$` en los strings Dart. Las respuestas traen
  `records` y `row-count`.
- Las funciones `*_funtions.dart` llaman directamente a `get`/`post`/`put` de `package:http`
  con headers `Content-Type: application/json` y `Authorization: Token.auth`, y decodifican con
  `utf8.decode(response.bodyBytes)`. Los errores se registran con `CurrentLogMessage.add(...)`.

### Autenticación (`lib/views/Auth/auth_funtions.dart`)

1. `preAuth`: `POST /api/v1/auth/tokens` con `userName` y `password` → `Token.preAuth`
   (`Bearer …`) y lista de clientes.
2. Con `Token.preAuth`: `GET /auth/roles?client=…`, `/auth/organizations?client=…&role=…`,
   `/auth/warehouses?client=…&role=…&organization=…`.
3. `usuarioAuth`: `POST /api/v1/auth/tokens` con `parameters` (`clientId`, `roleId`,
   `organizationId`, `warehouseId`, `language: en_US`) → `Token.auth = 'Bearer <token>'`.
   Luego carga datos de usuario, `loadFESession()`, datos del POS, impresora, IDs de gráficos
   y tipos de pago.
4. El token se reutiliza durante 40 minutos (`last_token_generated_at` en SharedPreferences);
   `forceNewToken: true` fuerza uno nuevo (p. ej. al cambiar de organización).
5. Ante 401 o `ClientException` se llama a `handle401`, que limpia la sesión y vuelve a
   `LoginPage`.
