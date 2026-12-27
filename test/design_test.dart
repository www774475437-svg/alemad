import 'package:alemad/services/design.dart';
import 'package:alemad/ui/board.dart' show kinds;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('as it came: the first design, without what stands in the bar', () {
    final p = Plan.of(const {});
    final home = [for (final b in p.boards['home']!) b.id];
    expect(home.length, 12);
    expect(home.contains('ask') || home.contains('lessons'), false);
    expect(p.rowsShown.take(2), ['mutun', 'radio']);
    expect(p.rowsShown.contains('prayer'), false);
    expect(p.barShown, ['home', 'lessons', 'live', 'ask', 'quran', 'library']);
    expect(kinds.keys.toSet(), Plan.known);
    for (final l in Plan.first.values) {
      expect(l.every(Plan.known.contains), true);
    }
  });

  test('what he arranged comes back the same', () {
    final p = Plan.of(const {}).clone();
    p.boards['home']!.insert(0, p.boards['home']!.removeLast().copy(size: BtnSize.big, color: () => 0xFF112233, color2: () => 0xFF445566, line: true, round: true, name: 'اسم', icon: 'star'));
    p.rows.insert(0, p.rows.removeLast());
    p.rowsOff.remove('stats');
    p.barOff.add('ask');
    final q = p.clone();
    expect(q.toMap(), p.toMap());
    expect(q.boards['home']!.first.size, BtnSize.big);
    expect(q.rowsShown.first, 'stats');
    expect(q.rowsShown.contains('prayer'), false);
    expect(q.barShown.contains('ask'), false);
  });

  test('broken or older writing does not harm', () {
    final p = Plan.of({
      'boards': {'home': [{'id': 'nothing'}, {'id': 'bio', 's': 99}, 'x']},
      'rows': ['videos', 'board', 'gone'],
      'bar': ['library', 'home'],
      'barOff': ['home', 'live', 'library'],
    });
    expect([for (final b in p.boards['home']!) b.id], ['bio']);
    expect(p.rows.toSet(), Plan.rowNames.keys.toSet());
    expect(p.bar.first, 'home');
    expect(p.barShown.contains('live'), true);
  });

  test('no two buttons share a place, whatever their sizes', () {
    for (final cols in [4, 6]) {
      for (var seed = 0; seed < 200; seed++) {
        final items = [for (var i = 0; i < 14; i++) Btn('b$i', size: BtnSize.values[(seed * 7 + i * (seed % 5 + 1)) % 4])];
        final (at, rows) = packButtons(items, cols);
        final seen = <(int, int)>{};
        for (final (x, y, w, h) in at) {
          expect(x >= 0 && x + w <= cols && y + h <= rows, true);
          for (var a = x; a < x + w; a++) {
            for (var b = y; b < y + h; b++) {
              expect(seen.add((a, b)), true);
            }
          }
        }
      }
    }
  });
}
