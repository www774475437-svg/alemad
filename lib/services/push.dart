import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';
import 'notifications.dart';
import 'safe_prefs.dart';

/// Notifications that reach the phone while the app is closed: a new question for the sheikh and his
/// staff, the answer for the one who asked, and a live lesson for everyone. The server (bot/push.js)
/// sends them; the phone only joins what concerns it.
class Push extends ChangeNotifier {
  Push._();
  static final Push I = Push._();

  bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// The reader may turn the call of live lessons off.
  bool live = true;
  bool allowed = false;
  bool _started = false;

  /// Opens the page a notification speaks of (set by main.dart).
  void Function(String kind)? onOpen;

  Future<void> start() async {
    if (!supported || _started || !Cloud.instance.ready) return;
    _started = true;
    try {
      final p = await SharedPreferences.getInstance();
      live = p.safeBool('pushLive') ?? true;
      await AppAlerts.channel();
      final m = FirebaseMessaging.instance;
      final st = await m.requestPermission();
      allowed = st.authorizationStatus == AuthorizationStatus.authorized || st.authorizationStatus == AuthorizationStatus.provisional;
      AppAlerts.pushed = allowed;
      FirebaseMessaging.onMessageOpenedApp.listen((r) => onOpen?.call('${r.data['open'] ?? ''}'));
      final first = await m.getInitialMessage();
      if (first != null) onOpen?.call('${first.data['open'] ?? ''}');
      Cloud.instance.addListener(_sync);
      m.onTokenRefresh.listen((_) {
        _uid = null;
        _staff = null;
        _live = null;
        _sync();
      });
      await _sync();
      notifyListeners();
    } catch (e) {
      debugPrint('push: $e');
    }
  }

  String? _uid;
  bool? _staff, _live;
  bool _busy = false, _again = false;

  /// Joins the topics of the one signed in, and leaves those of whoever was before him.
  Future<void> _sync() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      final m = FirebaseMessaging.instance;
      final p = await SharedPreferences.getInstance();
      // on the iPhone nothing can be joined before Apple gives the phone its own address
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (var i = 0; i < 10 && await m.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
      final c = Cloud.instance;
      final uid = c.user?.uid ?? '';
      if (uid != _uid) {
        final old = p.safeString('pushUid') ?? '';
        if (old.isNotEmpty && old != uid) await m.unsubscribeFromTopic('u_$old');
        if (uid.isNotEmpty) await m.subscribeToTopic('u_$uid');
        await p.setString('pushUid', uid);
        _uid = uid;
      }
      final staff = uid.isNotEmpty && c.isAdmin;
      if (staff != _staff) {
        if (staff) {
          await m.subscribeToTopic('staff');
          await p.setBool('pushStaff', true);
        } else if (p.safeBool('pushStaff') ?? false) {
          await m.unsubscribeFromTopic('staff');
          await p.setBool('pushStaff', false);
        }
        _staff = staff;
      }
      if (live != _live) {
        await (live ? m.subscribeToTopic('live') : m.unsubscribeFromTopic('live'));
        _live = live;
      }
    } catch (e) {
      debugPrint('push topics: $e');
    }
    _busy = false;
    if (_again) {
      _again = false;
      unawaited(_sync());
    }
  }

  Future<void> setLive(bool v) async {
    live = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('pushLive', v);
    if (v && !allowed) allowed = await DailyNotifications.allowed();
    await _sync();
  }
}
