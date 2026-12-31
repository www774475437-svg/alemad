
import 'package:alemad/services/cloud.dart';
import 'package:alemad/widgets/to_channel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the date under a message: shown, written in his own words, taken away', (t) async {
    Cloud.instance.isFullAdmin = true;
    Object v = true;
    final key = GlobalKey();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RepaintBoundary(
                key: key,
                child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: StatefulBuilder(builder: (c, set) => DateSwitch(value: v, at: DateTime(2026, 12, 31), onChanged: (x) => set(() => v = x))))))));
    expect(find.text('الخميس 22 رجب 1448 هـ، الموافق 31 ديسمبر 2026 م'), findsOneWidget);
    await t.tap(find.text('تعديل'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'كُتب ليلة الجمعة');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(v, 'كُتب ليلة الجمعة');
    expect(find.text('كُتب ليلة الجمعة'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(v, false);
    expect(find.text('تصل الرسالة إلى القناة بلا تاريخ'), findsOneWidget);
    Cloud.instance.isFullAdmin = false;
  });
}
