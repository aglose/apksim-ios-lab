// WebSockets as an app uses them, against server.py: URLSessionWebSocketTask, and Network's NWProtocolWebSocket on both sides.
import Foundation
import Network

setvbuf(stdout, nil, _IOLBF, 0)
nonisolated(unsafe) var passed = 0, failed = 0
let counting = NSLock()
func expect<T: Equatable>(_ got: T, _ want: T, _ what: String, line: Int = #line) {
  counting.withLock {
    if got == want { passed += 1 } else { failed += 1; print("FAIL \(line) \(what): got \(got), not \(want)") }
  }
}
let env = ProcessInfo.processInfo.environment
let plain = env["SOCKETS_PLAIN"] ?? "", secure = env["SOCKETS_TLS"] ?? "", untrusted = env["SOCKETS_UNTRUSTED"] ?? "", only = env["SOCKETS_ONLY"] ?? ""
func url(_ base: String, _ path: String) -> URL { URL(string: base + path)! }
func show(_ m: URLSessionWebSocketTask.Message) -> String {
  switch m {
  case .string(let s): return "s:" + s
  case .data(let d): return "d:" + String(decoding: d.prefix(20), as: UTF8.self) + (d.count > 20 ? "(\(d.count))" : "")
  @unknown default: return "?"
  }
}
func show(_ e: any Error) -> String { "\((e as NSError).domain) \((e as NSError).code)" }
func received(_ t: URLSessionWebSocketTask) async -> String { do { return show(try await t.receive()) } catch { return show(error) } }

final class Witness: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
  private let lock = NSLock()
  private var all: [String] = []
  private func add(_ s: String) { lock.withLock { all.append(s) } }
  var events: [String] { lock.withLock { all } }
  func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didOpenWithProtocol p: String?) { add("open \(p ?? "-")") }
  func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didCloseWith c: URLSessionWebSocketTask.CloseCode, reason: Data?) {
    add("close \(c.rawValue) \(reason.map { String(decoding: $0, as: UTF8.self) } ?? "-")")
  }
  func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError e: (any Error)?) { add("end \(e.map { show($0) } ?? "-")") }
  func atEnd() async -> [String] {
    for _ in 0..<1000 where !(events.last ?? "").hasPrefix("end") { try? await Task.sleep(nanoseconds: 10_000_000) }
    return events
  }
}

func sessions() async {
  let session = URLSession(configuration: .ephemeral)
  func task(_ path: String, _ base: String = plain) -> URLSessionWebSocketTask {
    let t = session.webSocketTask(with: url(base, path))
    t.resume()
    return t
  }
  // Back what was sent, in order, of all sizes a length can be written in
  var t = task("/echo")
  let long = String(repeating: "0123456789", count: 20)
  for m in ["", "hello", "gr\u{fc}\u{df}e \u{1f600}", long] {
    try? await t.send(.string(m))
    expect(await received(t), "s:" + m, "an echo")
  }
  for n in [0, 125, 126, 65535, 65536, 300_000] {
    try? await t.send(.data(Data(repeating: 97, count: n)))
    expect(await received(t), n > 20 ? "d:" + String(repeating: "a", count: 20) + "(\(n))" : "d:", "\(n) bytes")
  }
  let pong: String = await withCheckedContinuation { done in t.sendPing { done.resume(returning: $0.map { show($0) } ?? "pong") } }
  expect(pong, "pong", "a ping's answer")
  t.cancel(with: .goingAway, reason: Data("tired".utf8))
  expect(await received(t), "NSURLErrorDomain -999", "a receive after the end")
  expect(t.closeCode, .goingAway, "its own code")
  // What the server begins with, also in the packet of its answer
  expect(await received(task("/early")), "s:early", "a message with the handshake")
  expect(await received(task("/fragments")), "s:a\u{20ac}!", "fragments with a ping between them")
  t = task("/bytewise")
  expect(await received(t) + " " + received(t), "d:slowly s:done", "byte by byte")
  t = task("/ping")
  expect(await received(t), "s:pong came", "pings are answered")
  t = task("/moved")
  try? await t.send(.string("there"))
  expect(await received(t), "s:there", "a redirection is followed")
  for path in ["/plain", "/forged"] { expect(await received(task(path)), "NSURLErrorDomain -1011", path) }
  expect(await received(task("/reserved")), "NSPOSIXErrorDomain \(EPROTO)", "a bit nobody agreed on")
  expect(await received(task("/badtext")), "NSPOSIXErrorDomain \(EPROTO)", "a text that is no UTF-8")
  expect(await received(task("/drop")), "NSURLErrorDomain -1005", "a connection that ends in a frame")
  t = session.webSocketTask(with: url(plain, "/big"))
  expect(t.maximumMessageSize, 1 << 20, "the limit")
  t.maximumMessageSize = 99_999
  t.resume()
  expect(await received(t), "NSPOSIXErrorDomain \(EMSGSIZE)", "more than the limit")
}

/// What `body` gives, or "nothing" when it takes too long: a wait that never ends would say less.
func within(_ seconds: Double, _ body: @escaping @Sendable () async -> String) async -> String {
  await withCheckedContinuation { done in
    let once = Once()
    Task { let s = await body(); if once.first() { done.resume(returning: s) } }
    DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { if once.first() { done.resume(returning: "nothing") } }
  }
}
final class Once: @unchecked Sendable {
  private let lock = NSLock()
  private var done = false
  func first() -> Bool { lock.withLock { defer { done = true }; return !done } }
}
/// Servers that never pause: the app is still heard, and what nobody takes does not pile up.
func floods() async {
  let session = URLSession(configuration: .ephemeral)
  for path in ["/pings", "/empties"] {
    let t = session.webSocketTask(with: url(plain, path))
    t.resume()
    expect(await within(10) { do { try await t.send(.string("hello")); return "sent" } catch { return show(error) } }, "sent", "URLSession sends, \(path)")
    if path == "/empties" {
      try? await Task.sleep(nanoseconds: 4_000_000_000)  // the server finds that no more is taken
      expect(await within(10) { await received(t) }, "s:", "an empty message")
    }
    let started = Date()
    async let end = within(10) { while true { let s = await received(t); if s != "s:" { return s } } }
    t.cancel(with: .normalClosure, reason: nil)
    expect(await end, "NSURLErrorDomain -999", "URLSession ends, \(path)")
    expect(Date().timeIntervalSince(started) < 8, true, "in time")

    let l = connect(path)
    expect(await within(10) { await l.send(.text, "hello").map { "\($0)" } ?? "sent" }, "sent", "Network sends, \(path)")
    if path == "/empties" {
      try? await Task.sleep(nanoseconds: 4_000_000_000)
      expect(await within(10) { await l.line() }, "text ", "an empty message")
    }
    expect(await l.settled(), "ready", "it is there")
    l.connection.cancel()
    expect(await within(10) { await l.settled() }, "cancelled", "Network ends, \(path)")
  }
  // The same without a web socket
  let parts = plain.split(separator: ":"), c = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(String(parts.last!))!, using: .tcp), l = Line(c)
  c.send(content: Data("GET /stream HTTP/1.1\r\n\r\n".utf8), completion: .idempotent)
  async let all = within(10) { await withCheckedContinuation { done in c.receiveMessage { _, _, _, e in done.resume(returning: e.map { "\($0)" } ?? "all") } } }
  expect(await l.settled(), "ready", "a stream")
  try? await Task.sleep(nanoseconds: 300_000_000)
  c.cancel()
  expect(await all, "\(NWError.posix(.ECANCELED))", "a stream without an end")
}

func delegates() async {
  func run(_ path: String, _ protocols: [String] = [], _ body: (URLSessionWebSocketTask) async -> Void) async -> [String] {
    let w = Witness(), session = URLSession(configuration: .ephemeral, delegate: w, delegateQueue: nil)
    let t = protocols.isEmpty ? session.webSocketTask(with: url(plain, path)) : session.webSocketTask(with: url(plain, path), protocols: protocols)
    t.resume()
    await body(t)
    let all = await w.atEnd()
    session.invalidateAndCancel()
    return all
  }
  expect(await run("/close", ["v1", "v2"]) { t in
    expect(await received(t), "s:last", "what came before the close")
    expect(await received(t), "NSPOSIXErrorDomain \(ENOTCONN)", "after the close")
    expect(t.closeCode.rawValue, 4001, "the server's code")
    expect(t.closeReason, Data("enough".utf8), "the server's reason")
  }, ["open v2", "close 4001 enough", "end -"], "closed by the server")
  expect(await run("/nocode") { _ = await received($0) }, ["open -", "close 1005 ", "end -"], "closed without a code")
  expect(await run("/echo") { t in
    try? await t.send(.string("x"))
    _ = await received(t)
    t.cancel(with: .normalClosure, reason: nil)
  }, ["open -", "close 1000 -", "end -"], "closed by the app")
  let start = Date()
  expect(await run("/deaf") { t in
    try? await t.send(.string("x"))
    t.cancel(with: .normalClosure, reason: nil)
  }.last, "end NSURLErrorDomain -999", "closed by the app, and nobody answers")
  expect(Date().timeIntervalSince(start) < 4.5, true, "the wait for an answer has an end")

  var r = URLRequest(url: url(plain.replacingOccurrences(of: "ws:", with: "http:"), "/headers"))
  r.setValue("yes", forHTTPHeaderField: "X-App")
  r.setValue("https://a.test", forHTTPHeaderField: "Origin")
  r.setValue("sid=7", forHTTPHeaderField: "Cookie")
  let t = URLSession.shared.webSocketTask(with: r)
  t.resume()
  expect(await received(t), "s:https://a.test yes sid=7 None", "headers of the app's request")
  expect((t.response as? HTTPURLResponse)?.statusCode, 101, "the answer")
  expect((t.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Server"), "ours", "a header of the answer")
  t.cancel()
}
func secureSessions() async {
  let session = URLSession(configuration: .ephemeral)
  let t = session.webSocketTask(with: url(secure, "/echo"))
  t.resume()
  try? await t.send(.string("secret"))
  expect(await received(t), "s:secret", "over TLS")
  t.cancel(with: .normalClosure, reason: nil)
  let bad = session.webSocketTask(with: url(untrusted, "/echo"))
  bad.resume()
  expect(await received(bad), "NSURLErrorDomain -1202", "a certificate nobody trusts")
}

// ---- Network ----
/// A connection whose events come one after the other.
final class Line: @unchecked Sendable {
  let connection: NWConnection
  private let queue = DispatchQueue(label: "line"), states: AsyncStream<NWConnection.State>
  init(_ c: NWConnection) {
    connection = c
    var out: AsyncStream<NWConnection.State>.Continuation!
    states = AsyncStream { out = $0 }
    let sink = out!
    c.stateUpdateHandler = { sink.yield($0) }
    c.start(queue: queue)
  }
  func settled() async -> String {
    for await s in states {
      switch s {
      case .ready: return "ready"
      case .failed(let e): return "failed \(e)"
      case .cancelled: return "cancelled"
      default: continue
      }
    }
    return "?"
  }
  func next() async -> (Data?, NWProtocolWebSocket.Metadata?, NWError?) {
    await withCheckedContinuation { done in
      connection.receiveMessage { data, context, complete, error in
        done.resume(returning: (data, context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata, error))
      }
    }
  }
  func line() async -> String {
    let (data, m, error) = await next()
    if let error { return "\(error)" }
    guard let m, let data else { return "?" }
    return "\(m.opcode) \(String(decoding: data.prefix(20), as: UTF8.self))" + (m.opcode == .close ? " \(m.closeCode)" : "")
  }
  func send(_ opcode: NWProtocolWebSocket.Opcode, _ text: String, complete: Bool = true, _ set: (NWProtocolWebSocket.Metadata) -> Void = { _ in }) async -> NWError? {
    let m = NWProtocolWebSocket.Metadata(opcode: opcode)
    set(m)
    let context = NWConnection.ContentContext(identifier: "m", metadata: [m])
    return await withCheckedContinuation { done in
      connection.send(content: Data(text.utf8), contentContext: context, isComplete: complete, completion: .contentProcessed { done.resume(returning: $0) })
    }
  }
}
func parameters(tls: Bool = false, _ set: (NWProtocolWebSocket.Options) -> Void = { _ in }) -> NWParameters {
  let p: NWParameters = tls ? .tls : .tcp, o = NWProtocolWebSocket.Options()
  o.autoReplyPing = true
  set(o)
  p.defaultProtocolStack.applicationProtocols.insert(o, at: 0)
  return p
}
func connect(_ path: String, _ base: String = plain, _ set: (NWProtocolWebSocket.Options) -> Void = { _ in }) -> Line {
  Line(NWConnection(to: .url(url(base, path)), using: parameters(tls: base.hasPrefix("wss"), set)))
}
func connections() async {
  let l = connect("/echo") { $0.setSubprotocols(["v1", "v2"]) }
  expect(await l.send(.text, "early"), nil, "a message from before it is ready")
  expect(await l.settled(), "ready", "a connection")
  let (data, m, _) = await l.next()
  expect(data, Data("early".utf8), "its echo")
  expect(m?.opcode, .text, "its kind")
  expect(m?.selectedSubprotocol, "v2", "the protocol")
  expect(m?.additionalServerHeaders.first { $0.name == "X-Server" }?.value, "ours", "a header of the answer")
  _ = await l.send(.binary, "a", complete: false)
  _ = await l.send(.cont, "b", complete: false)
  _ = await l.send(.cont, "c")
  expect(await l.line(), "binary abc", "a message in parts")
  let pong: NWError? = await withCheckedContinuation { done in
    Task { _ = await l.send(.ping, "hey") { $0.setPongHandler(.global()) { done.resume(returning: $0) } } }
  }
  expect(pong, nil, "a pong")
  _ = await l.send(.close, "bye") { $0.closeCode = .protocolCode(.goingAway) }
  expect(await l.line(), "close  protocolCode(Network.NWProtocolWebSocket.CloseCode.Defined.goingAway)", "the answer to a close")
  expect(await l.line(), "\(NWError.posix(.ENOTCONN))", "after the close")
  l.connection.cancel()
  expect(await l.settled(), "cancelled", "the end")

  expect(await connect("/fragments").line(), "text a\u{20ac}!", "fragments")
  let deaf = connect("/ping") { $0.autoReplyPing = false }
  expect(await deaf.line(), "ping there?", "a ping that the app answers")
  _ = await deaf.send(.pong, "there?")
  expect(await deaf.line(), "text pong came", "its answer")
  let closed = connect("/close")
  expect(await closed.line(), "text last", "before a close")
  expect(await closed.line(), "close enough privateCode(4001)", "a close")
  expect(await closed.send(.text, "late"), .posix(.ENOTCONN), "a message after the server's close")
  let left = connect("/echo")
  _ = await left.send(.close, "")
  expect(await left.send(.text, "late"), .posix(.ENOTCONN), "a message after its own close")
  for path in ["/plain", "/forged"] { expect(await connect(path).settled(), "failed \(NWError.posix(.ECONNABORTED))", path) }
  for path in ["/reserved", "/badtext"] {
    let bad = connect(path)
    expect(await bad.settled(), "ready", path)
    expect(await bad.settled(), "failed \(NWError.posix(.EPROTO))", path)
  }
  let big = connect("/big") { $0.maximumMessageSize = 99_999 }
  expect(await big.line(), "\(NWError.posix(.EMSGSIZE))", "more than the limit")
  let safe = connect("/echo", secure)
  _ = await safe.send(.text, "secret")
  expect(await safe.line(), "text secret", "over TLS")
  expect(await connect("/echo", untrusted).settled(), "failed \(NWError.tls(-9807))", "a certificate nobody trusts")
}
/// The app as a server: for itself by both of its ways in.
func listeners() async throws {
  let p = parameters { o in
    o.setClientRequestHandler(.global()) { protocols, headers in
      let ok = headers.contains { $0.name == "X-Key" && $0.value == "7" }
      return .init(status: ok ? .accept : .reject, subprotocol: protocols.last, additionalHeaders: [("X-Server", "app")])
    }
  }
  let listener = try NWListener(using: p), queue = DispatchQueue(label: "server")
  listener.newConnectionHandler = { peer in
    func pass() {
      peer.receiveMessage { data, context, _, error in
        guard error == nil, let m = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata, m.opcode != .close else { return }
        if data == Data("go".utf8) {
          let close = NWProtocolWebSocket.Metadata(opcode: .close)
          close.closeCode = .applicationCode(3000)
          peer.send(content: Data("gone".utf8), contentContext: .init(identifier: "close", metadata: [close]), completion: .idempotent)
        } else { peer.send(content: data, contentContext: .init(identifier: "echo", metadata: [m]), completion: .idempotent) }
        pass()
      }
    }
    pass()
    peer.start(queue: queue)
  }
  let port: UInt16 = await withCheckedContinuation { done in
    listener.stateUpdateHandler = { if case .ready = $0 { done.resume(returning: listener.port!.rawValue) } }
    listener.start(queue: queue)
  }
  let base = "ws://127.0.0.1:\(port)"
  let l = connect("/", base) { $0.setSubprotocols(["a", "b"]); $0.setAdditionalHeaders([("X-Key", "7")]) }
  _ = await l.send(.text, "to myself")
  let (data, m, _) = await l.next()
  expect(data, Data("to myself".utf8), "a server of the app's")
  expect(m?.selectedSubprotocol, "b", "the protocol it chose")
  expect(m?.additionalServerHeaders.first?.value, "app", "a header it added")
  _ = await l.send(.text, "go")
  expect(await l.line(), "close gone applicationCode(3000)", "a close of its")
  expect(await connect("/", base).settled(), "failed \(NWError.posix(.ECONNABORTED))", "a client it refuses")
  var r = URLRequest(url: url(base, "/"))
  r.setValue("7", forHTTPHeaderField: "X-Key")
  let t = URLSession.shared.webSocketTask(with: r)
  t.resume()
  try await t.send(.string("both"))
  expect(await received(t), "s:both", "URLSession to Network")
  t.cancel(with: .normalClosure, reason: nil)
  listener.cancel()
}

setvbuf(stdout, nil, _IOLBF, 0)
Task {
  do {
    switch only {
    case "offline": expect(await received({ let t = URLSession.shared.webSocketTask(with: url(plain, "/echo")); t.resume(); return t }()), "NSURLErrorDomain -1009", "offline")
    case "proxy":
      await secureSessions()
      let t = URLSession.shared.webSocketTask(with: url("ws://allowed.test:" + plain.split(separator: ":").last!, "/echo"))
      t.resume()
      try await t.send(.string("through"))
      expect(await received(t), "s:through", "by the proxy")
      t.cancel()
      let port = plain.split(separator: ":").last!
      let l = connect("/echo", "ws://network.test:\(port)")
      expect(await within(10) { await l.settled() }, "ready", "Network by the proxy")
      _ = await l.send(.text, "through")
      expect(await within(10) { await l.line() }, "text through", "a message of Network by the proxy")
      l.connection.cancel()
      let near = connect("/echo")
      expect(await within(10) { await near.settled() }, "ready", "loopback has no proxy")
      near.connection.cancel()
      let none = connect("/", "ws://none.test:\(port)")
      expect(await within(10) { await none.settled() }, "failed \(NWError.posix(.ECONNREFUSED))", "a place that the proxy refuses")
      let safe = connect("/echo", secure.replacingOccurrences(of: "localhost", with: "named.test"))
      expect(await within(20) { await safe.settled() }, "ready", "TLS by the proxy")
      _ = await safe.send(.text, "within")
      expect(await within(10) { await safe.line() }, "text within", "a message in TLS by the proxy")
      safe.connection.cancel()
      let untrusted = connect("/", secure.replacingOccurrences(of: "localhost", with: "other.test"))
      expect(await within(20) { await untrusted.settled() }, "failed \(NWError.tls(-9807))", "TLS by the proxy, for a name that is not in the certificate")
    case "flood": await floods()
    default:
      await sessions()
      await delegates()
      await secureSessions()
      await connections()
      try await listeners()
    }
  } catch { expect("\(error)", "", "no error") }
  print("DONE \(passed) passed, \(failed) failed")
  exit(0)
}
dispatchMain()
