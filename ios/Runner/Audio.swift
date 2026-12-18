import AVFoundation

final class StationAudio {
  private let engine = AVAudioEngine()
  private let tone = AVAudioPlayerNode()
  private let air = AVAudioPlayerNode()
  private let filter = AVAudioUnitEQ(numberOfBands: 1)
  private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
  var flow: Double = 0 {
    didSet {
      air.volume = Float(min(1, sqrt(abs(flow) / 65))) * 0.16
      filter.bands[0].frequency = flow > 0 ? 1300 : 610
    }
  }
  init() {
    engine.attach(tone)
    engine.attach(air)
    engine.attach(filter)
    filter.bands[0].filterType = .bandPass
    filter.bands[0].bandwidth = 1
    filter.bands[0].bypass = false
    engine.connect(tone, to: engine.mainMixerNode, format: format)
    engine.connect(air, to: filter, format: format)
    engine.connect(filter, to: engine.mainMixerNode, format: format)
  }
  func enable(_ on: Bool) throws {
    if !on {
      stop()
      return
    }
    if engine.isRunning { return }
    try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
    try engine.start()
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
    buffer.frameLength = 44100
    for i in 0..<44100 { buffer.floatChannelData![0][i] = Float.random(in: -1...1) }
    air.volume = 0
    air.scheduleBuffer(buffer, at: nil, options: .loops)
    air.play()
  }
  func stop() {
    air.stop()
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
