import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';

import '../../API/pos.api.dart';
import '../../localization/app_locale.dart';
import '../../shared/custom_textfield.dart';
import '../country_module.dart';
import '../money.dart';
import 'fe_api.dart';
import 'fe_order_panel.dart';
import 'fe_session.dart';
import 'panama_partner_form.dart';
import 'panama_tickets.dart';

/// Panamá: RUC + DV y facturación electrónica por PAC/DGI.
class PanamaModule extends CountryModule {
  @override
  String get code => 'PA';

  @override
  Future<void> onAuthenticated() => loadFESession();

  @override
  void resetSession() => FESession.reset();

  /// Panamá calcula igual que en `LPA`: 2 decimales e impuesto aparte, sin consultar la moneda.
  @override
  bool get moneyFromPriceList => false;

  @override
  MoneyStyle moneyStyle(String? isoCode) =>
      const MoneyStyle(screenSymbol: '\$', printSymbol: 'B/.', decimals: 2, plainPrints: true);

  @override
  List<String> get docTypeColumns => const ['FE_tipoDocumento'];

  @override
  String? docTypeFiscalName(dynamic docType) => docType?['FE_tipoDocumento']?['identifier'];

  @override
  Map<String, dynamic> docTypeFields(dynamic docType) => {'FE_tipoDocumento': docTypeFiscalName(docType)};

  @override
  String get taxIdName => 'Cédula';

  @override
  String issuerTaxIdError(BuildContext context) =>
      '${AppLocale.identificationNumber.getString(context)}: ${AppLocale.requiredField.getString(context)}';

  @override
  Widget partnerTaxIdField(BuildContext context, TextEditingController controller) =>
      TextfieldTheme(controlador: controller, texto: AppLocale.taxId.getString(context), inputType: TextInputType.text);

  @override
  Widget issuerTaxIdField(BuildContext context, TextEditingController controller) => TextfieldTheme(
    controlador: controller,
    texto: '${AppLocale.identificationNumber.getString(context)} *',
    icono: Icons.badge_outlined,
    colorEmpty: controller.text.trim().isEmpty,
  );

  @override
  String get partnerSelect => 'C_BPartner_ID,Name,TaxID,dv,M_PriceList_ID,TipoClienteFE,LCO_TaxIdType_ID,C_BP_Group_ID';

  @override
  Map<String, dynamic> partnerFields(Map<String, dynamic> record) {
    final customerType = record['TipoClienteFE'];
    return {'dv': record['dv'], 'TipoClienteFE': customerType is Map ? customerType['id'] : customerType};
  }

  @override
  Map<String, dynamic> partnerPayload({String? dv, String? customerType}) => {
    if (dv != null && dv.isNotEmpty) 'dv': dv,
    'TipoClienteFE': customerType,
  };

  @override
  String? partnerListLabel(Map<String, dynamic> partner) => partner['dv'] == null ? null : 'DV: ${partner['dv']}';

  @override
  PartnerFiscalForm partnerForm([Map<String, dynamic>? partner]) => PanamaPartnerForm(partner);

  @override
  void readIssuer(Map<String, dynamic> orgInfo) => POSPrinter.headerDV = orgInfo['dv'];

  @override
  Map<String, dynamic> organizationFields(Map<String, dynamic>? orgInfo) => {'dv': orgInfo?['dv']?.toString() ?? ''};

  @override
  Map<String, dynamic> organizationPayload({String? dv}) => {if (dv != null && dv.trim().isNotEmpty) 'dv': dv.trim()};

  @override
  Widget? organizationTaxField(BuildContext context, TextEditingController controller) =>
      TextfieldTheme(controlador: controller, texto: AppLocale.dv.getString(context), icono: Icons.pin_outlined);

  @override
  String? get issuerTaxIdLine => POSPrinter.headerTaxID == null ? null : 'RUC: ${POSPrinter.headerTaxID}';

  @override
  List<String> issuerLines(bool Function(dynamic value) visible) => panamaIssuerLines(visible);

  @override
  Future<Uint8List> posTicket(Map<String, dynamic> order, {required BuildContext context}) =>
      generatePOSTicket(order, context: context);

  @override
  Future<Uint8List> letterTicket(Map<String, dynamic> order, {required BuildContext context}) =>
      generateOrderTicket(order, context: context);

  @override
  Future<Map<String, dynamic>?> loadOrderFiscalInfo(Map<String, dynamic> order) {
    final orderId = order['id'] as int?;
    return orderId != null ? fetchElectronicInvoiceInfo(orderId: orderId) : Future.value(null);
  }

  @override
  Widget? orderFiscalPanel(BuildContext context, Map<String, dynamic>? info, {required bool isMobile}) =>
      feOrderPanel(context, info, isMobile: isMobile);

  @override
  List<(String, Object?)> sessionDebugRows() => [
    ('hasFEConfig', FESession.hasFEConfig),
    ('FE_PAC_Config_ID', FESession.configId),
    ('FE AD_Org_ID', FESession.organizationId),
    ('FE_PAC_ID', FESession.pacId),
    ('FE_LegalName', FESession.legalName),
    ('PAC TaxID', FESession.taxId),
    ('FE_Resolution', FESession.resolution),
    ('FE_ResolutionDate', FESession.resolutionDate),
  ];

  @override
  List<(String, Object?)> issuerDebugRows(BuildContext context) => [
    (AppLocale.printerTaxId.getString(context), POSPrinter.headerTaxID),
    (AppLocale.printerDv.getString(context), POSPrinter.headerDV),
  ];
}
