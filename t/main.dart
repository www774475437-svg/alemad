import 'dart:async';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: ListView(children: const [
  P('sheikh app nocookie', 'r8uh4u2-hKY', 'https://com.alemad.alemad', true), P('google app nocookie', 'M7lc1UVf-VE', 'https://com.alemad.alemad', true),
  P('sheikh app youtube', 'r8uh4u2-hKY', 'https://com.alemad.alemad', false), P('sheikh site youtube', 'r8uh4u2-hKY', 'https://www774475437-svg.github.io', false), P('google app youtube', 'M7lc1UVf-VE', 'https://com.alemad.alemad', false)]))));
class P extends StatefulWidget { final String n, id, o; final bool pr; const P(this.n, this.id, this.o, this.pr, {super.key}); @override State<P> createState() => _P(); }
class _P extends State<P> {
  late final c = YoutubePlayerController.fromVideoId(videoId: widget.id, autoPlay: true, params: YoutubePlayerParams(origin: widget.o, privacyEnhancedMode: widget.pr, showFullscreenButton: true, mute: true, strictRelatedVideos: true));
  String s = '';
  @override void initState() { super.initState(); Timer.periodic(const Duration(seconds: 3), (_) async { final v = c.value; final t = await c.currentTime.timeout(const Duration(seconds: 2), onTimeout: () => -1); setState(() => s = '${widget.n}: ${v.playerState.name} ${v.error.name} t=$t'); print('YTT $s'); }); }
  @override Widget build(BuildContext x) => Row(children: [SizedBox(width: 250, child: YoutubePlayer(controller: c, aspectRatio: 16 / 9)), Expanded(child: Text(s, style: const TextStyle(fontSize: 13)))]);
}
