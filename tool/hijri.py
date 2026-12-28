"""The Hijri date by the Umm al-Qura calendar (the one the sheikh dates his posts by)."""
import datetime as dt

# From 1 Muharram 1438 to the end of 1500: for each year, which months have 30 days (bit 0 = Muharram).
FIRST, YEAR = dt.date(2016, 10, 2), 1438
LONG = [1181, 2397, 698, 1461, 1450, 3413, 2714, 2350, 622, 1373, 2778, 1748, 1701, 1355, 2711, 1358, 2734, 1452, 2985, 3474, 2853,
        1611, 3243, 1370, 2901, 1746, 3749, 3658, 2709, 1325, 2733, 876, 1881, 1746, 1685, 1325, 2651, 1210, 2490, 948, 2921, 2898,
        2726, 1206, 2413, 748, 1753, 3762, 3412, 3370, 2646, 1198, 2413, 3434, 2900, 2857, 2707, 1323, 2647, 1334, 2741, 1706, 3731]
MONTHS = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة']
GREG = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر']
DAYS = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد']


def hijri(day):
    """(year, month, day) of a date, or None outside the table."""
    left = (day - FIRST).days
    if left < 0:
        return None
    for i, bits in enumerate(LONG):
        for m in range(12):
            n = 29 + (bits >> m & 1)
            if left < n:
                return YEAR + i, m + 1, left + 1
            left -= n
    return None


def words(day):
    """«الاثنين 19 رجب 1448 هـ، الموافق 28 ديسمبر 2026 م»"""
    h = hijri(day)
    g = f'{day.day} {GREG[day.month - 1]} {day.year} م'
    return f'{DAYS[day.weekday()]} ' + (f'{h[2]} {MONTHS[h[1] - 1]} {h[0]} هـ، الموافق {g}' if h else g)


def aden(ms):
    """The day in Yemen at a moment (milliseconds)."""
    return (dt.datetime.fromtimestamp(ms / 1000, dt.timezone.utc) + dt.timedelta(hours=3)).date()
