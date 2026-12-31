import Flutter
import AVFoundation

final class StationAudio {
  private let engine = AVAudioEngine()
  private let tone = AVAudioPlayerNode()
  private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
  private lazy var cuff: AVAudioPlayer? = {
    let key = FlutterDartProject.lookupKey(forAsset: "assets/monitor/cuff.wav")
    guard let url = Bundle.main.url(forResource: key, withExtension: nil) else { return nil }
    return try? AVAudioPlayer(contentsOf: url)
  }()

  func playCuff(_ offset: Double) {
    guard engine.isRunning, let cuff, offset >= 0, offset < cuff.duration else { return }
    cuff.currentTime = offset
    cuff.play()
  }

  func stopCuff() { cuff?.stop() }

  private lazy var blower = layer("blower")
  private lazy var valve = layer("valve")

  private func layer(_ name: String) -> AVAudioPlayer? {
    let key = FlutterDartProject.lookupKey(forAsset: "assets/vent/\(name).wav")
    guard let url = Bundle.main.url(forResource: key, withExtension: nil),
          let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
    player.numberOfLoops = -1
    player.enableRate = true
    player.volume = 0
    player.prepareToPlay()
    return player
  }

  func airflow(_ args: [String: Any]) {
    guard engine.isRunning else { return }
    func update(_ player: AVAudioPlayer?, _ level: String, _ speed: String, _ fade: Double) {
      guard let player, let volume = args[level] as? Double,
            let rate = args[speed] as? Double else { return }
      if volume <= 0 {
        player.volume = 0
        player.pause()
        return
      }
      player.rate = Float(rate)
      if !player.isPlaying { player.play() }
      player.setVolume(Float(volume), fadeDuration: fade)
    }
    update(blower, "motor", "speed", 0.055)
    update(valve, "valve", "valveSpeed", 0.018)
  }

  init() {
    engine.attach(tone)
    engine.connect(tone, to: engine.mainMixerNode, format: format)
  }
  func enable(_ on: Bool) throws {
    if !on {
      stop()
      return
    }
    if engine.isRunning { return }
    try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
    try engine.start()
  }
  func stop() {
    stopCuff()
    if engine.isRunning {
      blower?.stop()
      valve?.stop()
      blower?.volume = 0
      valve?.volume = 0
    }
    tone.stop()
    engine.stop()
  }
  func beep(_ args: [String: Any]) {
    guard engine.isRunning, let f = args["frequency"] as? Double,
      let t = args["seconds"] as? Double, let v = args["volume"] as? Double
    else { return }
    let n = Int(44100 * t)
    guard n > 0, n <= 44100, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(n))
    else { return }
    buf.frameLength = UInt32(n)
    for i in 0..<n {
      let envelope = min(1, Double(min(i, n - i)) / 220)
      buf.floatChannelData![0][i] = Float(v * envelope * sin(2 * Double.pi * f * Double(i) / 44100))
    }
    tone.scheduleBuffer(buf)
    tone.play()
  }
}
