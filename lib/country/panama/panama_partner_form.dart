import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';

import '../../localization/app_locale.dart';
import '../../shared/custom_dropdown.dart';
import '../../shared/custom_spacer.dart';
import '../../shared/custom_textfield.dart';
import '../country_module.dart';
import 'tipo_cliente_fe.dart';

/// Tipo de cliente FE y dígito verificador.
class PanamaPartnerForm extends PartnerFiscalForm {
  PanamaPartnerForm(Map<String, dynamic>? partner)
    : _dvController = TextEditingController(text: partner?['dv'] ?? ''),
      _customerTypeId = int.parse(partner?['TipoClienteFE'] ?? '02') /* Consumidor Final por defecto */ {
    _dvController.addListener(notifyListeners);
  }

  static const int _contribuyente = 1;

  final TextEditingController _dvController;
  int? _customerTypeId;

  @override
  String get checkDigit => _dvController.text;

  @override
  String get customerType => '0$_customerTypeId';

  @override
  bool get isComplete => _customerTypeId != null && (_customerTypeId != _contribuyente || _dvController.text.isNotEmpty);

  @override
  List<Widget> leadingFields(BuildContext context) => [
    SearchableDropdown<int>(
      value: _customerTypeId,
      options: TipoClienteFE.options,
      showSearchBox: false,
      labelText: AppLocale.customerType.getString(context),
      onChanged: (int? newValue) {
        _customerTypeId = newValue;
        notifyListeners();
      },
    ),
    const SizedBox(height: CustomSpacer.medium),
  ];

  @override
  List<Widget> taxIdFields(BuildContext context) {
    final required = _customerTypeId == _contribuyente;
    return [
      TextfieldTheme(
        controlador: _dvController,
        texto: '${AppLocale.dv.getString(context)}${required ? ' *' : ''}',
        colorEmpty: required && _dvController.text.isEmpty,
        inputType: TextInputType.text,
      ),
      const SizedBox(height: CustomSpacer.medium),
    ];
  }

  @override
  void clear() => _dvController.clear();
}
