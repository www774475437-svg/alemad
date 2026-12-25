/// One kept piece: from the second [a] to the second [b] of the recording [rec].
class Piece {
  final String rec;
  final double a, b;
  const Piece(this.rec, this.a, this.b);
  double get len => b - a;
  @override
  String toString() => '$rec[${a.toStringAsFixed(2)}–${b.toStringAsFixed(2)}]';
}

/// One word, and when it was said in its recording. [line]: the line it is of, [i]: its place in that line.
class Word {
  final String text;
  final double at, end;
  final int line, i;
  const Word(this.text, this.at, this.end, this.line, this.i);
}

/// The cutting of a recording, as a film is cut: pieces in the order they are heard. Every change can be taken
/// back, and nothing is lost of the recording itself. All times here are seconds of what is heard after the cutting,
/// unless they are said to be «of the recording».
class Cutting {
  List<Piece> pieces;
  final _back = <List<Piece>>[], _on = <List<Piece>>[];
  final List<Piece> whole;
  Cutting(this.pieces, this.whole);

  /// Nothing shorter than this is left as a piece of its own.
  static const least = .04;

  double get length => pieces.fold(0, (a, p) => a + p.len);
  bool get canUndo => _back.isNotEmpty;
  bool get canRedo => _on.isNotEmpty;
  bool get changed => _back.isNotEmpty;
  bool get isWhole => pieces.length == 1 && pieces.first.rec == whole.first.rec && pieces.first.a < .03 && pieces.first.b > whole.first.b - .05;

  bool _put(List<Piece> l) {
    final clean = [for (final p in l) if (p.len >= least) p];
    if (clean.isEmpty) return false;
    _back.add(pieces);
    if (_back.length > 200) _back.removeAt(0);
    _on.clear();
    pieces = clean;
    return true;
  }

  void undo() {
    if (_back.isEmpty) return;
    _on.add(pieces);
    pieces = _back.removeLast();
  }

  void redo() {
    if (_on.isEmpty) return;
    _back.add(pieces);
    pieces = _on.removeLast();
  }

  bool reset() => _put(List.of(whole));

  /// Which piece is heard at [t], and how far into it.
  (int, double) at(double t) {
    var x = t;
    for (var i = 0; i < pieces.length; i++) {
      if (x < pieces[i].len || i == pieces.length - 1) return (i, x.clamp(0, pieces[i].len));
      x -= pieces[i].len;
    }
    return (0, 0);
  }

  /// Where the piece [i] begins.
  double startOf(int i) => pieces.take(i).fold(0, (a, p) => a + p.len);

  bool split(double t) {
    final (i, x) = at(t);
    final p = pieces[i];
    if (x < least || p.len - x < least) return false;
    return _put([...pieces.take(i), Piece(p.rec, p.a, p.a + x), Piece(p.rec, p.a + x, p.b), ...pieces.skip(i + 1)]);
  }

  /// Takes out what is heard between [t0] and [t1].
  bool remove(double t0, double t1) {
    if (t1 < t0) return remove(t1, t0);
    final out = <Piece>[];
    var s = 0.0;
    for (final p in pieces) {
      final e = s + p.len;
      if (t0 >= e || t1 <= s) {
        out.add(p);
      } else {
        if (t0 > s) out.add(Piece(p.rec, p.a, p.a + t0 - s));
        if (t1 < e) out.add(Piece(p.rec, p.a + t1 - s, p.b));
      }
      s = e;
    }
    return _put(out);
  }

  bool drop(int i) => pieces.length > 1 && _put([...pieces]..removeAt(i));
  bool move(int i, int by) {
    final j = i + by;
    if (j < 0 || j >= pieces.length) return false;
    final l = [...pieces];
    l.insert(j, l.removeAt(i));
    return _put(l);
  }

  bool add(Piece p, [int? before]) => _put([...pieces]..insert(before ?? pieces.length, p));

  /// Takes out several stretches at once (as one step), given in seconds of what is heard now.
  bool removeAll(List<(double, double)> gaps) {
    final was = pieces, back = _back.length;
    var any = false;
    for (final g in [...gaps]..sort((a, b) => b.$1.compareTo(a.$1))) {
      any = remove(g.$1, g.$2) || any;
    }
    if (!any) return false;
    _back.removeRange(back, _back.length);
    _back.add(was);
    return true;
  }

  /// The quiet stretches longer than [min] seconds, leaving a breath of [leave] at each. [wave]: loudness of each
  /// recording, a hundred times a second.
  List<(double, double)> silences(Map<String, List<int>> wave, {double min = 1.4, double leave = .45}) {
    final out = <(double, double)>[];
    var s = 0.0;
    for (final p in pieces) {
      final w = wave[p.rec];
      if (w != null && w.isNotEmpty) {
        final sorted = [...w]..sort();
        final loud = sorted[(sorted.length * .9).floor()], still = sorted[(sorted.length * .08).floor()];
        final limit = still + (loud - still) * .12;
        var from = -1;
        final i0 = (p.a * 100).round(), i1 = (p.b * 100).round().clamp(0, w.length);
        for (var i = i0; i <= i1; i++) {
          final quiet = i < i1 && w[i] <= limit;
          if (quiet && from < 0) from = i;
          if (!quiet && from >= 0) {
            if (i - from >= min * 100) out.add((s + from / 100 - p.a + leave / 2, s + i / 100 - p.a - leave / 2));
            from = -1;
          }
        }
      }
      s += p.len;
    }
    return out;
  }

  /// As the server takes it: null for the whole recording.
  List<List<Object>>? toKeep(String own) => isWhole ? null : [for (final p in pieces) [p.a, p.b, if (p.rec != own) p.rec]];
}
