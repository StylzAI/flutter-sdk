import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense_example/app.dart';
import 'package:stylz_sense_example/catalogue.dart';
import 'package:stylz_sense_example/styling.dart';

void main() {
  testWidgets('the store works with only a few products of its own', (tester) async {
    catalogue
      ..clear()
      ..add(const Product(
        url: 'https://store.example/products/linen-shirt',
        title: 'Linen Shirt',
        category: 'Shirts',
      ));
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ExampleApp(demoServer: createDemoServer(delays: false)));
    await tester.pumpAndSettle();
    expect(find.text('Shirts'), findsOneWidget);
    expect(find.text('Sarees'), findsNothing);
    await tester.tap(find.text('Shirts'));
    await tester.pumpAndSettle();
    expect(find.text('Linen Shirt'), findsOneWidget);
  });
}
