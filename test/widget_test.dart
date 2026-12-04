
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:graceway_ministries_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Graceway app renders without crashing',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GracewayApp());

      expect(find.byType(GracewayApp), findsOneWidget);
      expect(find.byType(MaterialApp), findsOneWidget);
    },
  );
}
