import 'package:flutter_test/flutter_test.dart';
import 'package:primware/shared/rut.dart';

void main() {
  test('normaliza puntos, espacios, guion y k minúscula', () {
    expect(Rut.normalize('12.345.678-5'), '12345678-5');
    expect(Rut.normalize(' 123456785 '), '12345678-5');
    expect(Rut.normalize('11.111.111-1'), '11111111-1');
    expect(Rut.normalize('10.000.013-k'), '10000013-K');
    expect(Rut.normalize('1.000.005-K'), '1000005-K');
  });

  test('rechaza dígito verificador incorrecto o formato inválido', () {
    expect(Rut.normalize('12.345.678-9'), isNull);
    expect(Rut.normalize('abc'), isNull);
    expect(Rut.normalize(''), isNull);
    expect(Rut.normalize(null), isNull);
    expect(Rut.normalize('12345-6'), isNull); // menos de 6 dígitos en el cuerpo
    expect(Rut.normalize('123456789-0'), isNull); // más de 8 dígitos en el cuerpo
  });

  test('RUT genérico de consumidor final es válido', () {
    expect(Rut.normalize(Rut.genericConsumer), Rut.genericConsumer);
  });
}
