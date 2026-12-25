import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
void main() { runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('mic'))))); go(); }
Future<void> go() async {
  try {
    final r = AudioRecorder();
    print('MIC permission ${await r.hasPermission()}');
    final b = BytesBuilder();
    final s = await r.startStream(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1, audioInterruption: AudioInterruptionMode.pauseResume));
    s.listen(b.add);
    r.onAmplitudeChanged(const Duration(seconds: 2)).listen((a) => print('MIC level ${a.current}'));
    await Future.delayed(const Duration(seconds: 12));
    final x = b.toBytes(); print('MIC bytes ${x.length} head ${x.take(9).map((e) => e.toRadixString(16)).join(' ')}');
    var i = 0, n = 0, bad = 0;
    while (i + 7 <= x.length) { if (x[i] != 0xff || (x[i + 1] & 0xf6) != 0xf0) { i++; bad++; continue; } i += ((x[i + 3] & 3) << 11) | (x[i + 4] << 3) | (x[i + 5] >> 5); n++; }
    print('MIC frames $n bad $bad seconds ${n * 1024 / 44100}');
    print('MIC DONE');
  } catch (e) { print('MIC ERR $e'); }
}
