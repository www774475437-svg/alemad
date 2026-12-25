import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/common.dart' show BareLogo;

/// The opening: the logo on the page's own colour for a moment, then the app.
class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => widget.next,
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  /// The phone keeps showing its own launch picture (the same one) until ours is ready, so nothing blinks.
  bool _held = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_held) return;
    _held = true;
    final b = WidgetsBinding.instance;
    b.deferFirstFrame();
    precacheImage(BareLogo.image(context), context)
        .timeout(const Duration(seconds: 1), onTimeout: () {})
        .whenComplete(b.allowFirstFrame);
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: BareLogo(size: 190)));
}
