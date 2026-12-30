import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';

import '../../API/pos.api.dart';
import '../../localization/app_locale.dart';
import '../country_module.dart';
import '../money.dart';
import 'boleta_print_flow.dart';
import 'boleta_ticket.dart';
import 'chile_tickets.dart';
import 'pending_boleta_store.dart';
import 'rut.dart';
import 'rut_field.dart';
import 'sii/sii_capabilities.dart';
import 'sii/sii_session.dart';
import 'sii_status_card.dart';

/// Chile: RUT y boletas electrónicas del SII. Los nombres del plugin SII están solo en
/// `sii/sii_fields.dart`.
class ChileModule extends CountryModule {
  @override
  String get code => 'CL';

  @override
  Future<void> onAuthenticated() async {}

  /// Después del POS: el tipo de DTE sale del tipo de documento del POS.
  @override
  Future<void> onPosLoaded() async {
    await SiiSession.load();
    await PendingBoletaStore.instance.refresh();
  }

  @override
  void resetSession() => SiiSession.reset();

  @override
  bool get moneyFromPriceList => true;

  /// `C_Currency.CurSymbol` de CLP es "Ch$" y en Chile se usa "$".
  @override
  MoneyStyle moneyStyle(String? isoCode) => const {null, 'CLP'}.contains(isoCode)
      ? const MoneyStyle(screenSymbol: '\$', printSymbol: '\$', decimals: 0, group: '.', decimal: ',', signFirst: true)
      : const MoneyStyle(group: '.', decimal: ',', signFirst: true);

  @override
  List<String> get docTypeColumns => const [];

  @override
  String? docTypeFiscalName(dynamic docType) => null;

  @override
  Map<String, dynamic> docTypeFields(dynamic docType) => const {};

  @override
  String get taxIdName => 'RUT';

  @override
  String displayTaxId(String? value) => Rut.format(value) ?? value ?? '';

  @override
  String storedTaxId(String text) => Rut.normalize(text) ?? text;

  /// El plugin SII exige el RUT completo para emitir un DTE.
  @override
  bool isPartnerTaxIdValid(String text) => Rut.isValid(text);

  @override
  bool isIssuerTaxIdValid(String text) => Rut.isValid(text);

  @override
  String issuerTaxIdError(BuildContext context) => AppLocale.invalidRut.getString(context);

  @override
  Widget partnerTaxIdField(BuildContext context, TextEditingController controller) =>
      RutField(controller: controller, label: AppLocale.rutReq.getString(context));

  @override
  Widget issuerTaxIdField(BuildContext context, TextEditingController controller) =>
      RutField(controller: controller, label: AppLocale.rutReq.getString(context), icon: Icons.badge_outlined);

  static const String _taxRows =
      r'$select=C_Tax_ID,TaxBaseAmt,TaxAmt,IsTaxIncluded;$expand=C_Tax_ID($select=Name,Rate,IsTaxExempt)';

  @override
  String get orderExpand => 'C_OrderTax($_taxRows),';

  @override
  String get orderInvoiceExpand => ';\$expand=C_InvoiceTax($_taxRows)';

  @override
  Map<String, dynamic> orderFields(Map record) => {'C_OrderTax': record['C_OrderTax'] ?? []};

  /// Como en la boleta: `LineNetAmt` tal cual, que con la lista en CLP ya trae el IVA.
  @override
  double orderLineTotal({required double net, required double tax}) => net;

  @override
  Map<String, Map<String, double>> orderTaxSummary(Map<String, dynamic> order) {
    final ticket = BoletaTicket.fromOrder(order);
    final summary = <String, Map<String, double>>{};
    for (final tax in [...ticket.taxes, ...ticket.exemptTaxes]) {
      final row = summary.putIfAbsent(
        '${tax.name ?? 'IVA'} (${formatTicketNumber(tax.rate)}%)',
        () => {'net': 0.0, 'tax': 0.0},
      );
      row['net'] = row['net']! + tax.base;
      row['tax'] = row['tax']! + tax.amount;
    }
    return summary;
  }

  @override
  String get partnerSelect => 'C_BPartner_ID,Name,TaxID,M_PriceList_ID,LCO_TaxIdType_ID,C_BP_Group_ID';

  @override
  Map<String, dynamic> partnerFields(Map<String, dynamic> record) => const {};

  @override
  Map<String, dynamic> partnerPayload({String? dv, String? customerType}) => const {};

  @override
  String? partnerListLabel(Map<String, dynamic> partner) => null;

  @override
  PartnerFiscalForm partnerForm([Map<String, dynamic>? partner]) => _ChilePartnerForm();

  @override
  void readIssuer(Map<String, dynamic> orgInfo) => POSPrinter.headerDV = null;

  @override
  Map<String, dynamic> organizationFields(Map<String, dynamic>? orgInfo) => const {};

  @override
  Map<String, dynamic> organizationPayload({String? dv}) => const {};

  @override
  Widget? organizationTaxField(BuildContext context, TextEditingController controller) => null;

  @override
  String? get issuerTaxIdLine => POSPrinter.headerTaxID == null ? null : 'RUT: ${displayTaxId(POSPrinter.headerTaxID)}';

  @override
  List<String> issuerLines(bool Function(dynamic value) visible) => [
    if (visible(POSPrinter.headerTaxID)) 'RUT: ${displayTaxId(POSPrinter.headerTaxID)}',
  ];

  /// Sin datos del SII es un comprobante provisorio; la boleta se imprime con [printPosSale].
  @override
  Future<Uint8List> posTicket(Map<String, dynamic> order, {required BuildContext context}) =>
      generateBoletaTicket(order, context: context);

  @override
  Future<Uint8List> letterTicket(Map<String, dynamic> order, {required BuildContext context}) =>
      generateChileLetter(order, context: context);

  @override
  Future<bool> printPosSale(BuildContext context, Map<String, dynamic> order) async {
    await printPosBoleta(context, order);
    return true;
  }

  @override
  Widget? posSaleStatus(Map<String, dynamic> order, {required Color textColor}) =>
      SiiStatusCard(order: order, textColor: textColor);

  @override
  Widget? orderBadge(Map<String, dynamic> order) => ValueListenableBuilder<Set<int>>(
    valueListenable: PendingBoletaStore.instance.orderIds,
    builder: (context, pending, _) => pending.contains(order['id']) ? const PendingBoletaPill() : const SizedBox.shrink(),
  );

  @override
  Future<Map<String, dynamic>?> loadOrderFiscalInfo(Map<String, dynamic> order) async => null;

  @override
  Widget? orderFiscalPanel(BuildContext context, Map<String, dynamic>? info, {required bool isMobile}) => null;

  @override
  List<(String, Object?)> sessionDebugRows() => [
    ('SII canIssueDte', SiiCapabilities.canIssueDte),
    for (final capability in SiiCapability.values) ('SII ${capability.name}', SiiCapabilities.detail(capability)),
    ('SII posDteCode', SiiSession.posDteCode),
    ('SII emisor', SiiSession.emitter?.legalName),
    ('SII emisor RUT', SiiSession.emitter?.formattedRut),
    ('SII emisor dirección', SiiSession.emitter?.fullAddress),
    ('SII emisor giro', SiiSession.emitter?.giro),
    ('SII emisor faltan', SiiSession.emitter?.missing.join(', ')),
  ];

  @override
  List<(String, Object?)> issuerDebugRows(BuildContext context) => [('RUT', POSPrinter.headerTaxID)];
}

class _ChilePartnerForm extends PartnerFiscalForm {
  @override
  String? get checkDigit => null;

  @override
  String? get customerType => null;

  @override
  bool get isComplete => true;

  @override
  List<Widget> leadingFields(BuildContext context) => const [];

  @override
  List<Widget> taxIdFields(BuildContext context) => const [];

  @override
  void clear() {}
}
