import AVFoundation
func play(_ u: URL, _ secs: Double) {
  let it = AVPlayerItem(url: u), p = AVPlayer(playerItem: it); p.volume = 0; p.play()
  for _ in 0..<Int(secs) { RunLoop.main.run(until: Date().addingTimeInterval(1))
    print(u.lastPathComponent, "status", it.status.rawValue, "t", it.currentTime().seconds, "dur", it.duration.seconds, "err", it.error?.localizedDescription ?? "-") }
  for e in it.errorLog()?.events ?? [] { print("LOG", e.errorStatusCode, e.errorComment ?? "") }
}
play(URL(string: "http://127.0.0.1:8111/live.m3u8")!, 18)
play(URL(fileURLWithPath: "c.m4a"), 4)
