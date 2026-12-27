"""The reciters of the mushaf, gathered once into assets/data/reciters.json (run by hand when the lists change).

kinds: a = verse by verse (…/001001.mp3), t = whole surahs with the time of every verse, s = whole surahs.
Each voice stands once for each kind of recitation: the timed copy comes before the others."""
import json, re, sys, urllib.request, os

ROOT = os.path.join(os.path.dirname(__file__), '..')
AYAH = [l.split('|') for l in '''Alafasy_128kbps|مشاري راشد العفاسي|مرتل
Abdul_Basit_Murattal_192kbps|عبد الباسط عبد الصمد|مرتل
Abdul_Basit_Mujawwad_128kbps|عبد الباسط عبد الصمد|مجود
Husary_128kbps|محمود خليل الحصري|مرتل
Husary_128kbps_Mujawwad|محمود خليل الحصري|مجود
Minshawy_Murattal_128kbps|محمد صديق المنشاوي|مرتل
Muhammad_Ayyoub_128kbps|محمد أيوب|مرتل
Abdurrahmaan_As-Sudais_192kbps|عبد الرحمن السديس|مرتل
Saood_ash-Shuraym_128kbps|سعود الشريم|مرتل
MaherAlMuaiqly128kbps|ماهر المعيقلي|مرتل
Ghamadi_40kbps|سعد الغامدي|مرتل
Yasser_Ad-Dussary_128kbps|ياسر الدوسري|مرتل
Fares_Abbad_64kbps|فارس عباد|مرتل
Nasser_Alqatami_128kbps|ناصر القطامي|مرتل
Abdullaah_3awwaad_Al-Juhaynee_128kbps|عبد الله الجهني|مرتل
Khaalid_Abdullaah_al-Qahtaanee_192kbps|خالد القحطاني|مرتل
Abu_Bakr_Ash-Shaatree_128kbps|أبو بكر الشاطري|مرتل
Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net|أحمد بن علي العجمي|مرتل
Hani_Rifai_192kbps|هاني الرفاعي|مرتل
Hudhaify_128kbps|علي الحذيفي|مرتل
Muhammad_Jibreel_128kbps|محمد جبريل|مرتل
Abdullah_Basfar_192kbps|عبد الله بصفر|مرتل
Ali_Jaber_64kbps|علي جابر|مرتل
Akram_AlAlaqimy_128kbps|أكرم العلاقمي|مرتل
Muhsin_Al_Qasim_192kbps|محسن القاسم|مرتل
Salaah_AbdulRahmaan_Bukhatir_128kbps|صلاح بو خاطر|مرتل
Mohammad_al_Tablaway_128kbps|محمد محمود الطبلاوي|مرتل
Mustafa_Ismail_48kbps|مصطفى إسماعيل|مرتل
Ibrahim_Akhdar_32kbps|إبراهيم الأخضر|مرتل
Ayman_Sowaid_64kbps|أيمن سويد|معلم
Yaser_Salamah_128kbps|ياسر سلامة|مرتل
Abdullah_Matroud_128kbps|عبد الله المطرود|مرتل
Mahmoud_Ali_Al_Banna_32kbps|محمود علي البنا|مرتل
aziz_alili_128kbps|عزيز عليلي|مرتل
Sahl_Yassin_128kbps|سهل ياسين|مرتل'''.split('\n')]
KEEP = 12  # the first reciters the app always had (their ids are what people have chosen): they never go


def get(u):
    r = urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0'})
    return json.load(urllib.request.urlopen(r, timeout=60))


# the same man, written another way in the other list
SAME = {'مشاري العفاسي': 'مشاري راشد العفاسي', 'شيخ أبو بكر الشاطري': 'أبو بكر الشاطري', 'عبد الله الجهني': 'عبدالله عواد الجهني', 'محسن القاسم': 'عبدالمحسن القاسم',
        'علي الحذيفي': 'علي بن عبدالرحمن الحذيفي', 'محمد محمود الطبلاوي': 'محمد الطبلاوي', 'أيمن رشدي سويد': 'أيمن سويد'}
# they stay hidden until the sheikh himself shows them (women who recite)
OFF = {'رضية عبدالرحمن', 'رقية سولونق', 'سابينة مامات'}


def key(n):
    n = re.sub('[\u064b-\u0652\u0640\\s]', '', n.split('(')[0])
    return re.sub('[أإآٱ]', 'ا', n).replace('ى', 'ي').replace('ة', 'ه')


def base(u):
    u = u.strip().replace('http://', 'https://')
    return u if u.endswith('/') else u + '/'


def parts(rewaya):
    """(riwaya, kind) out of «حفص عن عاصم - مرتل»."""
    s = rewaya.strip()
    kind = 'مجود' if 'مجود' in s else ('معلم' if 'معلم' in s else 'مرتل')
    riw = s.split(' - ')[0].strip()
    if 'حفص' in riw or not riw or 'المصحف' in riw or 'مصحف' in riw:
        riw = 'حفص عن عاصم'
    return riw, kind


reads = get('https://www.mp3quran.net/api/v3/ayat_timing/reads')
full = get('https://www.mp3quran.net/api/v3/reciters?language=ar')['reciters']
out, seen, bases = [], set(), set()
surahs = {}
for r in full:
    for m in r['moshaf']:
        surahs[base(m['server'])] = [int(x) for x in m['surah_list'].split(',') if x.strip()]


def add(i, name, riw, kind, k, b, read=None):
    name = SAME.get(name.strip(), name)
    riw = re.sub(r'\s+', ' ', riw)
    v = (key(name), riw, kind)
    if v in seen or b in bases:
        return
    seen.add(v); bases.add(b)
    e = {'i': i, 'n': re.sub(r'\s+', ' ', name).strip(), 'k': k, 'b': b}
    if riw != 'حفص عن عاصم': e['r'] = riw
    if kind != 'مرتل': e['s'] = kind
    if read: e['t'] = read
    if e['n'] in OFF: e['off'] = 1
    l = surahs.get(b)
    if k != 'a' and l and len(set(l)) < 114: e['has'] = sorted(set(l))
    out.append(e)


for f, n, s in AYAH[:KEEP]:
    add(f, n, 'حفص عن عاصم', s, 'a', f'https://everyayah.com/data/{f}/')
add('st:hajuri', 'يحيى الحجوري', 'حفص عن عاصم', 'مرتل', 't', 'https://quran-align.www774475437.workers.dev/a/hajuri/', 90001)
for r in reads:
    add(f"tm:{r['id']}", r['name'], *parts(r['rewaya']), 't', base(r['folder_url']), r['id'])
for f, n, s in AYAH[KEEP:]:
    add(f, n, 'حفص عن عاصم', s, 'a', f'https://everyayah.com/data/{f}/')
for r in full:
    for m in r['moshaf']:
        add(f"mq:{m['id']}", r['name'], *parts(m['name']), 's', base(m['server']))
# the well-known ones first, then the rest of حفص by name, then the other riwayat
head = out[:KEEP + 1]
out = head + sorted(out[KEEP + 1:], key=lambda e: (e.get('r', '') != '', e.get('r', ''), key(e['n']).removeprefix('ال'), 'ast'.index(e['k'])))
p = os.path.join(ROOT, 'assets/data/reciters.json')
open(p, 'w', encoding='utf-8').write(json.dumps(out, ensure_ascii=False, separators=(',', ':')))
from collections import Counter
print(len(out), os.path.getsize(p), Counter(e['k'] for e in out), Counter(e.get('r', 'حفص') for e in out).most_common(8))
