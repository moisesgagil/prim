import 'dart:typed_data';

import '../country/country_module.dart';
import '../country/money.dart';
import 'endpoint.dart';
import 'token.api.dart';

class POS {
  static int? cPosID;
  static int? priceListID;
  static int? cPaymentTermID;
  static int? bankAccountID;
  static int? priceListVersionID;
  static int? docTypeID;
  static String? docTypeName;
  static String? docTypeFEName;
  static String? docSubType;
  static int? docTypeRefundID;
  static String? docTypeRefundName;
  static String? docTypeRefundFEName;
  static String? docSubTypeRefund;
  static int? warehouseID;
  static int? discountChargeID;
  static int? discountTaxID;
  static double? discountTaxRate;

  static int? templatePartnerID;
  static String? templatePartnerName;

  /// Listas de precios ya consultadas, por servidor, cliente e ID.
  static final Map<String, PriceListInfo> _priceLists = {};
  static String _priceListKey(int? id) => '${Base.baseURL ?? ''}|${Token.client ?? 0}|$id';
  static PriceListInfo? priceList(int? id) => _priceLists[_priceListKey(id)];
  static void savePriceList(int id, Map<String, dynamic> record) =>
      _priceLists[_priceListKey(id)] = PriceListInfo.fromRecord(record);

  /// `IsTaxIncluded` de la lista con la que se vende: con terminal siempre es la del POS.
  static bool isTaxIncluded(int? partnerPriceListID) =>
      CountryModule.current.moneyFromPriceList &&
      ((priceList(isPOS ? priceListID : partnerPriceListID ?? priceListID))?.taxIncluded ?? false);

  static bool isPOS = false;
  static bool isModifyPrice = false;

  static List<Map<String, dynamic>> docTypesComplete = [];

  static List<Map<String, String>> documentActions = [
    // {'code': 'DR', 'name': 'Borrador'}
  ];

  static Map<dynamic, dynamic> principalTaxs = {};

  /// Datos del terminal y de la organización, al cambiar de organización o cerrar la sesión.
  static void resetSession() {
    priceListID = null;
    priceListVersionID = null;
    Money.reset();
    bankAccountID = null;
    cPaymentTermID = null;
    docTypeID = null;
    docTypeName = null;
    docTypeFEName = null;
    docSubType = null;
    docTypeRefundName = null;
    docTypeRefundFEName = null;
    docSubTypeRefund = null;
    templatePartnerID = null;
    templatePartnerName = null;
    docTypeRefundID = null;
    warehouseID = null;
    discountChargeID = null;
    discountTaxID = null;
    discountTaxRate = null;
    isPOS = false;
    isModifyPrice = false;
    documentActions.clear();
    principalTaxs.clear();
    docTypesComplete.clear();
  }
}

/// Datos de `M_PriceList` que afectan los montos de la venta.
class PriceListInfo {
  const PriceListInfo({this.currencyId, this.isoCode, this.pricePrecision, this.taxIncluded = false});

  factory PriceListInfo.fromRecord(Map<String, dynamic> record) {
    final currency = record['C_Currency_ID'];
    return PriceListInfo(
      currencyId: currency is Map ? (currency['id'] as num?)?.toInt() : null,
      isoCode: currency is Map ? currency['identifier']?.toString() : null,
      pricePrecision: (record['PricePrecision'] as num?)?.toInt(),
      taxIncluded: record['IsTaxIncluded'] == true,
    );
  }

  final int? currencyId;
  final String? isoCode;
  final int? pricePrecision;
  final bool taxIncluded;
}

class Yappy {
  static String? token;
  static String? secretKey;
  static String? apiKey;
  static int? yappyConfigID;
  static String? groupId;
  static String? deviceId;
  static bool? isTest;
  static int? cPOSTenderTypeID;

  static void reset() {
    token = secretKey = apiKey = groupId = deviceId = null;
    yappyConfigID = cPOSTenderTypeID = null;
    isTest = null;
  }
}

class POSTenderType {
  static bool isMultiPayment = false;
}

class POSPrinter {
  static String? headerName;
  static String? headerAddress;
  static String? headerTaxID;
  static String? headerDV;
  static String? headerPhone;
  static String? headerEmail;
  static Uint8List? logo;
  static bool isLogoSet = false;

  static void reset() {
    logo = null;
    isLogoSet = false;
    headerName = headerAddress = headerTaxID = headerDV = headerPhone = headerEmail = null;
    header1 = header2 = header3 = header4 = null;
    footer1 = footer2 = footer3 = footer4 = null;
  }

  static String? header1;
  static String? header2;
  static String? header3;
  static String? header4;
  static String? footer1;
  static String? footer2;
  static String? footer3;
  static String? footer4;
}

class DocSubTypeSO {
  static String factura = 'WI';
  static String pedido = 'SO';
  static String cotizacion = 'OB';
}
