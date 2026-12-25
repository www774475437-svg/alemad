import 'dart:async';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
void main() => runApp(const MaterialApp(home: P()));
class P extends StatefulWidget { const P({super.key}); @override State<P> createState() => _P(); }
class _P extends State<P> {
  final c = YoutubePlayerController.fromVideoId(videoId: 'r8uh4u2-hKY', autoPlay: true, params: const YoutubePlayerParams(ORIGIN showFullscreenButton: true, mute: true, strictRelatedVideos: true));
  String s = '';
  @override void initState() { super.initState(); Timer.periodic(const Duration(seconds: 3), (_) async { final v = c.value; final t = await c.currentTime.timeout(const Duration(seconds: 2), onTimeout: () => -1); setState(() => s = 'state=${v.playerState} error=${v.error} t=$t title=${v.metaData.title}'); print('YTT $s'); }); }
  @override Widget build(BuildContext x) => Scaffold(appBar: AppBar(), body: ListView(children: [YoutubePlayer(controller: c, aspectRatio: 16 / 9), Text(s, style: const TextStyle(fontSize: 18))]));
}
