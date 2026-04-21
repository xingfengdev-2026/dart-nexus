import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nexus/main.dart';
import 'package:nexus/providers/app_provider.dart';

void main() {
  testWidgets('App bootstrap smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const App(),
      ),
    );
    await tester.pump();

    expect(find.text('Nexus'), findsOneWidget);
  });
}
