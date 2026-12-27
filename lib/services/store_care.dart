import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart' hide Icon;
import 'package:http/http.dart' as http;
import 'package:in_app_review/in_app_review.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/sf.dart';
import 'safe_prefs.dart';
import 'update_check.dart';

/// What the stores need of the reader: the newer copy when there is one, and his marks after some days of use.
class StoreCare {
  static bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> openStore({bool rate = false}) async {
    final u = _ios ? '${AppConfig.appStorePage}${rate ? '?action=write-review' : ''}' : AppConfig.playStoreUrl;
    try {
      await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  /// True when the phone's own store holds a newer copy than this one.
  static Future<bool> newer() async {
    if (kIsWeb || AppConfig.buildNumber == 0) return false;
    try {
      if (_ios) {
        final res = await http
            .get(Uri.parse('https://itunes.apple.com/lookup?id=${AppConfig.appStoreId}&t=${DateTime.now().millisecondsSinceEpoch ~/ 3600000}'))
            .timeout(const Duration(seconds: 10));
        final list = (jsonDecode(res.body) as Map)['results'] as List? ?? const [];
        return list.isNotEmpty && isNewer('${(list.first as Map)['version']}', AppConfig.version);
      }
      if (AppConfig.fromPlay) return (await InAppUpdate.checkForUpdate()).updateAvailability == UpdateAvailability.updateAvailable;
      return await isUpdateAvailable();
    } catch (_) {
      return false;
    }
  }

  static bool isNewer(String there, String here) {
    List<int> n(String v) => [for (final x in v.split('.')) int.tryParse(x) ?? 0];
    final a = n(there), b = n(here);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Every time the app is opened: the window of the newer copy, or else, in its own days, the card of the marks.
  static Future<void> onOpen(BuildContext context) async {
    if (kIsWeb) return;
    await Future<void>.delayed(const Duration(seconds: 3));
    final has = await newer();
    if (!context.mounted) return;
    if (has) {
      await showUpdate(context);
    } else {
      await _rate();
    }
  }

  static Future<void> showUpdate(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 34),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: toneGrad(ctx)),
                  child: Icon(CupertinoIcons.arrow_down_circle_fill, size: 36, color: isDark(ctx) ? Colors.black : Colors.white),
                ),
              ),
              const SizedBox(height: 16),
              Text('يوجد تحديث جديد',
                  textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 21, fontWeight: FontWeight.w800, height: 1.4, color: inkOf(ctx))),
              const SizedBox(height: 6),
              Text('حدّث التطبيق لتصلك آخر الإضافات والإصلاحات، وتبقى محفوظاتك كما هي.',
                  textAlign: TextAlign.center, style: TextStyle(fontFamily: kUiFont, fontSize: 14.8, height: 1.75, color: mutedOf(ctx))),
              const SizedBox(height: 20),
              SoftButton(
                  label: 'حدّث الآن',
                  height: 52,
                  onTap: () {
                    Navigator.pop(ctx);
                    openStore();
                  }),
              const SizedBox(height: 4),
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('لاحقًا', style: TextStyle(fontFamily: kUiFont, fontSize: 15, fontWeight: FontWeight.w600, color: mutedOf(ctx)))),
            ]),
          ),
        ),
      );

  /// The phone's own card of five marks, drawn by Apple or by Google: after two days of use, then after two
  /// weeks, then every month. The phone decides at last whether it is shown.
  static Future<void> _rate() async {
    final p = await SharedPreferences.getInstance(), now = DateTime.now().millisecondsSinceEpoch;
    final first = p.safeInt('rateFirst') ?? 0;
    if (first == 0) {
      await p.setInt('rateFirst', now);
      return;
    }
    if (now - first < rateDay(p.safeInt('rateStep') ?? 0) * 86400000) return;
    try {
      final r = InAppReview.instance;
      if (!await r.isAvailable()) return;
      // the next time is counted from the days that have really passed, so that no two come together
      final days = (now - first) ~/ 86400000;
      var step = (p.safeInt('rateStep') ?? 0) + 1;
      while (rateDay(step) <= days) {
        step++;
      }
      await p.setInt('rateStep', step);
      await r.requestReview();
    } catch (_) {}
  }

  static int rateDay(int step) => switch (step) { 0 => 2, 1 => 14, _ => 30 * (step - 1) };
}
