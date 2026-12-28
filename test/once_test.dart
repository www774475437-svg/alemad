import 'package:alemad/data/hijri.dart';
import 'package:alemad/data/models.dart';
import 'package:alemad/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Fatwa _f(String id, [String a = 'نص']) =>
    Fatwa(id: id, chapter: 'x', type: 'article', title: id, question: '', answer: a, tags: const [], date: '2026-12-28', source: '');

void main() {
  test('the Hijri date is the one the sheikh writes', () {
    expect('${Hijri.parse('2026-12-23')}', '14 رجب 1448 هـ');
    expect('${Hijri.parse('2026-12-17')}', '8 رجب 1448 هـ');
    expect('${Hijri.parse('2026-04-05')}', '17 شوال 1447 هـ');
    expect(Hijri.long('2026-12-28'), 'الاثنين 19 رجب 1448 هـ، الموافق 28 ديسمبر 2026 م');
    expect(Hijri.long(''), '');
  });

  test('what is on the site and in the channel shows once, and what was saved stays', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'favorites': ['tg-7905'], 'readLater': <String>[]});
    final r = Repository.instance;
    await r.load(await SharedPreferences.getInstance());
    r.addLive([_f('tg-7905'), _f('site-posts-40'), _f('tg-1'), _f('site-posts-31'), _f('site-posts-31')], const []);
    r.setTwins({'tg-7905': 'site-posts-40', 'tg-1': 'site-missing'});
    final ids = [for (final f in r.fatwas) f.id];
    expect(ids.where((i) => i == 'tg-7905'), isEmpty);
    expect(ids.where((i) => i == 'site-posts-40').length, 1);
    expect(ids.where((i) => i == 'site-posts-31').length, 1);
    expect(ids, contains('tg-1')); // its twin is not here: it stays
    expect(r.findById('tg-7905')?.id, 'site-posts-40'); // old links still open
    expect(r.favoriteFatwas.map((f) => f.id), contains('site-posts-40'));
    r.addLive([_f('tg-7905', 'مرة أخرى')], const []);
    expect(r.fatwas.where((f) => f.id == 'tg-7905'), isEmpty);
  });

  test('a poem kept as a picture', () {
    final f = Fatwa.fromJson({'id': 'site-poems-24', 'answer': 'هذا المكتوب محفوظ صورةً في موقع الشيخ، وتظهر', 'img': ['https://x/a.jpg']});
    expect(f.answer, '');
    expect(f.images.single, 'https://x/a.jpg');
  });
}
