import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primware/shared/custom_dropdown.dart';

void main() {
  Future<double> menuHeight(WidgetTester tester, {required bool shrinkMenu}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchableDropdown<String>(
            value: 'CL',
            options: const [
              {'id': 'PA', 'name': 'Panamá'},
              {'id': 'CL', 'name': 'Chile'},
            ],
            showSearchBox: false,
            shrinkMenu: shrinkMenu,
            labelText: 'Localización',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SearchableDropdown<String>));
    await tester.pumpAndSettle();
    expect(find.text('Panamá'), findsOneWidget);
    final height = tester.getSize(find.ancestor(of: find.text('Panamá'), matching: find.byType(Material)).first).height;
    // El paquete falla si se desmonta con el menú abierto.
    await tester.tap(find.text('Panamá'));
    await tester.pumpAndSettle();
    return height;
  }

  testWidgets('shrinkMenu ajusta el menú a sus opciones', (tester) async {
    expect(await menuHeight(tester, shrinkMenu: true), lessThan(150));
  });

  testWidgets('sin shrinkMenu el menú conserva el alto máximo', (tester) async {
    expect(await menuHeight(tester, shrinkMenu: false), 350);
  });
}
