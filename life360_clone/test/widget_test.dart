import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:life360_clone/main.dart';

void main() {
  testWidgets('shows the two-person dashboard', (WidgetTester tester) async {
    await tester.pumpWidget(const Life360CloneApp());

    expect(find.text('Two-person circle'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(SegmentedButton<DashboardSection>), findsOneWidget);
  });
}
