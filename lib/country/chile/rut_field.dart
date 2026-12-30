import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';

import '../../localization/app_locale.dart';
import '../../shared/custom_textfield.dart';
import 'rut.dart';

/// Mensaje de error para un campo de RUT, o `null` si el RUT es válido.
///
/// [wrongCheckDigitTemplate] debe contener `{dv}`, que se reemplaza por el dígito correcto.
String? rutErrorMessage(
  RutValidation validation, {
  required String requiredMessage,
  required String invalidMessage,
  required String wrongCheckDigitTemplate,
}) {
  switch (validation.status) {
    case RutStatus.valid:
      return null;
    case RutStatus.empty:
      return requiredMessage;
    case RutStatus.wrongCheckDigit:
      return wrongCheckDigitTemplate.replaceAll('{dv}', validation.expectedCheckDigit ?? '');
    case RutStatus.invalid:
      return invalidMessage;
  }
}

/// Campo de RUT compartido por ajustes de la organización y los formularios de cliente.
///
/// - Muestra bajo el campo por qué el RUT no es válido (vacío, formato o DV, con el DV
///   correcto sugerido).
/// - Al salir del campo o al confirmar, si el RUT es válido lo reescribe con puntos para
///   mostrarlo (`27.703.588-K`). Lo que se guarda sigue siendo [Rut.normalize] (`27703588-K`).
class RutField extends StatefulWidget {
  const RutField({super.key, required this.controller, required this.label, this.icon});

  final TextEditingController controller;
  final String label;
  final IconData? icon;

  @override
  State<RutField> createState() => _RutFieldState();
}

class _RutFieldState extends State<RutField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) _formatForDisplay();
  }

  void _formatForDisplay() {
    final formatted = Rut.format(widget.controller.text);
    if (formatted == null || formatted == widget.controller.text) return;
    widget.controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final validation = Rut.validate(value.text);
        return TextfieldTheme(
          controlador: widget.controller,
          focusNode: _focusNode,
          texto: widget.label,
          pista: AppLocale.rutHint.getString(context),
          icono: widget.icon,
          maxLines: 1,
          inputType: TextInputType.text,
          colorEmpty: !validation.isValid,
          onSubmitted: (_) => _formatForDisplay(),
          errorText: rutErrorMessage(
            validation,
            requiredMessage: AppLocale.requiredField.getString(context),
            invalidMessage: AppLocale.invalidRut.getString(context),
            wrongCheckDigitTemplate: AppLocale.rutWrongCheckDigit.getString(context),
          ),
        );
      },
    );
  }
}
