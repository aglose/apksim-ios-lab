// Parts of a range that values are counted in.
import Foundation

/// The part that a value is in: before the first it is -1, after the last one more than the last. The end of the last part belongs to it.
private func bin<V: Comparable>(_ v: V, _ t: [V]) -> Int {
  guard let last = t.last else { return 0 }
  if v == last { return max(0, t.count - 2) }
  var a = 0, b = t.count
  while a < b { let m = (a + b) / 2; if t[m] <= v { a = m + 1 } else { b = m } }
  return a - 1
}
/// Scott's normal reference rule: 3.49 standard deviations by the cube root of the number, and at most 200 bins (documented).
private func bins(for v: [Double]) -> Int {
  guard v.count > 1, let a = v.min(), let b = v.max(), b > a else { return 1 }
  let m = v.reduce(0, +) / Double(v.count), s = (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot()
  return max(1, min(200, Int(((b - a) / (3.49 * s / cbrt(Double(v.count)))).rounded(.up))))
}

public struct NumberBins<Value: Comparable & Numeric> {
  public private(set) var thresholds: [Value]
  public init(thresholds: [Value]) { self.thresholds = thresholds }
  public func index(for value: Value) -> Int { bin(value, thresholds) }
}
extension NumberBins: Equatable {}
extension NumberBins: Hashable where Value: Hashable {}
extension NumberBins: Sendable where Value: Sendable {}
extension NumberBins: RandomAccessCollection {
  public typealias Element = ChartBinRange<Value>
  public typealias Index = Int
  public var startIndex: Int { 0 }
  public var endIndex: Int { Swift.max(0, thresholds.count - 1) }
  public subscript(position: Int) -> ChartBinRange<Value> { ChartBinRange(thresholds[position], thresholds[position + 1], isLast: position == thresholds.count - 2) }
}
private func round<V>(_ a: Double, _ b: Double, _ count: Int, _ least: Double, _ make: (Double) -> V) -> [V] {
  let s = Steps.nice(a, b, count: count + 1, atLeast: least), lo = Steps.down(a, s), hi = Swift.max(Steps.up(b, s), lo + s)
  return Steps.values(lo, hi, s).map(make)
}
extension NumberBins where Value: BinaryFloatingPoint {
  public init(range: ClosedRange<Value>, count: Int) { let n = Swift.max(1, count); thresholds = (0 ... n).map { range.lowerBound + (range.upperBound - range.lowerBound) * Value($0) / Value(n) } }
  public init(size: Value, range: ClosedRange<Value>) {
    var t = [range.lowerBound]
    if size > 0 { while t.last! < range.upperBound { t.append(range.lowerBound + size * Value(t.count)) } }
    thresholds = t
  }
  public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) { thresholds = round(Double(range.lowerBound), Double(range.upperBound), desiredCount, Double(minimumStride)) { Value($0) } }
  public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
    let d = data.map { Double($0) }.filter(\.isFinite)
    thresholds = d.isEmpty ? [] : round(d.min()!, d.max()!, desiredCount ?? bins(for: d), Double(minimumStride)) { Value($0) }
  }
}
extension NumberBins where Value: BinaryInteger {
  public init(range: ClosedRange<Value>, count: Int) { let n = Swift.max(1, count), w = Swift.max(1, (range.upperBound - range.lowerBound) / Value(n)); thresholds = (0 ... n).map { range.lowerBound + w * Value($0) } }
  public init(size: Value, range: ClosedRange<Value>) {
    var t = [range.lowerBound]
    if size > 0 { while t.last! < range.upperBound { t.append(t.last! + size) } }
    thresholds = t
  }
  public init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) { thresholds = round(Double(range.lowerBound), Double(range.upperBound), desiredCount, Swift.max(1, Double(minimumStride))) { Value($0) } }
  public init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
    let d = data.map { Double($0) }
    thresholds = d.isEmpty ? [] : round(d.min()!, d.max()!, desiredCount ?? bins(for: d), Swift.max(1, Double(minimumStride))) { Value($0) }
  }
}

public struct DateBins: Equatable, Hashable, Sendable {
  public private(set) var thresholds: [Date]
  public init(thresholds: [Date]) { self.thresholds = thresholds }
  public init(timeInterval: TimeInterval, range: ClosedRange<Date>) {
    var t = [range.lowerBound]
    if timeInterval > 0 { while t.last! < range.upperBound { t.append(range.lowerBound + timeInterval * Double(t.count)) } }
    thresholds = t
  }
  public init(unit: Calendar.Component, by stride: Int = 1, range: ClosedRange<Date>, calendar: Calendar = .autoupdatingCurrent) { self.init(CalendarStep(component: unit, count: Swift.max(1, stride)), range, calendar) }
  public init(range: ClosedRange<Date>, desiredCount: Int = 10, calendar: Calendar = .autoupdatingCurrent) {
    self.init(.nice(range.lowerBound.timeIntervalSinceReferenceDate, range.upperBound.timeIntervalSinceReferenceDate, count: desiredCount + 1, unit: nil), range, calendar)
  }
  public init(data: [Date], desiredCount: Int? = nil, calendar: Calendar = .autoupdatingCurrent) {
    guard let a = data.min(), let b = data.max() else { self.init(thresholds: []); return }
    self.init(range: a ... b, desiredCount: desiredCount ?? bins(for: data.map(\.timeIntervalSinceReferenceDate)), calendar: calendar)
  }
  private init(_ s: CalendarStep, _ r: ClosedRange<Date>, _ c: Calendar) {
    var v = s.values(r.lowerBound.timeIntervalSinceReferenceDate, r.upperBound.timeIntervalSinceReferenceDate, c, out: (true, true)).map { Date(timeIntervalSinceReferenceDate: $0) }
    if v.count == 1, let n = c.date(byAdding: s.component, value: s.count, to: v[0]) { v.append(n) }
    self.init(thresholds: v)
  }
  public func index(for value: Date) -> Int { bin(value, thresholds) }
}
extension DateBins: RandomAccessCollection {
  public typealias Element = ChartBinRange<Date>
  public typealias Index = Int
  public var startIndex: Int { 0 }
  public var endIndex: Int { Swift.max(0, thresholds.count - 1) }
  public subscript(position: Int) -> ChartBinRange<Date> { ChartBinRange(thresholds[position], thresholds[position + 1], isLast: position == thresholds.count - 2) }
}
