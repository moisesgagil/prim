import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'money.dart';
import 'panama/panama_module.dart';

/// Todo lo que cambia entre países: identificación fiscal, facturación electrónica, columnas
/// propias de su iDempiere y documentos impresos.
///
/// Las vistas usan [current] y no preguntan por el país. Una columna de un país nunca se pide en
/// el otro: el REST falla la consulta completa si la columna no existe.
abstract class CountryModule {
  /// Panamá, hasta que la etapa 3 permita elegir el país.
  static CountryModule current = PanamaModule();

  /// `C_Country.CountryCode`.
  String get code;

  // Sesión ------------------------------------------------------------------

  /// Después de autenticar y antes de cargar los datos del POS.
  Future<void> onAuthenticated();

  /// Al cerrar o vencer la sesión y al cambiar de organización.
  void resetSession();

  // Moneda ------------------------------------------------------------------

  /// Si la moneda y el impuesto incluido (`IsTaxIncluded`) se leen de la lista de precios. Con
  /// `false` la moneda es la de [moneyStyle] y el impuesto siempre se suma al precio.
  bool get moneyFromPriceList;

  /// Símbolos y separadores de la moneda; [isoCode] es null si aún no se conoce.
  MoneyStyle moneyStyle(String? isoCode);

  // Tipos de documento ------------------------------------------------------

  /// Columnas propias de `C_DocType` para el `$select`.
  List<String> get docTypeColumns;

  /// Nombre fiscal de un registro de `C_DocType`, si el país lo tiene.
  String? docTypeFiscalName(dynamic docType);

  /// Datos fiscales de `C_DocType` que la app conserva junto al tipo de documento.
  Map<String, dynamic> docTypeFields(dynamic docType);

  // Clientes ----------------------------------------------------------------

  /// `$select` completo de `C_BPartner`.
  String get partnerSelect;

  /// Campos fiscales de un `C_BPartner` del REST, como se guardan en la caché.
  Map<String, dynamic> partnerFields(Map<String, dynamic> record);

  /// Campos fiscales para crear o editar un `C_BPartner`.
  Map<String, dynamic> partnerPayload({String? dv, String? customerType});

  /// Dato fiscal que acompaña a la identificación en la lista de clientes.
  String? partnerListLabel(Map<String, dynamic> partner);

  /// Campos fiscales del formulario; [partner] es null al crear.
  PartnerFiscalForm partnerForm([Map<String, dynamic>? partner]);

  // Organización emisora ----------------------------------------------------

  /// Toma de `AD_OrgInfo` los datos fiscales del encabezado, aparte de `TaxID`.
  void readIssuer(Map<String, dynamic> orgInfo);

  Map<String, dynamic> organizationFields(Map<String, dynamic>? orgInfo);
  Map<String, dynamic> organizationPayload({String? dv});

  /// Campo fiscal adicional en Ajustes, o null si el país no lo usa.
  Widget? organizationTaxField(BuildContext context, TextEditingController controller);

  /// Identificación del emisor en pantalla, o null si no está configurada.
  String? get issuerTaxIdLine;

  /// Identificación del emisor en los documentos; [visible] decide qué valores se imprimen.
  List<String> issuerLines(bool Function(dynamic value) visible);

  // Documentos --------------------------------------------------------------

  Future<Uint8List> posTicket(Map<String, dynamic> order, {required BuildContext context});
  Future<Uint8List> letterTicket(Map<String, dynamic> order, {required BuildContext context});

  /// Estado fiscal de la orden para [orderFiscalPanel].
  Future<Map<String, dynamic>?> loadOrderFiscalInfo(Map<String, dynamic> order);
  Widget? orderFiscalPanel(BuildContext context, Map<String, dynamic>? info, {required bool isMobile});

  // Consola -----------------------------------------------------------------

  List<(String, Object?)> sessionDebugRows();
  List<(String, Object?)> issuerDebugRows(BuildContext context);
}

/// Campos fiscales del formulario de cliente. Avisa a sus oyentes cuando cambia un valor.
abstract class PartnerFiscalForm extends ChangeNotifier {
  String? get checkDigit;
  String? get customerType;

  /// Si están los datos que el país exige para crear el cliente.
  bool get isComplete;

  /// Campos al inicio del formulario.
  List<Widget> leadingFields(BuildContext context);

  /// Campos después de la identificación.
  List<Widget> taxIdFields(BuildContext context);

  void clear();
}
