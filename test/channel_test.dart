import 'package:alemad/data/models.dart';
import 'package:alemad/widgets/to_channel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Fatwa _f(String id, String q, String date) =>
    Fatwa(id: id, chapter: 'x', type: 'fatwa', title: id, question: q, answer: 'ج', tags: const [], date: date, source: '');

void main() {
  test('the same question is known even when written a little differently', () {
    final all = [
      _f('a', 'يا شيخ ما حكم البسملة قبل الوضوء', '2026-12-28'),
      _f('b', 'السلام عليكم\nما حكم الجهاد بدون إذن الوالدين؟', '2026-12-28'),
      _f('c', 'السلام عليكم ما حكم الجهاد بدون اذن الوالدين', '2026-12-29'),
    ];
    expect(publishedTwin('يا شيخ، ما حُكم البسملة قبل الوضوء؟', among: all)?.id, 'a');
    expect(publishedTwin('السلام عليكم ما حكم الجهاد بدون إذن الوالدين', among: all)?.id, 'c'); // the newest
    expect(publishedTwin('ما حكم الأكل واقفًا', among: all), isNull);
    expect(publishedTwin('', among: all), isNull);
  });

  testWidgets('a request that did not go is offered again until it goes', (t) async {
    var n = 0;
    bool? sent;
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () async => sent = await offerChannel(c, send: () async => ++n < 2 ? 'x' : null), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('نُشر في التطبيق فقط'), findsOneWidget);
    await t.tap(find.text('انشره في القناة الآن'));
    await t.pumpAndSettle();
    expect(find.text('لم يصل إلى القناة'), findsOneWidget);
    await t.tap(find.text('أعد المحاولة'));
    await t.pumpAndSettle();
    expect((n, sent), (2, true));
  });
}
