@_exported import Dispatch

extension DispatchTime {
  public func distance(to other: DispatchTime) -> DispatchTimeInterval {
    let (from, to) = (uptimeNanoseconds, other.uptimeNanoseconds)
    if to == .max || from == .max { return to == from ? .nanoseconds(0) : .never }
    return .nanoseconds(to >= from ? Int(to - from) : -Int(from - to))
  }
}
extension DispatchWallTime {
  public func distance(to other: DispatchWallTime) -> DispatchTimeInterval {
    // Both count nanoseconds since 1970, below zero in the C library.
    if rawValue == .max || other.rawValue == .max { return rawValue == other.rawValue ? .nanoseconds(0) : .never }
    return .nanoseconds(Int(Int64(bitPattern: rawValue) &- Int64(bitPattern: other.rawValue)))
  }
}

/// A queue as a scheduler of Combine.
extension DispatchQueue {
  public struct SchedulerTimeType: Strideable, Codable, Hashable {
    public var dispatchTime: DispatchTime
    public init(_ time: DispatchTime) { dispatchTime = time }

    public init(from decoder: Decoder) throws {
      dispatchTime = DispatchTime(uptimeNanoseconds: try decoder.singleValueContainer().decode(UInt64.self))
    }
    public func encode(to encoder: Encoder) throws {
      var container = encoder.singleValueContainer()
      try container.encode(dispatchTime.uptimeNanoseconds)
    }
    public static func == (a: SchedulerTimeType, b: SchedulerTimeType) -> Bool { a.dispatchTime == b.dispatchTime }
    public func hash(into hasher: inout Hasher) { hasher.combine(dispatchTime.uptimeNanoseconds) }
    public func distance(to other: SchedulerTimeType) -> Stride { Stride(dispatchTime.distance(to: other.dispatchTime)) }
    public func advanced(by n: Stride) -> SchedulerTimeType { SchedulerTimeType(dispatchTime + n.timeInterval) }

    public struct Stride: ExpressibleByFloatLiteral, Comparable, SignedNumeric, Codable, Hashable {
      public typealias FloatLiteralType = Double
      public typealias IntegerLiteralType = Int
      public typealias Magnitude = Int
      public var magnitude: Int  // in nanoseconds, with its sign
      public var timeInterval: DispatchTimeInterval { .nanoseconds(magnitude) }

      private init(nanoseconds: Int) { magnitude = nanoseconds }
      public init(_ timeInterval: DispatchTimeInterval) {
        switch timeInterval {
        case .seconds(let n): self.init(nanoseconds: clamped(n, 1_000_000_000))
        case .milliseconds(let n): self.init(nanoseconds: clamped(n, 1_000_000))
        case .microseconds(let n): self.init(nanoseconds: clamped(n, 1000))
        case .nanoseconds(let n): self.init(nanoseconds: n)
        case .never: self.init(nanoseconds: .max)
        @unknown default: self.init(nanoseconds: 0)
        }
      }
      public init(floatLiteral value: Double) { self = .seconds(value) }
      public init(integerLiteral value: Int) { self = .seconds(value) }
      public init?<T: BinaryInteger>(exactly source: T) {
        guard let n = Int(exactly: source) else { return nil }
        self.init(nanoseconds: n)
      }

      public static func < (a: Stride, b: Stride) -> Bool { a.magnitude < b.magnitude }
      public static func + (a: Stride, b: Stride) -> Stride { Stride(nanoseconds: a.magnitude + b.magnitude) }
      public static func - (a: Stride, b: Stride) -> Stride { Stride(nanoseconds: a.magnitude - b.magnitude) }
      public static func * (a: Stride, b: Stride) -> Stride { Stride(nanoseconds: a.magnitude * b.magnitude) }
      public static func += (a: inout Stride, b: Stride) { a = a + b }
      public static func -= (a: inout Stride, b: Stride) { a = a - b }
      public static func *= (a: inout Stride, b: Stride) { a = a * b }

      public static func seconds(_ s: Double) -> Stride { Stride(nanoseconds: Int(s * 1_000_000_000)) }
      public static func seconds(_ s: Int) -> Stride { Stride(.seconds(s)) }
      public static func milliseconds(_ ms: Int) -> Stride { Stride(.milliseconds(ms)) }
      public static func microseconds(_ us: Int) -> Stride { Stride(.microseconds(us)) }
      public static func nanoseconds(_ ns: Int) -> Stride { Stride(nanoseconds: ns) }
    }
  }

  public struct SchedulerOptions {
    public var qos: DispatchQoS
    public var flags: DispatchWorkItemFlags
    public var group: DispatchGroup?
    public init(qos: DispatchQoS = .unspecified, flags: DispatchWorkItemFlags = [], group: DispatchGroup? = nil) {
      (self.qos, self.flags, self.group) = (qos, flags, group)
    }
  }
}

private func clamped(_ n: Int, _ unit: Int) -> Int {
  let (product, overflow) = n.multipliedReportingOverflow(by: unit)
  return overflow ? (n < 0 ? .min : .max) : product
}

#if APKSIM_COMBINE
import Combine

extension DispatchQueue.SchedulerTimeType.Stride: SchedulerTimeIntervalConvertible {}
extension DispatchQueue: Scheduler {
  public var now: SchedulerTimeType { SchedulerTimeType(.now()) }
  public var minimumTolerance: SchedulerTimeType.Stride { .nanoseconds(0) }
  public func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
    async(group: options?.group, qos: options?.qos ?? .unspecified, flags: options?.flags ?? [], execute: action)
  }
  public func schedule(
    after date: SchedulerTimeType, tolerance: SchedulerTimeType.Stride, options: SchedulerOptions?, _ action: @escaping () -> Void
  ) {
    asyncAfter(deadline: date.dispatchTime, qos: options?.qos ?? .unspecified, flags: options?.flags ?? [], execute: action)
  }
  public func schedule(
    after date: SchedulerTimeType, interval: SchedulerTimeType.Stride, tolerance: SchedulerTimeType.Stride,
    options: SchedulerOptions?, _ action: @escaping () -> Void
  ) -> Cancellable {
    let timer = DispatchSource.makeTimerSource(queue: self)
    timer.schedule(deadline: date.dispatchTime, repeating: interval.timeInterval, leeway: tolerance.timeInterval)
    timer.setEventHandler(qos: options?.qos ?? .unspecified, flags: options?.flags ?? [], handler: action)
    timer.resume()
    return AnyCancellable { timer.cancel() }
  }
}
#endif
