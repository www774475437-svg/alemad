/// The Hijri date by the Umm al-Qura calendar, the one the sheikh dates his
/// posts by (the same table is in tool/hijri.py). Days before 1438 and after
/// 1500 fall back on the arithmetic calendar, which can differ by a day.
class Hijri {
  final int year, month, day;
  const Hijri(this.year, this.month, this.day);

  static const months = [
    'محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
    'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة',
  ];

  static const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  static const _greg = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  // For each year from 1438, which months have 30 days (bit 0 = Muharram).
  static const _firstYear = 1438;
  static final _first = DateTime.utc(2016, 10, 2);
  static const _long = [
    1181, 2397, 698, 1461, 1450, 3413, 2714, 2350, 622, 1373, 2778, 1748, 1701, 1355, 2711, 1358, 2734, 1452, 2985, 3474, 2853,
    1611, 3243, 1370, 2901, 1746, 3749, 3658, 2709, 1325, 2733, 876, 1881, 1746, 1685, 1325, 2651, 1210, 2490, 948, 2921, 2898,
    2726, 1206, 2413, 748, 1753, 3762, 3412, 3370, 2646, 1198, 2413, 3434, 2900, 2857, 2707, 1323, 2647, 1334, 2741, 1706, 3731, //
  ];

  static Hijri? _table(DateTime d) {
    var left = DateTime.utc(d.year, d.month, d.day).difference(_first).inDays;
    if (left < 0) return null;
    for (var i = 0; i < _long.length; i++) {
      for (var m = 0; m < 12; m++) {
        final n = 29 + (_long[i] >> m & 1);
        if (left < n) return Hijri(_firstYear + i, m + 1, left + 1);
        left -= n;
      }
    }
    return null;
  }

  /// The day, the Hijri date and the other one, from 'yyyy-mm-dd'; '' when it is not a date.
  static String long(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? '' : '${_days[d.weekday - 1]} ${Hijri.from(d)}، الموافق ${d.day} ${_greg[d.month - 1]} ${d.year} م';
  }

  factory Hijri.from(DateTime d) {
    final known = _table(d);
    if (known != null) return known;
    final a = (14 - d.month) ~/ 12;
    final y = d.year + 4800 - a;
    final m = d.month + 12 * a - 3;
    final jd = d.day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
    var l = jd - 1948440 + 10632;
    final n = (l - 1) ~/ 10631;
    l = l - 10631 * n + 354;
    final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) + (l ~/ 5670) * ((43 * l) ~/ 15238);
    l = l - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
    final hm = (24 * l) ~/ 709;
    final hd = l - (709 * hm) ~/ 24;
    final hy = 30 * n + j - 30;
    return Hijri(hy, hm, hd);
  }

  /// From 'yyyy-mm-dd'; null when the text is not a date.
  static Hijri? parse(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? null : Hijri.from(d);
  }

  @override
  String toString() => '$day ${months[(month - 1).clamp(0, 11)]} $year هـ';

  /// A greeting on the first days of Ramadan and on the two Eids.
  String? get greeting {
    if (month == 9 && day <= 2) return 'بلّغنا الله وإياكم رمضان، وتقبّل منا ومنكم الصيام والقيام.';
    if (month == 10 && day <= 3) return 'تقبّل الله منا ومنكم، وكل عام وأنتم بخير. عيد فطر مبارك.';
    if (month == 12 && day >= 10 && day <= 13) return 'تقبّل الله منا ومنكم، وكل عام وأنتم بخير. عيد أضحى مبارك.';
    return null;
  }
}
