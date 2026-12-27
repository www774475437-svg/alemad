import 'dart:async';
import 'dart:io';

import 'package:alemad/services/audio_center.dart';
import 'package:alemad/services/cloud.dart';
import 'package:alemad/services/live.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A phone without a loudspeaker: it opens what it is given, and stands where the test puts it.
class _Phone extends JustAudioPlatform {
  final opened = <String>[];
  _Voice? voice;
  final refuse = <String>{};
  @override
  Future<AudioPlayerPlatform> init(InitRequest r) async => voice = _Voice(r.id, this);
  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest r) async => DisposePlayerResponse();
  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(DisposeAllPlayersRequest r) async => DisposeAllPlayersResponse();
}

class _Voice extends AudioPlayerPlatform {
  final _Phone phone;
  _Voice(super.id, this.phone);
  final _ev = StreamController<PlaybackEventMessage>.broadcast();
  static const long = Duration(minutes: 10);
  Duration pos = Duration.zero;
  void say(ProcessingStateMessage s) => _ev.add(PlaybackEventMessage(
      processingState: s, updateTime: DateTime.now(), updatePosition: pos, bufferedPosition: pos, duration: long, icyMetadata: null, currentIndex: 0, androidAudioSessionId: null));
  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _ev.stream;
  @override
  Future<LoadResponse> load(LoadRequest r) async {
    String find(AudioSourceMessage m) => switch (m) {
          UriAudioSourceMessage() => m.uri,
          ConcatenatingAudioSourceMessage() => find(m.children.first),
          ClippingAudioSourceMessage() => find(m.child),
          _ => '?',
        };
    final u = find(r.audioSourceMessage);
    if (phone.refuse.any(u.contains)) throw PlatformException(code: '0');
    phone.opened.add(u);
    pos = r.initialPosition ?? Duration.zero;
    say(ProcessingStateMessage.ready);
    return LoadResponse(duration: long);
  }

  @override
  Future<PlayResponse> play(PlayRequest r) async => PlayResponse();
  @override
  Future<PauseResponse> pause(PauseRequest r) async => PauseResponse();
  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest r) async => SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest r) async => SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest r) async => SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(SetSkipSilenceRequest r) async => SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest r) async => SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(SetShuffleModeRequest r) async => SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(SetShuffleOrderRequest r) async => SetShuffleOrderResponse();
  @override
  Future<SetAutomaticallyWaitsToMinimizeStallingResponse> setAutomaticallyWaitsToMinimizeStalling(SetAutomaticallyWaitsToMinimizeStallingRequest r) async =>
      SetAutomaticallyWaitsToMinimizeStallingResponse();
  @override
  Future<SetCanUseNetworkResourcesForLiveStreamingWhilePausedResponse> setCanUseNetworkResourcesForLiveStreamingWhilePaused(SetCanUseNetworkResourcesForLiveStreamingWhilePausedRequest r) async =>
      SetCanUseNetworkResourcesForLiveStreamingWhilePausedResponse();
  @override
  Future<SetPreferredPeakBitRateResponse> setPreferredPeakBitRate(SetPreferredPeakBitRateRequest r) async => SetPreferredPeakBitRateResponse();
  @override
  Future<SeekResponse> seek(SeekRequest r) async {
    pos = r.position ?? Duration.zero;
    say(ProcessingStateMessage.ready);
    return SeekResponse();
  }

  @override
  Future<DisposeResponse> dispose(DisposeRequest r) async => DisposeResponse();
}

void main() {
  final phone = _Phone();
  late HttpServer web;
  late Directory tmp;
  final asked = <String>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    JustAudioPlatform.instance = phone;
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('next');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    web = await HttpServer.bind('127.0.0.1', 0);
    web.listen((r) {
      asked.add(r.uri.path);
      r.response.add(List.filled(5000, 7));
      r.response.close();
    });
  });
  tearDownAll(() async {
    await web.close(force: true);
    await tmp.delete(recursive: true);
  });

  String at(String f) => 'http://127.0.0.1:${web.port}/$f';
  Future<void> nap([int ms = 400]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('the next lesson is brought near the end, one only, and heard from the phone', () async {
    final a = AudioCenter.instance;
    await a.playQueue([for (var i = 1; i <= 4; i++) AudioItem('درس $i', at('$i.mp3'))], 0);
    await nap();
    expect(phone.opened.last, contains('1.mp3'));
    a.lookAhead();
    await nap();
    expect(asked, isEmpty, reason: 'ten minutes are left');
    await a.player.seek(const Duration(minutes: 7));
    a.lookAhead();
    a.lookAhead();
    await nap();
    expect(asked, ['/2.mp3']);
    phone.voice!.say(ProcessingStateMessage.completed);
    await nap();
    expect(a.current!.title, 'درس 2');
    expect(phone.opened.last, startsWith('file:'));
    // the one after it, and the first is thrown away once it is not heard any more
    await a.player.seek(const Duration(minutes: 8));
    a.lookAhead();
    await nap();
    expect(asked, ['/2.mp3', '/3.mp3']);
    expect(AudioCenter.readyFile(at('2.mp3')), isNotNull, reason: 'it is being heard');
    // a file that does not open: from the site
    phone.refuse.add('/next/');
    await a.next();
    await nap();
    expect(phone.opened.last, contains('3.mp3'));
    expect(phone.opened.last, startsWith('http'));
    expect(a.error, isNull);
    phone.refuse.clear();
    // what was left in the middle is remembered, the last first
    final l = await AudioCenter.unfinished();
    expect([for (final x in l) x.$1.title].contains('درس 1'), false, reason: 'heard to the end');
    await a.close();
  });

  test('the radio goes to the next without a gap, and never says the last second twice', () async {
    asked.clear();
    final now = DateTime.now().millisecondsSinceEpoch;
    // by the clock the first still has two seconds when the player says it ended
    Cloud.instance.radio = {'on': true, 'at': now - 598000, 'items': [for (var i = 1; i <= 3; i++) {'t': 'مادة $i', 'u': at('r$i.mp3'), 'd': 600}]};
    Live.I.start();
    final a = AudioCenter.instance;
    await a.play(Live.radio);
    await nap();
    expect(phone.opened.last, contains('r1.mp3'));
    a.lookAhead();
    await nap();
    expect(asked, ['/r2.mp3']);
    phone.voice!.say(ProcessingStateMessage.completed);
    await nap();
    expect(phone.opened.last, allOf(startsWith('file:'), isNot(contains('r1'))));
    expect(a.current?.url, 'radio:');
    expect(phone.voice!.pos, Duration.zero);
    await a.close();
  });
}
