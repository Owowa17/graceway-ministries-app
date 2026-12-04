
import 'package:flutter_test/flutter_test.dart';
import 'package:graceway_ministries_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Graceway app renders without crashing',
      (WidgetTester tester) async {
    // Render the application.
    await tester.pumpWidget(const GracewayApp());

    // Confirm the app root is present.
    expect(find.byType(GracewayApp), findsOneWidget);

    // Confirm the app has rendered its Material structure.
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
