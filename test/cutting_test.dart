import 'package:alemad/services/cutting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Cutting make() => Cutting([const Piece('r', 0, 100)], [const Piece('r', 0, 100)]);
  test('split, drop, move, undo', () {
    final c = make();
    expect(c.split(30), true);
    expect(c.split(60), true);
    expect(c.pieces.length, 3);
    expect(c.split(60), false);
    c.drop(1);
    expect(c.length, 70);
    expect(c.at(30.5), (1, .5));
    c.move(1, -1);
    expect(c.pieces.first.a, 60);
    expect(c.toKeep('r'), [[60.0, 100.0], [0.0, 30.0]]);
    c.undo(); c.undo(); c.undo(); c.undo();
    expect(c.isWhole, true);
    expect(c.toKeep('r'), null);
    c.redo();
    expect(c.pieces.length, 2);
  });
  test('remove in the middle, over pieces, at the ends', () {
    final c = make();
    c.remove(10, 20);
    expect('${c.pieces}', '[r[0.00–10.00], r[20.00–100.00]]');
    c.remove(5, 15); // over the join
    expect('${c.pieces}', '[r[0.00–5.00], r[25.00–100.00]]');
    c.remove(0, 2);
    expect(c.pieces.first.a, 2);
    c.remove(70, 999);
    expect(c.length, closeTo(70, .001));
    expect(make().remove(0, 100), false);
    final d = Cutting([const Piece('r', 0, 10), const Piece('q', 0, 10), const Piece('r', 50, 60)], [const Piece('r', 0, 100)]);
    d.remove(12, 14);
    expect('${d.pieces}', '[r[0.00–10.00], q[0.00–2.00], q[4.00–10.00], r[50.00–60.00]]');
  });
  test('silences are one step', () {
    final w = [for (var i = 0; i < 10000; i++) (i > 2000 && i < 2500) || (i > 7000 && i < 7300) ? 5 : 400 + i % 90];
    final c = make(), g = c.silences({'r': w});
    expect(g.length, 2);
    c.removeAll(g);
    expect(c.length, closeTo(100 - 5 - 3 + .9, .1));
    c.undo();
    expect(c.isWhole, true);
  });
}
