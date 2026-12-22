import 'package:flutter_test/flutter_test.dart';
import 'package:primware/API/endpoint.dart';
import 'package:primware/API/pos.api.dart';
import 'package:primware/API/token.api.dart';
import 'package:primware/views/Home/order/pending_boleta_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Base.baseURL = 'https://example.invalid';
    Token.client = 11;
    Token.organitation = 12;
    POS.cPosID = 100;
  });

  final store = PendingBoletaStore.instance;

  test('agrega, actualiza sin duplicar y elimina', () async {
    await store.upsert(orderId: 1, invoiceId: 10, documentNo: '80006');
    await store.upsert(orderId: 2);
    await store.upsert(orderId: 1, provisionalPrinted: true);

    var items = await store.load();
    expect(items.map((i) => i.orderId).toSet(), {1, 2});
    final first = items.firstWhere((i) => i.orderId == 1);
    expect(first.invoiceId, 10);
    expect(first.documentNo, '80006');
    expect(first.provisionalPrinted, true);
    expect(store.count.value, 2);
    expect(store.orderIds.value, {1, 2});

    // Imprimir otra vez sin provisorio no borra que ya se entregó uno.
    await store.upsert(orderId: 1);
    expect((await store.load()).firstWhere((i) => i.orderId == 1).provisionalPrinted, true);

    await store.remove(1);
    items = await store.load();
    expect(items.map((i) => i.orderId), [2]);
    expect(await store.contains(1), false);
    expect(await store.contains(2), true);
  });

  test('cada POS tiene sus propias pendientes', () async {
    await store.upsert(orderId: 1);
    POS.cPosID = 101;
    expect(await store.load(), isEmpty);
    expect(store.count.value, 0);
    POS.cPosID = 100;
    expect((await store.load()).length, 1);
  });

  test('datos corruptos: lista vacía sin excepción', () async {
    await store.upsert(orderId: 1);
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getKeys().single;
    await prefs.setString(key, '{no es json');
    expect(await store.load(), isEmpty);
  });
}
