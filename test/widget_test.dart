import 'package:flutter_test/flutter_test.dart';

import 'package:safetrack/main.dart';

void main() {
  testWidgets('SafeTrack app builds', (WidgetTester tester) async {
    await tester.pumpWidget(const SafeTrackApp());
    expect(find.text('SafeTrack Home'), findsOneWidget);
  });
}