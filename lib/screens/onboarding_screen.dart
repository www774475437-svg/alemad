import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Icon;

import '../data/repository.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import '../widgets/common.dart' show BareLogo;
import 'home_shell.dart';
import 'live_tab.dart' show LiveStrip;

/// The first opening: one quiet page that says what is in the app, then the app itself.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  static const _what = [
    (CupertinoIcons.mic_fill, 'الدروس والخطب', 'مرتبة على أبوابها، وتُكمل السماع من حيث وقفت.'),
    (CupertinoIcons.book_fill, 'المصحف والأذكار', 'مصحف المدينة، وحصن المسلم، وأوقات الصلاة.'),
    (CupertinoIcons.search, 'البحث', 'في كلام الشيخ كله: دروسه وكتبه وأجوبته.'),
    (CupertinoIcons.chat_bubble_2_fill, 'اسأل الشيخ', 'اكتب سؤالك، ويصلك جوابه في محادثة خاصة بك.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const SizedBox(height: 24),
                          const BareLogo(size: 150),
                          const SizedBox(height: 24),
                          Text(kIsWeb ? 'أهلاً بك في موقع' : 'أهلاً بك في تطبيق',
                              style: TextStyle(fontFamily: kUiFont, fontSize: 27, fontWeight: FontWeight.w800, height: 1.35, color: inkOf(context))),
                          Text('الشيخ سلمان العماد',
                              style: TextStyle(fontFamily: kUiFont, fontSize: 27, fontWeight: FontWeight.w800, height: 1.35, color: accentOf(context))),
                          const SizedBox(height: 38),
                          for (final (icon, name, words) in _what)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 24),
                              child: Row(children: [
                                SizedBox(width: 44, child: Icon(icon, size: 31, color: accentOf(context))),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(name, style: TextStyle(fontFamily: kUiFont, fontSize: 16.5, fontWeight: FontWeight.w700, color: inkOf(context))),
                                    const SizedBox(height: 1),
                                    Text(words, style: TextStyle(fontFamily: kUiFont, fontSize: 14.5, height: 1.55, color: mutedOf(context))),
                                  ]),
                                ),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 8, 26, 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: () {
                        Repository.instance.setOnboarded();
                        LiveStrip.first = true;
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
                      },
                      child: const Text('متابعة', style: TextStyle(fontFamily: kUiFont, fontSize: 17.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}
