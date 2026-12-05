import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:graceway_ministries_app/main.dart';

void main() {
  testWidgets('App renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const GracewayApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
