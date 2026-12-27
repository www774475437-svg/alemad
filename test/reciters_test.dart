import 'package:alemad/services/cloud.dart';
import 'package:alemad/services/reciters.dart';
import 'package:alemad/services/store_care.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the sheikh hides, shows, orders, renames and adds', () async {
    SharedPreferences.setMockInitialValues({'quran_reciter': 'Husary_128kbps'});
    final r = Reciters.I;
    r.save = (id, data, what) async {
      expect(id, 'reciters');
      Cloud.instance.reciters = data;
      return null;
    };
    await r.load();
    expect(r.everything.length, greaterThan(290));
    expect(r.everything.map((e) => e.id).toSet().length, r.everything.length);
    expect(r.current.name, 'محمود خليل الحصري');
    final off = r.everything.firstWhere((e) => e.off);
    expect(r.visible.any((e) => e.id == off.id), false);
    await r.setHidden(off, false);
    expect(r.visible.any((e) => e.id == off.id), true);
    await r.setHidden(off, true);
    expect(r.visible.any((e) => e.id == off.id), false);

    final h = r.current;
    await r.setHidden(h, true);
    expect(r.visible.any((e) => e.id == h.id), false);
    expect(r.current.id, r.visible.first.id);
    await r.setHidden(h, false);
    expect(r.current.id, h.id);

    List<String> ids() => [for (final e in r.everything) e.id];
    final was = ids();
    final x = r.everything[40];
    await r.move(x, 0);
    expect(ids().first, x.id);
    expect(ids().skip(1).toList(), [...was]..remove(x.id));
    await r.move(x, 1);
    expect(ids().take(2).toList(), [was[0], x.id]);
    await r.move(x, -1);
    expect(ids().first, x.id);
    final y = r.everything[20], before = ids();
    await r.move(y, -1);
    expect(ids()[19], y.id);
    expect(ids().toSet(), before.toSet());
    await r.move(y, 1);
    expect(ids(), before);

    await r.rename(y, 'اسم جديد');
    expect(r.everything[20].name, 'اسم جديد');
    await r.add('قارئ', 'https://a.b/c/001.mp3', false);
    final n = r.everything.firstWhere((e) => e.added);
    expect(n.surahUrl(2), 'https://a.b/c/002.mp3');
    await r.move(n, 0);
    await r.remove(n);
    expect(r.everything.any((e) => e.added), false);
    expect(ids(), before);
  });

  test('which copy is newer, and the days of the marks', () {
    expect(StoreCare.isNewer('2.2.0', '2.1.9'), true);
    expect(StoreCare.isNewer('2.2', '2.2.0'), false);
    expect(StoreCare.isNewer('2.10.0', '2.9.0'), true);
    expect(StoreCare.isNewer('1.8.0', '2.2.0'), false);
    expect([for (var i = 0; i < 4; i++) StoreCare.rateDay(i)], [2, 14, 30, 60]);
  });
}
