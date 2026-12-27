// Core Location for `async`: live updates, a monitor of conditions, and the sessions that ask for permission. All of it is over the kit's
// CLLocationManager, so the runner's `location` and `permissions` move these too.
@_exported import CoreLocation
import Foundation

/// A manager and its delegate, for one who listens. Lives on the main thread, as the manager tells things there.
@MainActor private final class Listener: NSObject, @preconcurrency CLLocationManagerDelegate {
  let manager = CLLocationManager()
  private let tell: (CLLocation?) -> Void
  private let wantsPlaces: Bool
  init(places: Bool, _ f: @escaping (CLLocation?) -> Void) {
    wantsPlaces = places; tell = f
    super.init()
    manager.delegate = self
    if places { manager.startUpdatingLocation() }
  }
  func end() { manager.delegate = nil; manager.stopUpdatingLocation() }
  func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { tell(l.last) }
  func locationManager(_ m: CLLocationManager, didFailWithError e: any Error) { tell(nil) }
  func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { if !wantsPlaces || m.authorizationStatus == .notDetermined { tell(nil) } }
}
/// Holds the listener for as long as the sequence is read.
private final class Hold: @unchecked Sendable {
  private var listener: Listener?, isOver = false       // on the main thread
  func start(places: Bool, _ f: @escaping @Sendable (CLLocation?, CLAuthorizationStatus) -> Void) {
    Task { @MainActor in if !isOver { listener = Listener(places: places) { f($0, CLLocationManager().authorizationStatus) } } }
  }
  func end() { Task { @MainActor in isOver = true; listener?.end(); listener = nil } }
}

// MARK: Updates

public struct CLLocationUpdate: @unchecked Sendable {
  public let location: CLLocation?
  public let stationary: Bool
  public let authorizationDenied: Bool, authorizationDeniedGlobally: Bool, authorizationRestricted: Bool, authorizationRequestInProgress: Bool
  public let insufficientlyInUse: Bool, locationUnavailable: Bool, accuracyLimited: Bool, serviceSessionRequired: Bool
  public var isStationary: Bool { stationary }
  fileprivate init(_ l: CLLocation?, _ s: CLAuthorizationStatus, stationary: Bool) {
    location = l; self.stationary = stationary
    authorizationDenied = s == .denied; authorizationRestricted = s == .restricted
    authorizationRequestInProgress = s == .notDetermined
    locationUnavailable = l == nil && (s == .authorizedAlways || s == .authorizedWhenInUse)
    authorizationDeniedGlobally = false; insufficientlyInUse = false; accuracyLimited = false; serviceSessionRequired = false
  }
  public enum LiveConfiguration: Hashable, Sendable { case `default`, automotiveNavigation, otherNavigation, fitness, airborne, maritime }
  /// The place at once and with each move of the phone. UNDOCUMENTED here: between moves a phone stands still, which the update after each
  /// place says. The configuration changes nothing, as the runner's phone knows its place exactly.
  public static func liveUpdates(_ configuration: LiveConfiguration = .default) -> Updates { Updates() }
  public struct Updates: AsyncSequence, Sendable {
    public typealias Element = CLLocationUpdate
    public func makeAsyncIterator() -> Iterator { Iterator() }
    public struct Iterator: AsyncIteratorProtocol {
      private final class Source {
        let hold = Hold()
        var stream: AsyncStream<CLLocationUpdate>.Iterator
        init() {
          let (s, c) = AsyncStream.makeStream(of: CLLocationUpdate.self)
          stream = s.makeAsyncIterator()
          hold.start(places: true) { l, status in
            c.yield(CLLocationUpdate(l, status, stationary: false))
            if l != nil { c.yield(CLLocationUpdate(l, status, stationary: true)) }
          }
        }
        deinit { hold.end() }
      }
      private let source = Source()
      public mutating func next() async throws -> CLLocationUpdate? { await source.stream.next() }
    }
  }
}

// MARK: Conditions

public protocol CLCondition: Sendable {}
public actor CLMonitor {
  public struct CircularGeographicCondition: CLCondition, Codable, @unchecked Sendable {
    public var center: CLLocationCoordinate2D, radius: CLLocationDistance
    public init(center: CLLocationCoordinate2D, radius: CLLocationDistance) { self.center = center; self.radius = radius }
    private enum CodingKeys: String, CodingKey { case latitude, longitude, radius }
    public init(from d: any Decoder) throws {
      let c = try d.container(keyedBy: CodingKeys.self)
      center = CLLocationCoordinate2D(latitude: try c.decode(Double.self, forKey: .latitude), longitude: try c.decode(Double.self, forKey: .longitude))
      radius = try c.decode(Double.self, forKey: .radius)
    }
    public func encode(to e: any Encoder) throws {
      var c = e.container(keyedBy: CodingKeys.self)
      try c.encode(center.latitude, forKey: .latitude); try c.encode(center.longitude, forKey: .longitude); try c.encode(radius, forKey: .radius)
    }
    fileprivate func has(_ l: CLLocation) -> Bool { CLCircularRegion(center: center, radius: radius, identifier: "").contains(l.coordinate) }
  }
  /// No beacon is near this phone: such a condition is not supported, and its events say so.
  public struct BeaconIdentityCondition: CLCondition, Codable, Hashable, Sendable {
    public var uuid: UUID, major: UInt16?, minor: UInt16?
    public init(uuid: UUID) { self.uuid = uuid }
    public init(uuid: UUID, major: UInt16) { self.uuid = uuid; self.major = major }
    public init(uuid: UUID, major: UInt16, minor: UInt16) { self.uuid = uuid; self.major = major; self.minor = minor }
  }
  public struct Event: Sendable {
    public typealias State = __CLMonitoringState
    public let identifier: String, state: State, date: Date, refinement: (any CLCondition)?
    public let authorizationDenied: Bool, authorizationDeniedGlobally: Bool, authorizationRestricted: Bool, authorizationRequestInProgress: Bool
    public let insufficientlyInUse: Bool, accuracyLimited: Bool, conditionUnsupported: Bool, conditionLimitExceeded: Bool, persistenceUnavailable: Bool
    public let serviceSessionRequired: Bool
    fileprivate init(_ id: String, _ s: State, _ a: CLAuthorizationStatus = .authorizedWhenInUse, unsupported: Bool = false, limit: Bool = false) {
      identifier = id; state = s; date = Date(); refinement = nil
      authorizationDenied = a == .denied; authorizationRestricted = a == .restricted; authorizationRequestInProgress = a == .notDetermined
      conditionUnsupported = unsupported; conditionLimitExceeded = limit
      authorizationDeniedGlobally = false; insufficientlyInUse = false; accuracyLimited = false; persistenceUnavailable = false; serviceSessionRequired = false
    }
  }
  public struct Record: Sendable { public let condition: any CLCondition, lastEvent: Event }
  public struct Events: AsyncSequence, Sendable {
    public typealias Element = Event
    fileprivate let monitor: CLMonitor
    public func makeAsyncIterator() -> Iterator { Iterator(monitor) }
    public struct Iterator: AsyncIteratorProtocol {
      private var stream: AsyncStream<Event>.Iterator
      private let monitor: CLMonitor
      fileprivate init(_ m: CLMonitor) {
        monitor = m
        let (s, c) = AsyncStream.makeStream(of: Event.self)
        stream = s.makeAsyncIterator()
        Task { await m.listen(c) }
      }
      public mutating func next() async throws -> Event? { await stream.next() }
    }
  }

  public nonisolated let name: String
  private var records: [String: Record] = [:], order: [String] = []
  private var listeners: [Int: AsyncStream<Event>.Continuation] = [:], count = 0
  /// Events that nobody has read yet: they wait for the first who listens.
  private var waiting: [Event] = []
  private var here: (place: CLLocation?, status: CLAuthorizationStatus)?
  private let hold = Hold()
  public init(_ name: String) async {
    self.name = name
    hold.start(places: true) { [weak self] l, s in Task { [weak self] in await self?.moved(l, s) } }
  }
  deinit { hold.end(); for c in listeners.values { c.finish() } }

  public var identifiers: [String] { order }
  public var events: Events { Events(monitor: self) }
  public func record(for identifier: String) -> Record? { records[identifier] }
  public func add(_ condition: any CLCondition, identifier: String) { add(condition, identifier: identifier, assuming: .unknown) }
  /// Documented: an app can have twenty.
  public func add(_ condition: any CLCondition, identifier: String, assuming state: Event.State) {
    let isFull = records[identifier] == nil && records.count >= 20, isCircle = condition is CircularGeographicCondition
    if records[identifier] == nil { order.append(identifier) }
    records[identifier] = Record(condition: condition, lastEvent: Event(identifier, state))
    if isFull || !isCircle { say(Event(identifier, .unmonitored, unsupported: !isCircle, limit: isFull)); return }
    if let h = here { look(identifier, h.place, h.status) }
  }
  public func remove(_ identifier: String) {
    if records.removeValue(forKey: identifier) == nil { return }
    order.removeAll { $0 == identifier }
    say(Event(identifier, .unmonitored))
  }

  private func listen(_ c: AsyncStream<Event>.Continuation) {
    count += 1
    let n = count
    listeners[n] = c
    c.onTermination = { [weak self] _ in Task { [weak self] in await self?.leave(n) } }
    for e in waiting { c.yield(e) }
    waiting = []
  }
  private func leave(_ n: Int) { listeners[n] = nil }
  private func say(_ e: Event) {
    if let r = records[e.identifier] { records[e.identifier] = Record(condition: r.condition, lastEvent: e) }
    if listeners.isEmpty { waiting.append(e) } else { for c in listeners.values { c.yield(e) } }
  }
  private func moved(_ l: CLLocation?, _ s: CLAuthorizationStatus) { here = (l, s); for id in order { look(id, l, s) } }
  private func look(_ id: String, _ l: CLLocation?, _ s: CLAuthorizationStatus) {
    guard let r = records[id], let c = r.condition as? CircularGeographicCondition, !r.lastEvent.conditionLimitExceeded else { return }
    let state: Event.State = l.map { c.has($0) ? .satisfied : .unsatisfied } ?? .unknown
    let was = r.lastEvent
    if state == was.state && (s == .denied) == was.authorizationDenied { return }
    say(Event(id, state, s))
  }
}

// MARK: Sessions

public final class CLServiceSession: @unchecked Sendable {
  public enum AuthorizationRequirement: Hashable, Sendable { case none, whenInUse, always }
  public struct Diagnostic: Sendable {
    public let authorizationDenied: Bool, authorizationDeniedGlobally: Bool, authorizationRestricted: Bool, authorizationRequestInProgress: Bool
    public let alwaysAuthorizationDenied: Bool, fullAccuracyDenied: Bool, insufficientlyInUse: Bool, serviceSessionRequired: Bool
    fileprivate init(_ s: CLAuthorizationStatus, _ r: AuthorizationRequirement) {
      authorizationDenied = s == .denied; authorizationRestricted = s == .restricted
      authorizationRequestInProgress = s == .notDetermined && r != .none
      alwaysAuthorizationDenied = r == .always && (s == .denied || s == .authorizedWhenInUse)
      authorizationDeniedGlobally = false; fullAccuracyDenied = false; insufficientlyInUse = false; serviceSessionRequired = false
    }
  }
  public final class Diagnostics: AsyncSequence, @unchecked Sendable {
    public typealias Element = Diagnostic
    fileprivate let requirement: AuthorizationRequirement
    fileprivate init(_ r: AuthorizationRequirement) { requirement = r }
    public func makeAsyncIterator() -> Iterator { Iterator(requirement) }
    public struct Iterator: AsyncIteratorProtocol {
      private final class Source {
        let hold = Hold()
        var stream: AsyncStream<Diagnostic>.Iterator
        init(_ r: AuthorizationRequirement) {
          let (s, c) = AsyncStream.makeStream(of: Diagnostic.self)
          stream = s.makeAsyncIterator()
          hold.start(places: false) { _, status in c.yield(Diagnostic(status, r)) }
        }
        deinit { hold.end() }
      }
      private let source: Source
      fileprivate init(_ r: AuthorizationRequirement) { source = Source(r) }
      public mutating func next() async throws -> Diagnostic? { await source.stream.next() }
    }
  }
  public let diagnostics: Diagnostics
  /// Asks at once, as the manager's requests do.
  public init(authorization: AuthorizationRequirement) {
    diagnostics = Diagnostics(authorization)
    if authorization == .none { return }
    Task { @MainActor in
      let m = CLLocationManager()
      if authorization == .always { m.requestAlwaysAuthorization() } else { m.requestWhenInUseAuthorization() }
    }
  }
  /// The phone always gives the exact place, so nothing is asked for that.
  public convenience init(authorization: AuthorizationRequirement, fullAccuracyPurposeKey: String) { self.init(authorization: authorization) }
  public func invalidate() {}
}
