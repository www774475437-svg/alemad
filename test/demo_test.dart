import 'package:alemad/data/repository.dart';
import 'package:alemad/screens/demo_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('demo mode: a question is asked, answered and published, and a comment is reported and deleted', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.runAsync(() async => Repository.instance.load(await SharedPreferences.getInstance()));
    t.view.physicalSize = const Size(1200, 9000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: DemoScreen())));
    await t.enterText(find.byType(TextField).first, 'ما حكم كذا وكذا؟');
    await t.tap(find.byType(FloatingActionButton).first);
    await t.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('ما حكم كذا وكذا؟'), findsOneWidget);
    await t.tap(find.textContaining('تعليق للتجربة'));
    await t.pumpAndSettle();
    await t.tap(find.text('أبلغ عن هذا التعليق'));
    await t.pumpAndSettle(const Duration(seconds: 1));
    await t.tap(find.textContaining('Staff'));
    await t.pumpAndSettle();
    expect(find.textContaining('بلاغ 1'), findsOneWidget);
    await t.tap(find.textContaining('تعليق للتجربة'));
    await t.pumpAndSettle();
    await t.tap(find.text('احذف التعليق'));
    await t.pumpAndSettle();
    expect(find.textContaining('تعليق للتجربة'), findsNothing);
    await t.tap(find.text('ما حكم كذا وكذا؟'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'الجواب كذا');
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('إرسال الرد ونشره'));
    await t.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('ما نُشر في التجربة'), findsOneWidget);
    await t.tap(find.textContaining('User'));
    await t.pumpAndSettle();
    expect(find.text('الجواب كذا'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
  });
}
