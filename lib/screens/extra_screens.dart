import 'package:flutter/material.dart' hide Icon;
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../data/repository.dart';
import '../services/store_care.dart';
import '../services/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'book_reader_screen.dart';
import '../ui/sf.dart';

/// «عن الشيخ»
class AboutSheikhScreen extends StatelessWidget {
  const AboutSheikhScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('عن الشيخ')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: ClipOval(child: AppLogo(size: 110)),
          ),
          const SizedBox(height: 16),
          const Text('الشيخ سلمان بن صالح العماد',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const Text('حفظه الله',
              textAlign: TextAlign.center, style: TextStyle(color: kGoldChip, fontSize: 16)),
          const SizedBox(height: 20),
          const _AboutText(),
          const SizedBox(height: 12),
          for (final b in repo.books.where((b) => b.title.contains('ترجمة')))
            Card(
              child: ListTile(
                leading: const Icon(Sf.menu_book, color: kGold),
                title: const Text('اقرأ ترجمة الشيخ كاملة'),
                subtitle: Text(b.title),
                trailing: const Icon(Sf.chevron_left),
                onTap: () => kIsWeb
                    ? openUrl(context, b.previewUrl)
                    : Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => BookReaderScreen(book: b))),
              ),
            ),
          const SizedBox(height: 12),
          for (final l in repo.sheikhLinks)
            Card(
              child: ListTile(
                leading: Icon(platformIcon(l.platform), color: kGold),
                title: Text(l.name),
                subtitle: l.url.isEmpty ? const Text('يُضاف قريباً') : null,
                enabled: l.url.isNotEmpty,
                onTap: () => openUrl(context, l.url),
              ),
            ),
        ],
      ),
    );
  }
}

/// QR code of the website, to print or share in groups.
class QrScreen extends StatelessWidget {
  const QrScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رمز الموقع (QR)')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('صوّر هذا الرمز بكاميرا الجوال ليفتح موقع الشيخ سلمان العماد',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.7)),
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: kGold, width: 3),
              ),
              child: QrImageView(
                data: AppConfig.siteUrl,
                size: 240,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: kGreen),
                dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.circle, color: kGreen),
                embeddedImage: const AssetImage('assets/icon/icon.png'),
                embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(52, 52)),
                errorCorrectionLevel: QrErrorCorrectLevel.H,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SelectableText(AppConfig.siteUrl,
              textAlign: TextAlign.center, textDirection: TextDirection.ltr),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Sf.share),
            label: const Text('انشر رابط التطبيق والموقع'),
            onPressed: () {
              Cloud.instance.countAppShare();
              Share.share(shareAppText());
            },
          ),
        ],
      ),
    );
  }
}

String shareAppText() => '📚 تطبيق الشيخ سلمان العماد\n'
    'أجوبة ومقالات وكتب الشيخ سلمان بن صالح العماد حفظه الله\n\n'
    '🌐 الموقع:\n${AppConfig.siteUrl}\n\n'
    '📱 التطبيق في جوجل بلاي:\n${AppConfig.playStoreUrl}';

/// Backup: export saved items/settings as text, import by pasting.
class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    void toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    return Scaffold(
      appBar: AppBar(title: const Text('النسخة الاحتياطية')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'احفظ محفوظاتك وقائمة «اقرأ لاحقاً» وإعداداتك، ثم أرجعها إذا غيّرت جوالك.',
            style: TextStyle(fontSize: 16, height: 1.8),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Sf.upload),
            label: const Text('حفظ نسخة احتياطية (مشاركة أو إرسال)'),
            onPressed: () => Share.share(repo.exportBackup(), subject: 'نسخة سلمان العماد الاحتياطية'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Sf.copy),
            label: const Text('نسخ النسخة الاحتياطية'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: repo.exportBackup()));
              toast('تم النسخ، احفظه في الملاحظات أو أرسله لنفسك');
            },
          ),
          const Divider(height: 40),
          const Text('للاسترجاع: انسخ نص النسخة الاحتياطية، ثم اضغط:',
              style: TextStyle(fontSize: 16)),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            icon: const Icon(Sf.download),
            label: const Text('استرجاع من النص المنسوخ'),
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              final ok = repo.importBackup(data?.text ?? '');
              toast(ok ? 'تم الاسترجاع بنجاح ✅' : 'النص المنسوخ ليس نسخة احتياطية صحيحة');
            },
          ),
        ],
      ),
    );
  }
}

/// Placeholder for features that need the online account (coming next).
class ComingSoonScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  final String text;
  const ComingSoonScreen({super.key, required this.title, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(icon, size: 72, color: kGold),
          const SizedBox(height: 16),
          const Text('عند التوفر بإذن الله',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.8)),
        ],
      ),
    );
  }
}


class _AboutText extends StatelessWidget {
  const _AboutText();

  static const _default = 'يجمع هذا التطبيق أجوبته ومقالاته وكتبه ورسائله الدعوية، '
      'مرتّبة على الأبواب ليسهل الرجوع إليها.';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cloud.instance,
        builder: (context, _) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              Cloud.instance.aboutText.isEmpty ? _default : Cloud.instance.aboutText,
              style: const TextStyle(fontSize: 16, height: 1.9),
            ),
          ),
        ),
      );
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سياسة الخصوصية')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          SelectableText(
            'تطبيق الشيخ سلمان العماد تطبيق علمي دعوي مجاني، لا إعلانات فيه، ولا تُباع بيانات مستخدميه ولا تُشارك مع أحد.\n\n'
            '• دون تسجيل: تُحفظ المحفوظات والإعدادات وسجل القراءة في جوالك فقط.\n\n'
            '• عند التسجيل: يُحفظ البريد والاسم (وصورة حساب جوجل إن دخلت به) لتعريف حسابك، '
            'وتُحفظ محفوظاتك وقائمة «اقرأ لاحقاً» على حسابك لترجع إليك في أي جوال.\n\n'
            '• «اسأل الشيخ»: يُحفظ نص سؤالك ليراه الشيخ والمشرفون ويردّوا عليه. '
            'وإذا نُشر الجواب في التطبيق فإنه يُنشر دون اسمك أو بريدك.\n\n'
            '• الإحصائيات: يُحسب عدد مرات فتح كل جواب، وتصويت «هل أفادك الجواب؟»، '
            'والكلمات التي لا توجد لها نتيجة في البحث، دون ربطها بحسابك.\n\n'
            '• مدة الاستخدام: يُحسب عدد المستخدمين في كل ساعة، والمدة التقريبية لبقاء كل جهاز في التطبيق، '
            'برقم لا يدلّ على صاحبه، دون رقم الهاتف أو البريد.\n\n'
            '• الموقع: يُطلب فقط إذا فتحتَ صفحة «مواقيت الصلاة والقبلة» بنفسك، ويُستعمل في جوالك وحده لحساب أوقات الصلاة واتجاه القبلة، ولا يُرسل ولا يُحفظ عندنا. ولك أن تختار مدينتك بيدك بدلاً منه.\n\n'
            '• الملف العام: لكل مسجّل رقم من ستة أرقام وملف عام فيه نقاطه وقراءته وأوسمته وما اختاره من اقتباسات، '
            'ولا يظهر فيه اسمه إلا إذا اختار «أضف اسمي»، ولا يظهر فيه بريده أبداً. والمتابعة وقائمة الأصدقاء لا تتيح المراسلة بين القرّاء.\n\n'
            '• التسجيلات الصوتية التي تنزّلها للاستماع بلا إنترنت تُحفظ في جوالك فقط.\n\n'
            '• تُحفظ البيانات في خدمة Firebase من جوجل.\n\n'
            '• حذف الحساب: من صفحة «حسابي» اضغط «حذف الحساب»، فيُحذف حسابك وأسئلتك ومحفوظاتك بعد 30 يوماً، '
            'ويمكنك استعادته قبل انقضائها بتسجيل الدخول والضغط على «استعادة حسابي».',
            style: TextStyle(fontSize: 16, height: 1.9),
          ),
        ],
      ),
    );
  }
}

/// «ما الجديد»: what each version added, newest first.
const whatsNew = <(String, List<String>)>[
  (
    '2.4.2',
    [
      'السؤال مظلَّل ومميَّز عن الجواب، وتحت كل جواب تاريخ نشره بالهجري والميلادي',
      'قصائد الشيخ المصورة كلها في قسم «القصائد»',
      'ما نُشر في الموقع وفي القناة يظهر مرة واحدة بلا تكرار',
      'التقويم الهجري على تقويم أم القرى',
      'الدرس الجديد يظهر في سلسلته أسرع',
    ],
  ),
  (
    '2.3.0',
    [
      'أزرار الأقسام كلها أمامك في الرئيسية، ومن أحب التصميم الآخر اختاره من الإعدادات',
      'التفريغ يمشي مع الصوت سطرًا سطرًا، وتضغط أي سطر فتسمعه',
      'ابحث بالذكاء الاصطناعي في دروس الشيخ وتفريغاتها، أو في كتب العلماء الثقات',
      '«أكمل من حيث توقفت»: آخر ما سمعت وما قرأت',
      'التسجيل التالي يُجهَّز قبل أن ينتهي الذي تسمعه، وتختار من السلسلة ما تنزّله',
      'الإذاعة أرتب، وعدد الحاضرين يظهر في البث المباشر',
    ],
  ),
  (
    '2.2.0',
    [
      'ترتيب جديد لكل الصفحات، والبحث والإعدادات في أعلى كل صفحة',
      'صفحة «تصفح»: المصحف والصلاة والأذكار والإحصائيات في مكان واحد',
      'نحو 300 تلاوة لقرّاء كثيرين، وتغيّر القارئ من شريط الاستماع نفسه',
      'المقالات والقصائد والوثائق في «المكتبة»، والفتاوى في «اسأل الشيخ»',
    ],
  ),
  (
    '2.1.0',
    [
      'إذا انتهى بث الشيخ ظهر لك ذلك في أعلى التطبيق، ومعه التسجيل إن أذن الشيخ بسماعه',
      'مواعيد البث الثابتة كل أسبوع، مع التذكير بها',
      'أقسام الصفحة الرئيسية لكل واحد منها لونه',
      'صفحة تسجيل دخول جديدة، وروابط المشاركة باسم الشيخ',
    ],
  ),
  ('2.0.0', [
    '«البث» بناء جديد: تعليقات وأسئلة، ورفع اليد، والموعد قبل البدء، و«ذكّرني»',
    'التسجيلات في سلاسل، ومعها كلام الشيخ مكتوبًا يمشي مع الصوت، وفقراتها، وتعليقاتها',
    'للشيخ: لوحة بث كاملة، ومحرر يقص التسجيل بالموجة أو بالكلمات',
    'شريط أحمر في أعلى التطبيق حين يبث الشيخ، ورابط واحد تشاركه فيدخل الناس البث',
    '«اسأل» في وسط الشريط: سؤالك يصل إلى الشيخ، وجوابه في مكانه',
  ]),
  ('1.9.1', [
    '«مفتاح العلوم» بترتيب جديد: سبعة مستويات في قائمة واحدة، وكل متن يُفتح من صفحته',
    'المرئيات تعمل داخل التطبيق',
  ]),
  ('1.9.0', [
    'خانة «البث»: يبثّ الشيخ بصوته مباشرة فتسمعه وتكتب في المجلس، ثم تجد التسجيل بعد نشره',
    '«الإذاعة»: مواد يختارها الشيخ تُبثّ على مدار الساعة',
    '«مفتاح العلوم» في أعلى الرئيسية: سبعة مستويات بأسماء متونها',
    'نجمة وملاحظة وتنزيل بجانب كل درس، و«تحميل الكل» للسلسلة',
    'إحصائيات قراءتك واستماعك وأذكارك، وصفحة واحدة لكل الإشعارات',
    'تصميم جديد للتطبيق كله بأزرار واحدة وألوان متناسقة، في الوضعين الفاتح والداكن',
    'مصحف المدينة سطرًا بسطر كالمطبوع، مع الاستماع وتتبّع الآية والتفسير والتكرار',
    'الدروس مرتبة على أبوابها، ولكل سلسلة صفحة تحفظ ما سمعته',
    'أذكار وأوقات صلاة أوضح، مع تنبيه عند دخول وقت الصلاة',
    'إشعار حين يرد الشيخ على سؤالك، وحين يبدأ بثًّا مباشرًا',
    'الصفحة الرئيسية تستمر معك كلما نزلت',
  ]),
  (
    '1.8.0',
    [
      'تصميم جديد مرتب: أيقونات ملوّنة متدرجة، وبطاقات زجاجية، والشريط السفلي شفاف تمرّ تحته الصفحة الرئيسية',
      'الصفحة الرئيسية: الأقسام، ثم المصحف الشريف وآية اليوم، ثم جديد التلاوات والخطب والردود والدروس والمقالات والكتب',
      'الإعدادات في صفحة واحدة مرتبة، و«عن التطبيق» في صفحة مستقلة',
      'المصحف: أزرار أقل وأوضح في الأعلى، والبقية في قائمة صغيرة',
      'تسجيل الدخول يعمل على الآيفون: بالبريد، أو بحساب جوجل، أو بحساب Apple',
      'جواب «اسأل الدروس» أدق: لا يلخّص إلا إذا وجد كلام الشيخ واضحاً في المسألة نفسها',
    ],
  ),
  (
    '1.7.2',
    [
      '«اسأل الدروس» يكتب الجواب بأقوى نموذج من Gemini، ويتحول إلى غيره تلقائياً إذا انتهت حصته اليومية',
    ],
  ),
  (
    '1.7.1',
    [
      '«اسأل الدروس»: اكتب سؤالك فيأتيك الجواب مفصلاً من كلام الشيخ وحده، ثم الدروس التي تكلّم فيها مع الدقيقة',
    ],
  ),
  (
    '1.7.0',
    [
      'أزرار وتنقّل جديد على طراز الآيفون: شريط سفلي زجاجي تتبع عدستُه الإصبع، وزر رجوع دائري',
      'تبويبات وصفحات أوضح وأكثر ترتيباً',
      '«اسأل الدروس»: يجمع لك ما قاله الشيخ في الموقع والتطبيق',
    ],
  ),
  (
    '1.6.1',
    [
      '«اجمع لي ما قاله الشيخ» يعمل الآن في الموقع أيضاً',
    ],
  ),
  (
    '1.6.0',
    [
      '«اسأل الدروس»: اكتب سؤالك فيجد لك الدقيقة التي تكلّم فيها الشيخ في الدروس، ويجمع لك كلامه بالذكاء الاصطناعي',
      'شكل جديد: خلفية رمادية وبطاقات بيضاء كإعدادات الآيفون، وأزرار زجاجية تنبض عند الضغط',
      'الذكاء الاصطناعي يعمل في تطبيق الأندرويد والآيفون',
    ],
  ),
  (
    '1.5.2',
    [
      '«قراءة التفريغ» في المشغّل: نص التسجيل أمامك، اضغط أي فقرة لتسمعها، وابحث داخله',
      'نسخة ثانية محفوظة من تسجيلات الشيخ: إن تعذّر ملف الموقع اشتغل التسجيل منها',
      'عناوين أكبر وبطاقات أوضح في الرئيسية، ورابط موقع الشيخ تحت البحث',
    ],
  ),
  (
    '1.5.0',
    [
      'الرئيسية على ترتيب موقع الشيخ: أقسامه العشرة ثم «جديد …» قسماً قسماً',
      'لكل قسم صفحته: الترجمة، التلاوات، الدروس، الخطب والمحاضرات، الردود، المقالات، الفتاوى، القصائد، المؤلفات، الوثائق',
      'القوائم تُفتح في مكانها، والتسجيل يشتغل بضغطة',
    ],
  ),
  (
    '1.4.0',
    [
      '«صفحتي» في أعلى «المزيد»: صورتك واسمك ونقاطك وأوسمتك',
      'قراءتي ومحفوظاتي ودفتري وعلاماتي وأسئلتي وحسابي في مكان واحد',
      'مقالات الشيخ المكتوبة من قناته، مرتبة على الأبواب',
    ],
  ),
  (
    '1.3.0',
    [
      'فتح أسرع: القوائم تُحمَّل عند الدخول إليها فقط',
      '«أكمل الاستماع» في الرئيسية، من الدقيقة التي توقفت عندها',
      'علامة «تمّ» على ما سمعته، ونسبة إنجازك في كل سلسلة',
      'تنزيل سلسلة كاملة بضغطة، وصفحة «المساحة» لحذف ما نزّلته',
      'بحث واحد في الصوتيات والدروس والكتب والمقالات',
      'شارك دقيقة من الدرس برابط، وخطبة الجمعة في الرئيسية كل جمعة',
    ],
  ),
  (
    '1.2.0',
    [
      'كل صوتيات الشيخ من موقعه الرسمي داخل التطبيق: التلاوات والخطب والمحاضرات والردود',
      'الدروس العلمية مرتّبة على الفنون، سلسلة سلسلة',
      'قسم «المتون العلمية»: مفتاح العلوم بمستوياته السبعة',
      'كتب الشيخ ومؤلفاته في المكتبة',
    ],
  ),
  (
    '1.1.0',
    [
      'قسم «الدروس»: السلاسل العلمية مع نسبة إنجازك، والمرئيات، وخطب الجمعة',
      'قسم «الصوتيات» في الشريط السفلي',
      '«المكتبة»: كتب الشيخ والمحفوظات و«دفتري» الذي تكتب فيه فوائدك',
      'رئيسية جديدة: آخر درس، وفائدة اليوم، والأبواب في شبكة',
      'صفحة قراءة بتصميم جديد',
    ],
  ),
  (
    '1.0.0',
    [
      'الإصدار الأول من تطبيق الشيخ سلمان بن صالح العماد حفظه الله',
    ],
  ),
];

class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ما الجديد')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (version, items) in whatsNew)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('النسخة $version',
                        style: const TextStyle(
                            fontFamily: 'Tajawal', fontWeight: FontWeight.bold, fontSize: 17, color: kGoldChip)),
                    const SizedBox(height: 8),
                    for (final t in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 8, left: 8),
                              child: Icon(Sf.circle, size: 7, color: kGold),
                            ),
                            Expanded(child: Text(t, style: const TextStyle(height: 1.7))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown instead of the app when this build is older than the minimum
/// the developer allows.
class MustUpdateScreen extends StatelessWidget {
  const MustUpdateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Sf.system_update, size: 72, color: kGold),
              const SizedBox(height: 16),
              const Text('يلزم تحديث التطبيق',
                  style: TextStyle(fontFamily: 'Tajawal', fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text('هذه النسخة قديمة ولم تعد تعمل. حمّل النسخة الجديدة لتواصل استعمال التطبيق.',
                  textAlign: TextAlign.center, style: TextStyle(height: 1.8, fontSize: 16)),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Sf.download),
                label: const Text('تحميل النسخة الجديدة', style: TextStyle(fontSize: 17)),
                onPressed: () => StoreCare.openStore(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// «قراءتي»: the reader's own numbers, to know where they have reached.
class MyReadingScreen extends StatelessWidget {
  const MyReadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Repository.instance;
    final read = repo.everRead;
    final total = repo.fatwas.length;
    final done = repo.fatwas.where((f) => read.contains(f.id)).length;
    Widget box(String value, String label) => Expanded(
          child: Card(
            margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              child: Column(children: [
                Text(value,
                    style: const TextStyle(fontFamily: 'Tajawal', fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('قراءتي')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(children: [
            box('$done', 'قرأت في المجموع'),
            box('${repo.readThisMonth}', 'هذا الشهر'),
            box('${repo.readToday}', 'اليوم'),
          ]),
          Row(children: [
            box('${repo.streak}', 'أيام متتالية'),
            box(total == 0 ? '0%' : '${(done * 100 / total).toStringAsFixed(1)}%', 'من المكتبة كلها'),
            box('${total - done}', 'لم تقرأه بعد'),
          ]),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 4, 6),
            child: Text('تقدّمك في كل باب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          ),
          for (final c in repo.chapters)
            if (repo.countInChapter(c.id) > 0)
              Builder(builder: (context) {
                final all = repo.byChapter(c.id);
                final n = all.where((f) => read.contains(f.id)).length;
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Icon(chapterIcon(c.icon), size: 18, color: kGold),
                          const SizedBox(width: 6),
                          Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                          Text('$n من ${all.length}', style: const TextStyle(color: Colors.grey)),
                        ]),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: n / all.length, minHeight: 7),
                        ),
                      ],
                    ),
                  ),
                );
              }),
        ],
      ),
    );
  }
}
