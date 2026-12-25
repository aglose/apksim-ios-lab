// The marks as an app writes them, and what the chart keeps of each.
import CoreGraphics
import Foundation
import SwiftUI

@frozen public struct MarkDimension: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, Sendable {  // LAYOUT: guess
  @usableFromInline enum Kind { case automatic, fixed, inset, ratio }
  @usableFromInline var kind: Kind
  @usableFromInline var value: CGFloat
  init(_ k: Kind, _ v: CGFloat = 0) { kind = k; value = v }
  public static var automatic: MarkDimension { .init(.automatic) }
  public static func fixed(_ value: CGFloat) -> MarkDimension { .init(.fixed, value) }
  public static func inset(_ value: CGFloat) -> MarkDimension { .init(.inset, value) }
  public static func ratio(_ value: CGFloat) -> MarkDimension { .init(.ratio, value) }
  public init(floatLiteral value: Double) { self.init(.fixed, value) }
  public init(integerLiteral value: Int) { self.init(.fixed, CGFloat(value)) }
  func of(_ step: CGFloat, automatic: MarkDimension) -> CGFloat {
    switch kind {
    case .automatic: return automatic.kind == .automatic ? step : automatic.of(step, automatic: automatic)
    case .fixed: return value
    case .inset: return max(0, step - 2 * value)
    case .ratio: return step * value
    }
  }
}
@frozen public struct MarkStackingMethod: Sendable {                                  // LAYOUT: guess
  @usableFromInline enum Kind { case standard, normalized, center, unstacked }
  @usableFromInline var kind: Kind
  init(_ k: Kind) { kind = k }
  public static var standard: MarkStackingMethod { .init(.standard) }
  public static var normalized: MarkStackingMethod { .init(.normalized) }
  public static var center: MarkStackingMethod { .init(.center) }
  public static var unstacked: MarkStackingMethod { .init(.unstacked) }
}

/// Where a mark is in one direction.
enum Place {
  case at(Field), between(Field, Field), point(CGFloat?), points(CGFloat?, CGFloat?)
  var fields: [Field] { switch self { case .at(let f): return [f]; case .between(let a, let b): return [a, b]; default: return [] } }
  /// A scale is needed for it.
  var field: Field? { fields.first }
}
struct Mark {
  enum Kind { case bar, line, area, point, rule, rectangle, sector, function }
  var kind: Kind, x: Place, y: Place
  var width = MarkDimension.automatic, height = MarkDimension.automatic
  var stacking: MarkStackingMethod.Kind? = nil
  var series: Field? = nil
  var angle: Field? = nil, inner = MarkDimension.automatic, outer = MarkDimension.automatic, inset: CGFloat = 0
  var function: Function? = nil, isFilled = false
  var id = 0, look = Look()
  init(_ k: Kind, x: Place = .point(nil), y: Place = .point(nil)) { kind = k; self.x = x; self.y = y }
}

/// A mark that is one value of a public type.
@MainActor @preconcurrency protocol OneMark: ChartContent where Body == Never { var mark: Mark { get } }
extension OneMark {
  static func add(_ c: Self, _ i: Inputs) -> Outputs { i.into.add(c.mark, i); return Outputs() }
}

@MainActor @preconcurrency public struct BarMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) where X: Plottable, Y: Plottable { var m = Mark(.bar, x: .at(x.field), y: .at(y.field)); m.width = width; m.height = height; m.stacking = stacking.kind; mark = m }
  nonisolated public init<X, Y>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) where X: Plottable, Y: Plottable { var m = Mark(.bar, x: .at(x.field), y: .between(yStart.field, yEnd.field)); m.width = width; mark = m }
  nonisolated public init<X>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) where X: Plottable { var m = Mark(.bar, x: .at(x.field), y: .points(yStart, yEnd)); m.width = width; m.stacking = stacking.kind; mark = m }
  nonisolated public init<X, Y>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) where X: Plottable, Y: Plottable { var m = Mark(.bar, x: .between(xStart.field, xEnd.field), y: .at(y.field)); m.height = height; mark = m }
  nonisolated public init<Y>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) where Y: Plottable { var m = Mark(.bar, x: .points(xStart, xEnd), y: .at(y.field)); m.height = height; m.stacking = stacking.kind; mark = m }
  nonisolated public init<Y>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where Y: Plottable { let m = Mark(.bar, x: .points(xStart, xEnd), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init<X>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where X: Plottable { let m = Mark(.bar, x: .between(xStart.field, xEnd.field), y: .points(yStart, yEnd)); mark = m }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct LineMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y>(x: PlottableValue<X>, y: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.line, x: .at(x.field), y: .at(y.field)); mark = m }
  nonisolated public init<X, Y, S>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) where X: Plottable, Y: Plottable, S: Plottable { var m = Mark(.line, x: .at(x.field), y: .at(y.field)); m.series = series.field; mark = m }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct AreaMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y, S>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard) where X: Plottable, Y: Plottable, S: Plottable { var m = Mark(.area, x: .at(x.field), y: .at(y.field)); m.series = series.field; m.stacking = stacking.kind; mark = m }
  nonisolated public init<X, Y>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard) where X: Plottable, Y: Plottable { var m = Mark(.area, x: .at(x.field), y: .at(y.field)); m.stacking = stacking.kind; mark = m }
  nonisolated public init<X, Y>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.area, x: .at(x.field), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init<X, Y, S>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>) where X: Plottable, Y: Plottable, S: Plottable { var m = Mark(.area, x: .at(x.field), y: .between(yStart.field, yEnd.field)); m.series = series.field; mark = m }
  nonisolated public init<X, Y>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.area, x: .between(xStart.field, xEnd.field), y: .at(y.field)); mark = m }
  nonisolated public init<X, Y, S>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) where X: Plottable, Y: Plottable, S: Plottable { var m = Mark(.area, x: .between(xStart.field, xEnd.field), y: .at(y.field)); m.series = series.field; mark = m }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct PointMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y>(x: PlottableValue<X>, y: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.point, x: .at(x.field), y: .at(y.field)); mark = m }
  nonisolated public init<Y>(x: CGFloat? = nil, y: PlottableValue<Y>) where Y: Plottable { let m = Mark(.point, x: .point(x), y: .at(y.field)); mark = m }
  nonisolated public init<X>(x: PlottableValue<X>, y: CGFloat? = nil) where X: Plottable { let m = Mark(.point, x: .at(x.field), y: .point(y)); mark = m }
  nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) { gap("Chart3D: a mark with z"); mark = Mark(.point, x: .at(x.field), y: .at(y.field)) }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct RuleMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.rule, x: .at(x.field), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init<X>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where X: Plottable { let m = Mark(.rule, x: .at(x.field), y: .points(yStart, yEnd)); mark = m }
  nonisolated public init<Y>(x: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where Y: Plottable { let m = Mark(.rule, x: .point(x), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init<X, Y>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.rule, x: .between(xStart.field, xEnd.field), y: .at(y.field)); mark = m }
  nonisolated public init<Y>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>) where Y: Plottable { let m = Mark(.rule, x: .points(xStart, xEnd), y: .at(y.field)); mark = m }
  nonisolated public init<X>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: CGFloat? = nil) where X: Plottable { let m = Mark(.rule, x: .between(xStart.field, xEnd.field), y: .point(y)); mark = m }
  nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) { gap("Chart3D: a mark with z"); mark = Mark(.rule, x: .at(x.field), y: .at(y.field)) }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct RectangleMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init<X, Y>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic) where X: Plottable, Y: Plottable { var m = Mark(.rectangle, x: .at(x.field), y: .at(y.field)); m.width = width; m.height = height; mark = m }
  nonisolated public init<X, Y>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) where X: Plottable, Y: Plottable { var m = Mark(.rectangle, x: .at(x.field), y: .between(yStart.field, yEnd.field)); m.width = width; mark = m }
  nonisolated public init<X>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic) where X: Plottable { var m = Mark(.rectangle, x: .at(x.field), y: .points(yStart, yEnd)); m.width = width; mark = m }
  nonisolated public init<X, Y>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) where X: Plottable, Y: Plottable { var m = Mark(.rectangle, x: .between(xStart.field, xEnd.field), y: .at(y.field)); m.height = height; mark = m }
  nonisolated public init<Y>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic) where Y: Plottable { var m = Mark(.rectangle, x: .points(xStart, xEnd), y: .at(y.field)); m.height = height; mark = m }
  nonisolated public init<X, Y>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where X: Plottable, Y: Plottable { let m = Mark(.rectangle, x: .between(xStart.field, xEnd.field), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) { let m = Mark(.rectangle, x: .points(xStart, xEnd), y: .points(yStart, yEnd)); mark = m }
  nonisolated public init<Y>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) where Y: Plottable { let m = Mark(.rectangle, x: .points(xStart, xEnd), y: .between(yStart.field, yEnd.field)); mark = m }
  nonisolated public init<X>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) where X: Plottable { let m = Mark(.rectangle, x: .between(xStart.field, xEnd.field), y: .points(yStart, yEnd)); mark = m }
  nonisolated public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) { gap("Chart3D: a mark with z"); mark = Mark(.rectangle, x: .at(x.field), y: .at(y.field)) }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}

@MainActor @preconcurrency public struct SectorMark: ChartContent, OneMark {
  public typealias Body = Never
  let mark: Mark
  nonisolated public init(angle: PlottableValue<some Plottable>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil) { var m = Mark(.sector); m.angle = angle.field; m.inner = innerRadius; m.outer = outerRadius; m.inset = angularInset ?? 0; mark = m }
  public static func _collectChartContent(content: Self, inputs: _ChartContentCollectInputs) -> _ChartContentCollectOutputs { add(content, inputs) }
}
