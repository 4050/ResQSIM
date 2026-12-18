import Foundation
import Network

let trusted = Binding.randomKey()
let foreign = Binding.randomKey()
precondition(Binding.name(trusted) != Binding.name(foreign))
let params = Binding.parameters(trusted)
params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
let listener = try NWListener(using: params)
let work = DispatchQueue(label: "station.test")
var accepted = [NWConnection]()
var clients = [NWConnection]()
var rejected = false
var connected = false
func check() {
  if rejected && connected {
    print("PASS: rejected foreign station, received trusted data")
    exit(0)
  }
}
listener.newConnectionHandler = { connection in
  accepted.append(connection)
  connection.stateUpdateHandler = { print("Server", $0) }
  connection.start(queue: work)
  connection.receive(minimumIncompleteLength: 1, maximumLength: 64) { data,_,_,_ in
    guard let data else {return}
    precondition(data == Data("trusted".utf8))
    connected = true
    check()
  }
}
listener.stateUpdateHandler = { state in
  print("Listener", state)
  if case .failed(let error) = state {print(error);exit(2)}
  guard case .ready = state, let port = listener.port else {return}
  for key in [foreign,trusted] {
    let client = NWConnection(host: "127.0.0.1", port: port, using: Binding.parameters(key))
    clients.append(client)
    client.stateUpdateHandler = { state in
      print(key == trusted ? "Trusted":"Foreign", state)
      switch state {
      case .ready:
        precondition(key == trusted)
        client.send(content: Data("trusted".utf8), completion: .contentProcessed { error in precondition(error == nil) })
      case .waiting(.tls(-9864)), .failed(.tls(-9864)):
        precondition(key == foreign)
        rejected = true
        check()
      default: break
      }
    }
    client.start(queue: work)
  }
}
listener.start(queue: work)
work.asyncAfter(deadline: .now()+12) {print("Timed out");exit(1)}
dispatchMain()
