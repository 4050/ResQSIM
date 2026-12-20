import CryptoKit
import Foundation
import Network
import Security

enum StationError: Error { case invalid, storage }
enum Binding {
  static let roles = ["monitor", "ventilator"]
  static func randomKey() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
  static func name(_ key: Data) -> String {
    "rqs-" + SHA256.hash(data: key).prefix(16).map { String(format: "%02x", $0) }.joined()
  }
  static func query(_ slot: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "org.artesans.resqsim.station.v1", kSecAttrAccount as String: slot,
    ]
  }
  static func read(_ slot: String) throws -> Data? {
    var q = query(slot)
    q[kSecReturnData as String] = true
    var value: CFTypeRef?
    let status = SecItemCopyMatching(q as CFDictionary, &value)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let key = value as? Data, key.count == 32 else {
      throw StationError.storage
    }
    return key
  }
  static func save(_ key: Data?, _ slot: String) throws {
    var q = query(slot)
    guard let key else {
      let status = SecItemDelete(q as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else {
        throw StationError.storage
      }
      return
    }
    guard key.count == 32 else { throw StationError.invalid }
    q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    q[kSecValueData as String] = key
    guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw StationError.storage }
  }
  static func parameters(_ key: Data) -> NWParameters {
    let tls = NWProtocolTLS.Options()
    let o = tls.securityProtocolOptions
    let id = Data(name(key).utf8)
    sec_protocol_options_add_pre_shared_key(
      o, key.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData,
      id.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData)
    sec_protocol_options_append_tls_ciphersuite(
      o, tls_ciphersuite_t(rawValue: TLS_PSK_WITH_AES_128_GCM_SHA256)!)
    sec_protocol_options_set_min_tls_protocol_version(o, .TLSv12)
    sec_protocol_options_set_max_tls_protocol_version(o, .TLSv12)
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    tcp.enableKeepalive = true
    tcp.keepaliveIdle = 5
    tcp.keepaliveInterval = 2
    tcp.keepaliveCount = 3
    let p = NWParameters(tls: tls, tcp: tcp)
    p.includePeerToPeer = true
    return p
  }
}

// One instructor listener per role. The QR only authenticates a short-lived
// bootstrap channel. Commands require a fresh permanent key.
final class StationSlot {
  let role: String
  let host: Bool
  let emit: (String, String) -> Void
  var account: String { (host ? "host." : "device.") + role }
  private var listener: NWListener?
  private var browser: NWBrowser?
  private var peer: NWConnection?
  private var retry: DispatchWorkItem?
  private var deadline: DispatchWorkItem?
  private var up = false
  private var bootstrap = false
  private var key = Data()
  private let service = "_resqsim._tcp"
  init(_ role: String, host: Bool, emit: @escaping (String, String) -> Void) {
    self.role = role
    self.host = host
    self.emit = emit
  }
  func start() {
    do {
      if let saved = try Binding.read(account) {
        open(saved, pairing: false)
      } else {
        emit("unpaired", "")
      }
    } catch { emit("error", "Keychain unavailable") }
  }
  func stop() {
    retry?.cancel()
    deadline?.cancel()
    listener?.cancel()
    listener = nil
    browser?.cancel()
    browser = nil
    peer?.cancel()
    peer = nil
    if up {
      up = false
      emit("down", "")
    }
  }
  func forget() throws {
    try Binding.save(nil, account)
    stop()
    key = Data()
    emit("unpaired", "")
  }
  func enroll(_ secret: Data) throws {
    guard secret.count == 32, try Binding.read(account) == nil else { throw StationError.invalid }
    open(secret, pairing: true)
    let timeout = DispatchWorkItem { [weak self] in
      guard let self, self.bootstrap else { return }
      self.stop()
      self.key = Data()
      self.emit("unpaired", "QR expired")
    }
    deadline = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: timeout)
  }
  private func open(_ secret: Data, pairing: Bool) {
    stop()
    key = secret
    bootstrap = pairing
    emit(pairing ? "pairing" : "waiting", pairing ? "" : String(Binding.name(secret).suffix(6)))
    discover()
  }
  private func discover() {
    let name = Binding.name(key)
    if host {
      do {
        let l = try NWListener(using: Binding.parameters(key))
        listener = l
        l.service = NWListener.Service(name: name, type: service)
        l.newConnectionHandler = { [weak self, weak l] c in
          guard let self, let l, self.listener === l, self.peer == nil else {
            c.cancel()
            return
          }
          self.accept(c)
        }
        l.stateUpdateHandler = { [weak self, weak l] state in
          guard let self, let l, self.listener === l else { return }
          if case .failed = state { self.restart() }
        }
        l.start(queue: .main)
      } catch { restart() }
    } else {
      let params = NWParameters()
      params.includePeerToPeer = true
      let b = NWBrowser(for: .bonjour(type: service, domain: nil), using: params)
      browser = b
      b.stateUpdateHandler = { [weak self, weak b] state in
        guard let self, let b, self.browser === b else { return }
        if case .failed = state { self.restart() }
      }
      b.browseResultsChangedHandler = { [weak self, weak b] results, _ in
        guard let self, let b, self.browser === b, self.peer == nil else { return }
        for result in results {
          if case .service(let id, _, _, _) = result.endpoint, id == name {
            self.accept(NWConnection(to: result.endpoint, using: Binding.parameters(self.key)))
            break
          }
        }
      }
      b.start(queue: .main)
    }
  }
  // Recover only this authenticated channel, never a QR enrollment.
  func recover() {
    guard up, !bootstrap else { return }
    restart()
  }
  private func restart() {
    listener?.cancel()
    listener = nil
    browser?.cancel()
    browser = nil
    peer?.cancel()
    peer = nil
    if up {
      up = false
      emit("down", "")
    }
    retry?.cancel()
    let task = DispatchWorkItem { [weak self] in self?.discover() }
    retry = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: task)
  }
  private func accept(_ c: NWConnection) {
    peer = c
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak c] in
      if let self, let c, self.peer === c, !self.up { self.restart() }
    }
    c.stateUpdateHandler = { [weak self, weak c] state in
      guard let self, let c, self.peer === c else { return }
      switch state {
      case .ready:
        if self.bootstrap && self.host {
          let permanent = Binding.randomKey()
          do { try Binding.save(permanent, self.account) } catch {
            self.stop()
            self.emit("error", "Could not save key")
            return
          }
          self.deadline?.cancel()
          c.send(
            content: permanent,
            completion: .contentProcessed { [weak self, weak c] _ in
              guard let self, let c, self.peer === c else { return }
              self.open(permanent, pairing: false)
            })
        } else if self.bootstrap {
          c.receive(minimumIncompleteLength: 32, maximumLength: 32) {
            [weak self, weak c] data, _, _, _ in
            guard let self, let c, self.peer === c else { return }
            guard let data, data.count == 32 else {
              self.restart()
              return
            }
            do {
              try Binding.save(data, self.account)
              self.open(data, pairing: false)
            } catch {
              self.stop()
              self.emit("error", "Could not save key")
            }
          }
        } else if !self.up {
          self.up = true
          self.emit("up", String(Binding.name(self.key).suffix(6)))
          self.receive(c)
        }
      case .failed, .cancelled: self.restart()
      default: break
      }
    }
    c.start(queue: .main)
  }
  func send(_ text: String) {
    guard up, let c = peer else { return }
    var bytes = Data(text.utf8)
    guard bytes.count < 65536, !bytes.contains(10) else { return }
    bytes.append(10)
    c.send(
      content: bytes,
      completion: .contentProcessed { [weak self, weak c] error in
        if let self, let c, self.peer === c, error != nil { self.restart() }
      })
  }
  private func receive(_ c: NWConnection, _ remainder: Data = Data()) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 16384) {
      [weak self, weak c] data, _, done, error in
      guard let self, let c, self.peer === c else { return }
      var buffer = remainder
      if let data { buffer.append(data) }
      while let end = buffer.firstIndex(of: 10) {
        guard buffer[..<end].count < 65536, let text = String(data: buffer[..<end], encoding: .utf8)
        else {
          self.restart()
          return
        }
        self.emit("data", text)
        buffer.removeSubrange(...end)
      }
      if done || error != nil || buffer.count >= 65536 {
        self.restart()
      } else {
        self.receive(c, buffer)
      }
    }
  }
}
