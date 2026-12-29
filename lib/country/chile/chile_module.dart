import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../API/pos.api.dart';
import '../country_module.dart';
import '../money.dart';

/// Chile. Solo lo necesario para elegir la localización sin pedir columnas de Panamá: el RUT, las
/// boletas del SII y el ticket llegan en la etapa 4.
class ChileModule extends CountryModule {
  @override
  String get code => 'CL';

  @override
  Future<void> onAuthenticated() async {}

  @override
  void resetSession() {}

  @override
  bool get moneyFromPriceList => true;

  /// `C_Currency.CurSymbol` de CLP es "Ch$" y en Chile se usa "$".
  @override
  MoneyStyle moneyStyle(String? isoCode) => const {null, 'CLP'}.contains(isoCode)
      ? const MoneyStyle(screenSymbol: '\$', printSymbol: '\$', decimals: 0, group: '.', decimal: ',')
      : const MoneyStyle(group: '.', decimal: ',');

  @override
  List<String> get docTypeColumns => const [];

  @override
  String? docTypeFiscalName(dynamic docType) => null;

  @override
  Map<String, dynamic> docTypeFields(dynamic docType) => const {};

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
  String? get issuerTaxIdLine => POSPrinter.headerTaxID == null ? null : 'RUT: ${POSPrinter.headerTaxID}';

  @override
  List<String> issuerLines(bool Function(dynamic value) visible) => [
    if (visible(POSPrinter.headerTaxID)) 'RUT: ${POSPrinter.headerTaxID}',
  ];

  @override
  Future<Uint8List> posTicket(Map<String, dynamic> order, {required BuildContext context}) => _pendingTicket();

  @override
  Future<Uint8List> letterTicket(Map<String, dynamic> order, {required BuildContext context}) => _pendingTicket();

  /// Imprimir el ticket de Panamá en Chile sería un documento equivocado.
  static Future<Uint8List> _pendingTicket() => throw UnimplementedError('El ticket de Chile llega en la etapa 4');

  @override
  Future<Map<String, dynamic>?> loadOrderFiscalInfo(Map<String, dynamic> order) async => null;

  @override
  Widget? orderFiscalPanel(BuildContext context, Map<String, dynamic>? info, {required bool isMobile}) => null;

  @override
  List<(String, Object?)> sessionDebugRows() => const [];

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
