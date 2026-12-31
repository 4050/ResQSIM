import AVFoundation
import CoreImage
import Flutter
import UIKit

final class StationBridge {
  let channel: FlutterMethodChannel
  private var slots = [String: StationSlot]()
  private var generation = 0
  private let audio = StationAudio()
  init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "resqsim/station", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      let args = call.arguments as? [String: Any] ?? [:]
      let role = args["role"] as? String ?? ""
      let epoch = args["epoch"] as? Int ?? 0
      do {
        switch call.method {
        case "start":
          self.stop()
          self.generation = epoch
          let host = role == "instructor"
          for id in Binding.roles where host || id == role {
            let slot = StationSlot(id, host: host) { [weak self] event, value in
              self?.channel.invokeMethod(
                "event", arguments: ["role": id, "epoch": epoch, "event": event, "value": value])
            }
            self.slots[id] = slot
            slot.start()
          }
        case "stop": if epoch == self.generation { self.stop() }
        case "awake": UIApplication.shared.isIdleTimerDisabled = true
        case "sound": try self.audio.enable(args["enabled"] as? Bool == true)
        case "cuff": self.audio.playCuff(args["offset"] as? Double ?? 0)
        case "stopCuff": self.audio.stopCuff()
        case "flow": self.audio.airflow(args)
        case "beep": self.audio.beep(args)
        default:
          guard epoch == self.generation, let slot = self.slots[role] else {
            throw StationError.invalid
          }
          switch call.method {
          case "recover": slot.recover()
          case "send": if let text = args["text"] as? String { slot.send(text) }
          case "forget": try slot.forget()
          case "show":
            guard !slot.host else { throw StationError.invalid }
            let secret = Binding.randomKey()
            let payload = "RESQ1|" + role + "|" + secret.base64EncodedString()
            guard let f = CIFilter(name: "CIQRCodeGenerator") else { throw StationError.invalid }
            f.setValue(Data(payload.utf8), forKey: "inputMessage")
            guard let image = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let qr = CIContext().createCGImage(image, from: image.extent),
              let png = UIImage(cgImage: qr).pngData()
            else { throw StationError.invalid }
            try slot.enroll(secret)
            result(FlutterStandardTypedData(bytes: png))
            return
          case "scan":
            guard slot.host,
              let root = UIApplication.shared.connectedScenes.compactMap({
                ($0 as? UIWindowScene)?.keyWindow?.rootViewController
              }).first, root.presentedViewController == nil
            else { throw StationError.invalid }
            let scanner = StationScanner()
            scanner.finish = { [weak self, weak slot] text in
              guard let text else {
                result(nil)
                return
              }
              let parts = text.components(separatedBy: "|")
              guard let self, let slot, self.slots[role] === slot, parts.count == 3,
                parts[0] == "RESQ1", parts[1] == role, let data = Data(base64Encoded: parts[2]),
                data.count == 32
              else {
                result(
                  FlutterError(
                    code: "wrongRole", message: "Expected a ResQSim " + role + " QR", details: nil))
                return
              }
              do {
                try slot.enroll(data)
                result(nil)
              } catch {
                result(
                  FlutterError(
                    code: "paired", message: "Forget the existing pairing first", details: nil))
              }
            }
            scanner.modalPresentationStyle = .fullScreen
            root.present(scanner, animated: true)
            return
          default:
            result(FlutterMethodNotImplemented)
            return
          }
        }
        result(nil)
      } catch {
        result(
          FlutterError(code: "station", message: "Cannot complete station operation", details: nil))
      }
    }
  }
  private func stop() {
    for slot in slots.values { slot.stop() }
    slots.removeAll()
    UIApplication.shared.isIdleTimerDisabled = false
    audio.stop()
  }
}

final class StationScanner: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  let capture = AVCaptureSession()
  let queue = DispatchQueue(label: "resqsim.camera")
  var finish: ((String?) -> Void)?
  private var preview: AVCaptureVideoPreviewLayer?
  let button = UIButton(type: .system)
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    button.setTitle("Cancel", for: .normal)
    button.backgroundColor = .white
    button.addTarget(self, action: #selector(cancel), for: .touchUpInside)
    view.addSubview(button)
    AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
      DispatchQueue.main.async {
        guard let self, self.finish != nil else { return }
        guard allowed, let camera = AVCaptureDevice.default(for: .video),
          let input = try? AVCaptureDeviceInput(device: camera), self.capture.canAddInput(input)
        else {
          self.fail()
          return
        }
        self.capture.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard self.capture.canAddOutput(output) else {
          self.fail()
          return
        }
        self.capture.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: self.capture)
        layer.videoGravity = .resizeAspectFill
        self.preview = layer
        self.view.layer.insertSublayer(layer, at: 0)
        self.view.setNeedsLayout()
        self.queue.async { [capture = self.capture] in capture.startRunning() }
      }
    }
  }
  private func fail() { button.setTitle("Camera unavailable · Close", for: .normal) }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview?.frame = view.bounds
    if let orientation = view.window?.windowScene?.interfaceOrientation,
      let target = AVCaptureVideoOrientation(rawValue: orientation.rawValue)
    {
      preview?.connection?.videoOrientation = target
    }
    button.frame = CGRect(x: 24, y: view.safeAreaInsets.top + 16, width: 250, height: 52)
  }
  @objc func cancel() { close(nil) }
  func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    if let value = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue {
      close(value)
    }
  }
  func close(_ text: String?) {
    guard let callback = finish else { return }
    finish = nil
    queue.async { [capture] in capture.stopRunning() }
    dismiss(animated: true) { callback(text) }
  }
}
