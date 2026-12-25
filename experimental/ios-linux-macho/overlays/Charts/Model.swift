// From the marks to a picture without a size: the scales, what stacks on what, and where every mark is as a part of the plot.
import CoreGraphics
import Foundation
import SwiftUI

/// What the modifiers around a chart said.
struct Config {
  var x = ScaleSaid(), y = ScaleSaid()
  /// Nil: the axis that a chart has when nothing is said.
  var xAxis: [AxisSet]?, yAxis: [AxisSet]?, xHidden = false, yHidden = false
  var xTitles: [Title] = [], yTitles: [Title] = []
  var xStyle: ((ChartAxisContent) -> AnyView)?, yStyle: ((ChartAxisContent) -> AnyView)?, plotStyle: ((ChartPlotContent) -> AnyView)?
  var colors = VisualSaid<AnyShapeStyle>(), lines = VisualSaid<StrokeStyle>(), symbols = VisualSaid<AnyChartSymbolShape>(), sizes = VisualSaid<CGFloat>()
  var legend = Legend()
  var scrolls: Axis.Set = [], xScroll = ScrollSaid(), yScroll = ScrollSaid(), behavior: (any ChartScrollTargetBehavior)?
  var selectX: ((_ApxDatum?) -> Void)?, selectY: ((_ApxDatum?) -> Void)?, selectAngle: ((_ApxDatum?) -> Void)?
  var selectXs: ((_ApxDatum, _ApxDatum)?) -> Void = { _ in }, selectYs: ((_ApxDatum, _ApxDatum)?) -> Void = { _ in }, rangesX = false, rangesY = false
  var gesture: ((ChartProxy, AnyView) -> AnyView)?

  struct Title { var view: AnyView, position: AnnotationPosition, alignment: Alignment?, spacing: CGFloat? }
  struct Legend { var visibility = Visibility.automatic, position = AnnotationPosition.automatic, alignment: Alignment?, spacing: CGFloat?, view: AnyView? }
  struct ScrollSaid { var visible: Double?, initial: _ApxDatum?, now: _ApxDatum?, tell: ((_ApxDatum) -> _ApxDatum?)? }
}
/// What an app said about colors, symbols and the like.
struct VisualSaid<V> {
  var domain: _ApxDomain?, range: [V]?, map: ((_ApxDatum) -> V?)?, mapped: [_ApxDatum]?, type: ScaleType.Kind?
  /// The range as colors, where that is what it was.
  var colors: [Color]?
}
/// A scale whose results are not places.
struct VisualScale<V> {
  var values: [_ApxDatum] = [], index: [_ApxDatum: Int] = [:], range: [V], map: ((_ApxDatum) -> V?)?
  /// For numbers and dates: how far along the range they are.
  var scale: Scale?
  /// Between two results, when there is such a thing.
  var mix: ((V, V, Double) -> V)?
  func callAsFunction(_ d: _ApxDatum) -> V? {
    if let map { return map(d) }
    if let scale {
      guard let f = scale.fraction(d), !range.isEmpty else { return nil }
      let at = max(0, min(1, f)) * Double(range.count - 1), i = min(range.count - 1, Int(at))
      if let mix, i + 1 < range.count { return mix(range[i], range[i + 1], at - Double(i)) }
      return range[Int(at.rounded())]
    }
    guard let i = index[d], !range.isEmpty else { return nil }
    return range[i % range.count]                                                     // more values than colors: they begin again
  }
}

/// Where a mark is in one direction, in parts of the plot.
enum Side {
  /// A category, a unit or a value: how much of it the mark takes is said by its dimension. `part`: beside others (`position(by:)`).
  case band(MarkDimension, automatic: MarkDimension, part: Int, of: Int, span: MarkDimension)
  case span                       // from one value to another
  case points(CGFloat?, CGFloat?) // places in the plot
  case middle(CGFloat?)
}
struct Spot { var xSide = Side.points(nil, nil), ySide = Side.points(nil, nil), at = SIMD4<Double>(0, 1, 0, 1), isGood = true }

/// What is drawn as one: a mark, or all that belong to a line.
struct Item { var marks: [Int], look: Look, kind: Mark.Kind }

struct Tick { var datum: _ApxDatum, lo: Double, hi: Double, next: Double?, value: AxisValue }
struct AxisDrawn { var set: AxisSet, position: AxisMarkPosition.Kind, ticks: [(tick: Tick, parts: [AxisPart])], digits: Int, step: CalendarStep? }

/// How the marks of one direction are measured.
private struct Span { var lo: Double, hi: Double }

@MainActor final class Model {
  let marks: [Mark], groups: [Group], config: Config, environment: EnvironmentValues, size: CGSize
  var x: Scale?, y: Scale?
  /// The smallest distance of two values that have no step, in parts of the scale.
  private(set) var gapX = 0.0, gapY = 0.0
  private(set) var spots: [Spot] = [], items: [Item] = []
  /// Bars and areas along the direction that is measured.
  private var spanX: [Int: Span] = [:], spanY: [Int: Span] = [:]
  /// The last bars of their stacks.
  private(set) var ends: Set<Int> = []
  private var angles: [Int: Span] = [:]
  private(set) var total = 0.0
  var colors: VisualScale<AnyShapeStyle>?, lines: VisualScale<StrokeStyle>?, symbols: VisualScale<AnyChartSymbolShape>?, sizes: VisualScale<CGFloat>?
  private(set) var xAxis: [AxisDrawn] = [], yAxis: [AxisDrawn] = []
  /// Those of the masks.
  private(set) var masks: [Int: Model] = [:]
  var locale: Locale { environment.locale }

  init(_ c: Collector, _ config: Config, _ e: EnvironmentValues, _ size: CGSize, inside: Model? = nil) {
    marks = c.marks; groups = c.groups; self.config = config; environment = e; self.size = size
    items = Model.items(marks)
    stack()
    if let inside { x = inside.x; y = inside.y; colors = inside.colors; symbols = inside.symbols; sizes = inside.sizes; lines = inside.lines }
    else { (x, xAxis) = scale(.horizontal); (y, yAxis) = scale(.vertical); visuals() }
    gapX = gap(\.x, x); gapY = gap(\.y, y)
    spots = marks.indices.map(spot)
    for (i, g) in groups.enumerated() { if case .mask(let m) = g.kind { masks[i] = Model(m, config, e, size, inside: inside ?? self) } }
  }

  // MARK: Lines and areas

  /// What makes marks one line: the series, or without one how they look.
  private struct Key: Hashable { var kind: Mark.Kind, series: _ApxDatum?, by: [_ApxDatum?], style: AnyHashable? }
  private static func items(_ marks: [Mark]) -> [Item] {
    var items: [Item] = [], of: [Key: Int] = [:]
    for (i, m) in marks.enumerated() {
      guard m.kind == .line || m.kind == .area else { items.append(Item(marks: [i], look: m.look, kind: m.kind)); continue }
      var k = Key(kind: m.kind, series: m.series?.datum, by: [], style: nil)
      if m.series == nil {
        if case .by(let f)? = m.look.paint { k.by.append(f.datum) } else { k.by.append(nil) }
        if case .by(let f)? = m.look.symbol { k.by.append(f.datum) } else { k.by.append(nil) }
        if case .by(let f)? = m.look.line { k.by.append(f.datum) } else { k.by.append(nil) }
        k.by += m.look.position.map { $0.value.datum }
        if case .style(_, let s)? = m.look.paint { k.style = s }
      }
      if let n = of[k] { items[n].marks.append(i) } else { of[k] = items.count; items.append(Item(marks: [i], look: m.look, kind: m.kind)) }
    }
    return items
  }

  // MARK: Stacks

  /// The direction in which a bar or an area is measured from zero: that of its number.
  static func measured(_ m: Mark) -> Axis? {
    func plain(_ p: Place) -> Bool { if case .at(let f) = p, case .number = f.datum, f.end == nil { return true }; return false }
    func set(_ p: Place) -> Bool { if case .at = p { return true }; return false }
    if m.kind == .area { if case .between = m.x { return nil }; if case .between = m.y { return nil } }
    if m.kind != .bar && m.kind != .area { return nil }
    if set(m.x), set(m.y) { return plain(m.y) ? .vertical : plain(m.x) ? .horizontal : nil }
    if set(m.x), case .points = m.y { return plain(m.x) ? .horizontal : nil }
    if set(m.y), case .points = m.x { return plain(m.y) ? .vertical : nil }
    return nil
  }
  private struct Pile: Hashable { var kind: Mark.Kind, axis: Axis, base: _ApxDatum?, to: _ApxDatum?, beside: [_ApxDatum] }
  private func stack() {
    var piles: [Pile: [Int]] = [:], order: [Pile] = []
    var areas: [Axis: [Item]] = [:]
    for it in items {
      for i in it.marks {
        let m = marks[i]
        if m.kind == .sector { let v = max(0, m.angle?.datum.number ?? 0); angles[i] = Span(lo: total, hi: total + v); total += v; continue }
        guard let a = Model.measured(m) else { continue }
        let v = (a == .vertical ? m.y : m.x).field?.datum.number ?? 0, base = (a == .vertical ? m.x : m.y).field
        set(i, a, 0, v)
        if (m.stacking ?? .standard) == .unstacked { continue }
        if m.kind == .area { if i == it.marks[0] { areas[a, default: []].append(it) }; continue }
        let p = Pile(kind: m.kind, axis: a, base: base?.datum, to: base?.end, beside: m.look.position.map { $0.value.datum })
        if piles[p] == nil { order.append(p) }
        piles[p, default: []].append(i)
      }
    }
    for p in order {
      let all = piles[p]!, sum = all.reduce(0) { $0 + abs(value($1, p.axis)) }
      var up = 0.0, down = 0.0
      for i in all {
        let v = value(i, p.axis)
        if v < 0 { set(i, p.axis, down, down + v); down += v } else { set(i, p.axis, up, up + v); up += v }
      }
      if let i = all.last(where: { value($0, p.axis) > 0 }) { ends.insert(i) }
      if let i = all.last(where: { value($0, p.axis) < 0 }) { ends.insert(i) }
      let how = marks[all[0]].stacking ?? .standard
      for i in all { move(i, p.axis, how, sum, up + down) }
    }
    for (a, all) in areas {
      // An area stands on those before it; where they have no value of their own at a place it is between their neighbors'.
      var under: [[(Double, Double)]] = []
      func base(_ m: Mark) -> Double { let f = (a == .vertical ? m.x : m.y).field; return f?.datum.number ?? Double(place(f?.datum, a)) }
      func height(_ s: [(Double, Double)], _ at: Double) -> Double {
        guard let j = s.firstIndex(where: { $0.0 >= at }) else { return s.last.map { $0.0 == at ? $0.1 : 0 } ?? 0 }
        if s[j].0 == at { return s[j].1 }
        if j == 0 { return 0 }
        let k = (at - s[j - 1].0) / (s[j].0 - s[j - 1].0)
        return s[j - 1].1 + (s[j].1 - s[j - 1].1) * k
      }
      let lines = all.map { it in it.marks.map { (base(marks[$0]), value($0, a)) }.sorted { $0.0 < $1.0 } }
      for (n, it) in all.enumerated() {
        for i in it.marks {
          let at = base(marks[i]), v = value(i, a), below = under.reduce(0) { $0 + height($1, at) }
          let sum = lines.reduce(0) { $0 + abs(height($1, at)) }
          set(i, a, below, below + v)
          move(i, a, marks[i].stacking ?? .standard, sum, sum)
        }
        under.append(lines[n])
      }
    }
  }
  private var seen: [Axis: [_ApxDatum: Int]] = [:]
  /// The number of a category, for areas over categories.
  private func place(_ d: _ApxDatum?, _ a: Axis) -> Int { guard let d else { return 0 }; if let i = seen[a]?[d] { return i }; let n = seen[a]?.count ?? 0; seen[a, default: [:]][d] = n; return n }
  private func value(_ i: Int, _ a: Axis) -> Double { (a == .vertical ? marks[i].y : marks[i].x).field?.datum.number ?? 0 }
  private func set(_ i: Int, _ a: Axis, _ lo: Double, _ hi: Double) { if a == .vertical { spanY[i] = Span(lo: lo, hi: hi) } else { spanX[i] = Span(lo: lo, hi: hi) } }
  private func move(_ i: Int, _ a: Axis, _ how: MarkStackingMethod.Kind, _ sum: Double, _ end: Double) {
    guard let s = a == .vertical ? spanY[i] : spanX[i] else { return }
    switch how {
    case .center: set(i, a, s.lo - end / 2, s.hi - end / 2)
    // UNDOCUMENTED: the scale is that of a hundred parts, as in the pictures.
    case .normalized: if sum > 0 { set(i, a, s.lo / sum * 100, s.hi / sum * 100) }
    default: break
    }
  }

  // MARK: Scales

  private func scale(_ axis: Axis) -> (Scale?, [AxisDrawn]) {
    let isX = axis == .horizontal, said = isX ? config.x : config.y, side = isX ? \Mark.x : \Mark.y, spans = isX ? spanX : spanY
    var fields: [Field] = [], numbers: [Double] = []
    for (i, m) in marks.enumerated() {
      let f = m[keyPath: side].fields
      fields += f
      if let s = spans[i] { numbers.append(s.lo); numbers.append(s.hi) } else { for a in f { numbers += a.numbers } }
    }
    for m in marks { if let f = m.function { fields += f.fields(isX) } }
    var exact: [_ApxDatum]?, auto = AutomaticScaleDomain()
    switch said.domain { case .exact(let d)?: exact = d; case .automatic(let a)?: auto = a; case nil: break }
    if exact?.isEmpty == true { exact = nil }
    if fields.isEmpty && exact == nil { return (nil, []) }
    for m in marks { if let f = m.function { numbers += f.numbers(isX, x) ?? f.numbers(isX, said: isX ? said.domain : config.x.domain) } }
    let first = exact?.first ?? fields.first(where: { $0.datum.isCategory })?.datum ?? fields.first!.datum
    var s = Scale(kind: .category)
    if case .category = first {
      if let t = said.type, t != .category { Charts.gap("a scale of numbers for categories") }
    } else if said.type == .category {
      // Numbers as categories, by what they are called.
      Charts.gap("a scale of categories for numbers")
      s.kind = first.isDate ? .date : .number(.linear)
    } else { s.kind = first.isDate ? .date : .number(said.type.map { $0 == .date ? .linear : $0 } ?? .linear) }
    if let p = said.places { s.places = p }
    s.isReversed = auto.reversed ?? false
    if s.kind == .category {
      var d = exact ?? unique(fields.map(\.datum).filter(\.isCategory))
      if exact == nil, let change = auto.modify { d = change(d) }
      s.set(d.compactMap { if case .category(let c) = $0 { return c }; return nil })
      // The first category of y is at the top.
      if !isX { s.isReversed.toggle() }
      return (s, axes(axis, s, fields))
    }
    if let e = exact, let a = e.first?.number, let b = e.last?.number {
      s.a = min(a, b); s.b = max(a, b); if a > b { s.isReversed.toggle() }
      return (s, axes(axis, s, fields))
    }
    var given = numbers.filter { $0.isFinite && (s.type != .log || $0 > 0) }
    if s.kind != .date && s.type != .log && auto.includesZero != false { given.append(0) }
    if let change = auto.modify {
      let isDate = s.kind == .date, now = [given.min() ?? 0, given.max() ?? 0].map { isDate ? _ApxDatum.date($0) : .number($0) }
      given = change(now).compactMap(\.number)
    }
    s.a = given.min() ?? 0; s.b = given.max() ?? 1
    if s.a == s.b {                                                                   // UNDOCUMENTED: how wide a scale of one value is
      if s.kind == .date { s.a -= 43200; s.b += 43200 } else if s.type == .log { s.a /= 10; s.b *= 10 } else if s.a == 0 { s.b = 1 } else { s.a -= abs(s.a) / 2; s.b += abs(s.b) / 2 }
    }
    widen(&s, axis, fields)
    return (s, axes(axis, s, fields))
  }
  private func unique(_ d: [_ApxDatum]) -> [_ApxDatum] { var seen: Set<_ApxDatum> = []; return d.filter { seen.insert($0).inserted } }

  private func count(_ axis: Axis) -> Int {
    // UNDOCUMENTED: how many marks an axis has: one more for every 75 points.
    let long = axis == .horizontal ? size.width : size.height
    return max(3, min(8, Int((long / 75).rounded()) + 1))
  }
  private func sets(_ axis: Axis) -> [AxisSet] { (axis == .horizontal ? config.xAxis : config.yAxis) ?? [AxisSet(values: .automatic)] }
  private func calendar(_ said: Calendar?, _ fields: [Field]) -> Calendar { said ?? fields.lazy.compactMap(\.unit).first?.calendar ?? environment.calendar }
  /// A scale that nobody gave an end to goes on to the marks of its axis.
  private func widen(_ s: inout Scale, _ axis: Axis, _ fields: [Field]) {
    let (a, b) = (s.a, s.b)
    for set in sets(axis) {
      var lo = a, hi = b
      switch set.values.kind {
      case .these(let d): let n = d.filter { $0.isDate == (s.kind == .date) }.compactMap(\.number).filter { s.type != .log || $0 > 0 }; lo = min(a, n.min() ?? a); hi = max(b, n.max() ?? b)
      case .automatic, .stride, .calendar:
        let (l, h) = (set.values.low ?? (s.kind != .date), set.values.high ?? (s.kind != .date))
        if !l && !h { continue }
        if s.kind == .date {
          let v = step(set, a, b, axis, fields).values(a, b, calendar(nil, fields), out: (l, h)); if l, let f = v.first { lo = min(lo, f) }; if h, let e = v.last { hi = max(hi, e) }
        } else if s.type == .log { if l { lo = pow(10, floor(log10(a) + 1e-9)) }; if h { hi = pow(10, ceil(log10(b) - 1e-9)) } }
        else { let k = stride(set, a, b, axis); if l { lo = Steps.down(a, k) }; if h { hi = Steps.up(b, k) } }
      }
      s.a = min(s.a, lo); s.b = max(s.b, hi)
    }
  }
  private func stride(_ set: AxisSet, _ a: Double, _ b: Double, _ axis: Axis) -> Double {
    switch set.values.kind { case .stride(let s) where s > 0: return s; case .automatic(let least, let n): return Steps.nice(a, b, count: n ?? count(axis), atLeast: least ?? 0); default: return Steps.nice(a, b, count: count(axis)) }
  }
  private func step(_ set: AxisSet, _ a: Double, _ b: Double, _ axis: Axis, _ fields: [Field]) -> CalendarStep {
    let unit = fields.lazy.compactMap(\.unit).first?.component
    switch set.values.kind { case .calendar(let c, let n, _): return CalendarStep(component: c, count: max(1, n)); case .automatic(_, let n): return .nice(a, b, count: n ?? count(axis), unit: unit); default: return .nice(a, b, count: count(axis), unit: unit) }
  }
  private func axes(_ axis: Axis, _ s: Scale, _ fields: [Field]) -> [AxisDrawn] {
    let isX = axis == .horizontal
    if isX ? config.xHidden : config.yHidden { return [] }
    // The part of the scale that is seen has as many marks as an axis has.
    var a = s.a, b = s.b
    if config.scrolls.contains(isX ? .horizontal : .vertical), let v = (isX ? config.xScroll : config.yScroll).visible, v < b - a { b = a + v }
    return sets(axis).map { set in
      var d: [_ApxDatum], digits = 0, by: CalendarStep?
      switch (set.values.kind, s.kind) {
      case (.these(let v), _): d = v.filter { s.band($0).map { $0.0 >= -1e-9 && $0.1 <= 1 + 1e-9 } ?? false }
        if s.kind == .date { by = v.count > 1 ? CalendarStep.nice(s.a, s.b, count: v.count, unit: nil) : step(set, a, b, axis, fields) }
        digits = v.compactMap(\.number).map(Model.digits).max() ?? 0
      case (_, .category): d = s.categories.map { .category($0) }
      case (let k, .date):
        by = step(set, a, b, axis, fields)
        var c: Calendar?
        if case .calendar(_, _, let own) = k { c = own }
        d = by!.values(s.a, s.b, calendar(c, fields)).map { .date($0) }
      default:
        if s.type == .log, case .automatic = set.values.kind {
          let i = Int(ceil(log10(s.a) - 1e-9)), j = Int(floor(log10(s.b) + 1e-9)), every = max(1, (j - i) / max(1, count(axis)))
          var v = i <= j ? Swift.stride(from: i, through: j, by: every).map { pow(10, Double($0)) } : []
          if j - i < 2 { v = (i - 1 ... max(i, j)).flatMap { e in [1, 2, 5].map { $0 * pow(10, Double(e)) } }.filter { $0 >= s.a * 0.999 && $0 <= s.b * 1.001 } }
          d = v.map { .number($0) }; digits = v.map(Model.digits).max() ?? 0
        } else { let k = stride(set, a, b, axis); d = Steps.values(s.a, s.b, k).map { .number($0) }; digits = Model.digits(k) }
      }
      let bands = d.map { s.band($0) ?? (0, 0) }
      let ticks = d.indices.map { i -> (tick: Tick, parts: [AxisPart]) in
        let v = AxisValue(index: i, count: d.count, datum: d[i])
        let unit = fields.lazy.compactMap(\.unit).first
        // Where the stretch that a centered label is in the middle of ends.
        var next = i + 1 < d.count ? bands[i + 1].0 : nil
        if next == nil, case .date(let t) = d[i], let c = by ?? unit.map({ CalendarStep(component: $0.component, count: 1) }) {
          next = calendar(nil, fields).date(byAdding: c.component == .quarter ? .month : c.component, value: c.component == .quarter ? 3 * c.count : c.count, to: Date(timeIntervalSinceReferenceDate: t)).flatMap { s.fraction($0.timeIntervalSinceReferenceDate) }
        } else if next == nil, i > 0, s.kind != .category { next = 2 * bands[i].0 - bands[i - 1].0 }
        return (Tick(datum: d[i], lo: bands[i].0, hi: bands[i].1, next: next, value: v), set.marks.map { $0(v) } ?? Model.usual(isX, set))
      }
      var p = set.position
      if p == .automatic || isX != (p == .top || p == .bottom) { p = isX ? .bottom : s.kind == .category ? .leading : .trailing }
      return AxisDrawn(set: set, position: p, ticks: ticks, digits: digits, step: by)
    }
  }
  private static func usual(_ isX: Bool, _ set: AxisSet) -> [AxisPart] {
    let label = AxisPart(kind: .label(AxisLabel(format: set.format)))
    return (isX ? [AxisPart(kind: .grid, stroke: set.stroke), AxisPart(kind: .tick(.automatic), stroke: set.stroke)] : [AxisPart(kind: .grid, stroke: set.stroke)]) + [label]
  }
  /// How many digits after the point it takes to write a number.
  static func digits(_ v: Double) -> Int {
    guard v != 0, v.isFinite else { return 0 }
    for n in 0 ..< 12 { let k = abs(v) * pow(10, Double(n)); if k.rounded() > 0, abs(k.rounded() - k) < 1e-6 * k { return n } }
    return v.magnitude < 1 ? 12 : 6
  }

  private func gap(_ p: KeyPath<Mark, Place>, _ s: Scale?) -> Double {
    guard let s, s.kind != .category else { return 0 }
    let v = Set(marks.compactMap { m -> Double? in if (m.kind == .bar || m.kind == .rectangle), case .at(let f) = m[keyPath: p], f.end == nil { return s.fraction(f.datum) }; return nil }).sorted()
    return zip(v, v.dropFirst()).map { $1 - $0 }.min() ?? 0
  }

  // MARK: Places

  private func spot(_ i: Int) -> Spot {
    let m = marks[i]
    if m.kind == .sector { let a = angles[i]!, t = max(total, 1e-300); return Spot(at: SIMD4(a.lo / t, a.hi / t, 0, 0)) }
    if m.kind == .function { return Spot() }
    var s = Spot()
    func side(_ p: Place, _ scale: Scale?, _ span: Span?, _ d: MarkDimension, _ axis: Axis) -> (Side, Double, Double)? {
      if let span { guard let scale, let a = scale.fraction(scale.type == .log && span.lo <= 0 ? scale.a : span.lo), let b = scale.fraction(span.hi) else { return nil }; return (.span, a, b) }
      switch p {
      case .points(let a, let b): return (.points(a, b), 0, 1)
      case .point(let c): return (.middle(c), 0.5, 0.5)
      case .between(let a, let b): guard let scale, let p = scale.band(a), let q = scale.band(b) else { return nil }; return (.span, a.datum.isCategory ? min(p.0, q.0) : p.0, a.datum.isCategory ? max(p.1, q.1) : q.1)
      case .at(let f):
        guard let scale, let b = scale.band(f) else { return nil }
        // UNDOCUMENTED: bins have a line between them; what stands for one value without a step is 8 points wide, or less if it has to be.
        let automatic: MarkDimension = b.0 == b.1 ? .fixed(8) : f.end != nil && f.unit == nil ? (m.kind == .bar ? .inset(0.5) : .ratio(1)) : m.kind == .rectangle ? .ratio(1) : .ratio(0.7)
        var part = 0, of = 1, span = MarkDimension.automatic
        for p in m.look.position where (p.axis ?? beside(m)) == axis { let all = besides(p.value); if let n = all[p.value.datum] { part = part * all.count + n; of *= all.count; span = p.span } }
        return (.band(d, automatic: automatic, part: part, of: of, span: span), b.0, b.1)
      }
    }
    guard let a = side(m.x, x, spanX[i], m.width, .horizontal), let b = side(m.y, y, spanY[i], m.height, .vertical) else { s.isGood = false; return s }
    s.xSide = a.0; s.ySide = b.0; s.at = SIMD4(a.1, a.2, b.1, b.2)
    return s
  }
  /// The direction in which `position(by:)` puts marks beside each other: that of the categories or units, or else x.
  private func beside(_ m: Mark) -> Axis {
    if let a = Model.measured(m) { return a == .vertical ? .horizontal : .vertical }
    if case .at(let f) = m.x, f.datum.isCategory || f.end != nil { return .horizontal }
    if case .at(let f) = m.y, f.datum.isCategory || f.end != nil { return .vertical }
    return .horizontal
  }
  private var groupsBeside: [_ApxDatum: Int]?
  private func besides(_ f: Field) -> [_ApxDatum: Int] {
    if let g = groupsBeside { return g }
    var g: [_ApxDatum: Int] = [:]
    for m in marks { for p in m.look.position where g[p.value.datum] == nil { g[p.value.datum] = g.count } }
    groupsBeside = g; return g
  }

  // MARK: Colors, symbols, lines and sizes

  /// The color of a number.
  private(set) var mixed: ((_ApxDatum) -> Color?)?
  /// UNDOCUMENTED after the third.
  static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .cyan, .yellow, .pink, .indigo, .mint, .brown, .teal]
  static let shapes: [BasicChartSymbolShape] = [.circle, .square, .triangle, .diamond, .pentagon, .plus, .cross, .asterisk]
  static let dashes: [[CGFloat]] = [[], [6, 4], [2, 3], [8, 3, 2, 3], [12, 4], [8, 3, 2, 3, 2, 3]]
  private func visuals() {
    let e = environment
    colors = visual(config.colors, { if case .by(let f)? = $0.paint { return f }; return nil }, usual: Model.palette.map { AnyShapeStyle($0) },
                    numbers: [AnyShapeStyle(Color(red: 0.8, green: 0.9, blue: 1)), AnyShapeStyle(Color.blue)], mix: nil)
    if colors?.scale != nil, let c = colors, let f = Model.blend(c, config.colors, e) { mixed = f; colors!.map = { f($0).map { AnyShapeStyle($0) } } }
    lines = visual(config.lines, { if case .by(let f)? = $0.line { return f }; return nil }, usual: Model.dashes.map { StrokeStyle(lineWidth: 2, dash: $0) }, numbers: nil, mix: nil)
    symbols = visual(config.symbols, { if case .by(let f)? = $0.symbol { return f }; return nil }, usual: Model.shapes.map { AnyChartSymbolShape($0) }, numbers: nil, mix: nil)
    sizes = visual(config.sizes, { if case .by(let f)? = $0.size { return f }; return nil }, usual: [30, 60, 90, 120, 150, 180], numbers: [10, 200], mix: { $0 + ($1 - $0) * CGFloat($2) })   // UNDOCUMENTED
  }
  private func visual<V>(_ said: VisualSaid<V>, _ by: (Look) -> Field?, usual: [V], numbers: [V]?, mix: ((V, V, Double) -> V)?) -> VisualScale<V>? {
    let fields = marks.compactMap { by($0.look) }
    if fields.isEmpty && said.map == nil && said.mapped == nil { return nil }
    var d = unique(fields.map(\.datum)), exact: [_ApxDatum]?, auto = AutomaticScaleDomain()
    switch said.domain { case .exact(let e)?: exact = e; case .automatic(let a)?: auto = a; case nil: break }
    if let m = said.mapped { exact = m }
    if let e = exact, e.first?.isCategory ?? true || said.mapped != nil { d = e } else if let change = auto.modify { d = change(d) }
    if auto.reversed == true { d.reverse() }
    var v = VisualScale(values: d, range: said.range ?? usual, map: said.map, mix: mix)
    for (i, x) in d.enumerated() where v.index[x] == nil { v.index[x] = i }
    if said.map == nil, let first = d.first, !first.isCategory, let numbers, said.type != .category {
      let all = (exact ?? d).compactMap(\.number)
      var s = Scale(kind: first.isDate ? .date : .number(said.type ?? .linear))
      s.a = all.min() ?? 0; s.b = all.max() ?? 1
      if exact == nil, !first.isDate, s.type != .log, auto.includesZero != false { s.a = min(0, s.a); s.b = max(0, s.b) }
      if let e = exact?.compactMap(\.number), let f = e.first, let l = e.last { s.isReversed = f > l }
      if auto.reversed == true { s.isReversed = true }
      if s.a == s.b { s.b = s.a + 1 }
      v.scale = s; v.range = said.range ?? numbers
    }
    return v
  }
  /// Colors between colors. What is a style and not a color cannot be mixed: the nearest one is taken.
  private static func blend(_ c: VisualScale<AnyShapeStyle>, _ said: VisualSaid<AnyShapeStyle>, _ e: EnvironmentValues) -> ((_ApxDatum) -> Color?)? {
    let known: [Color] = said.range == nil ? [Color(red: 0.8, green: 0.9, blue: 1), .blue] : said.colors ?? []
    guard known.count > 1, let s = c.scale else { return nil }
    let r = known.map { $0.resolve(in: e) }
    return { d in
      guard let f = s.fraction(d) else { return nil }
      let at = max(0, min(1, f)) * Double(r.count - 1), i = min(r.count - 2, Int(at)), k = Float(at - Double(i)), a = r[i], b = r[i + 1]
      return Color(.sRGB, red: Double(a.red + (b.red - a.red) * k), green: Double(a.green + (b.green - a.green) * k), blue: Double(a.blue + (b.blue - a.blue) * k), opacity: Double(a.opacity + (b.opacity - a.opacity) * k))
    }
  }
  func style(_ l: Look) -> AnyShapeStyle {
    switch l.paint { case .style(let s, _)?: return s; case .by(let f)?: return colors?(f.datum) ?? AnyShapeStyle(.tint); case nil: return AnyShapeStyle(.tint) }
  }
  func stroke(_ l: Look) -> StrokeStyle {
    switch l.line { case .style(let s)?: return s; case .by(let f)?: return lines?(f.datum) ?? StrokeStyle(lineWidth: 2); case nil: return StrokeStyle(lineWidth: 2) }
  }
  func shape(_ l: Look) -> AnyChartSymbolShape? {
    switch l.symbol { case .shape(let s)?: return s; case .by(let f)?: return symbols?(f.datum); default: return nil }
  }
  /// UNDOCUMENTED: a symbol without a size has the area of a circle that is 8 points wide.
  func area(_ l: Look) -> CGFloat { if case .area(let a)? = l.size { return a }; if case .by(let f)? = l.size { return sizes?(f.datum) ?? 50 }; return 50 }

  // MARK: Words

  func text(_ d: _ApxDatum, _ a: AxisDrawn? = nil) -> String {
    switch d {
    case .category(let s): return s
    case .number(let n):
      if let a, n != 0 { return n.formatted(.number.precision(.fractionLength(a.digits)).locale(locale)) }
      return n.formatted(.number.locale(locale))
    case .date(let t):
      let at = Date(timeIntervalSinceReferenceDate: t)
      var f = Date.FormatStyle(locale: locale, calendar: environment.calendar, timeZone: environment.timeZone)
      switch a?.step?.component {
      case .second?, .nanosecond?: f = f.hour().minute().second()
      case .minute?: f = f.hour().minute()
      case .hour?: f = f.hour()
      case .day?, .weekday?, .weekOfYear?, .weekOfMonth?: f = f.month(.abbreviated).day()
      case .month?, .quarter?: f = f.month(.abbreviated)
      case .year?, .era?, .yearForWeekOfYear?: f = f.year()
      default: f = f.year().month(.abbreviated).day()
      }
      return f.format(at)
    }
  }
  /// What is read out for a mark. UNDOCUMENTED: the value of x is the label, the others are the value.
  func words(_ i: Int) -> (String, String) {
    let m = marks[i], e = environment
    func said(_ f: Field) -> String {
      var s = text(f.datum)
      if let u = f.unit, case .date(let t) = f.datum { s = text(f.datum, AxisDrawn(set: AxisSet(values: .automatic), position: .bottom, ticks: [], digits: 0, step: CalendarStep(component: u.component, count: 1))); _ = t }
      else if let end = f.end { s += " \u{2013} " + text(end) }
      return s
    }
    func whole(_ p: Place) -> [String] { p.fields.map { let l = $0.label._apxString(in: e); return l.isEmpty ? said($0) : "\(l): \(said($0))" } }
    var parts: [String] = []
    if let a = m.angle { parts.append(whole(.at(a))[0]) }
    // What is measured is the value, the other direction the label: with bars that lie that is y.
    let lies = Model.measured(m) == .horizontal && !m.y.fields.isEmpty
    parts += whole(lies ? m.x : m.y)
    for f in [by(m.look.paint), m.series].compactMap({ $0 }) { let s = whole(.at(f))[0]; if !parts.contains(s) { parts.append(s) } }
    let x = (lies ? m.y : m.x).fields.map(said).joined(separator: " \u{2013} ")
    let label = m.look.label?._apxString(in: e) ?? (x.isEmpty ? parts.first ?? "" : x)
    if m.look.label == nil && x.isEmpty && !parts.isEmpty { parts.removeFirst() }
    return (label, m.look.value?._apxString(in: e) ?? parts.joined(separator: ", "))
  }
  private func by(_ p: Paint?) -> Field? { if case .by(let f)? = p { return f }; return nil }
}
extension Model {
  /// How many times as long as what is seen the plot is. UNDOCUMENTED: without a visible length half of it is seen.
  var zoom: (CGFloat, CGFloat) {
    func one(_ a: Axis.Set, _ said: Config.ScrollSaid, _ s: Scale?) -> CGFloat {
      guard config.scrolls.contains(a), let s else { return 1 }
      let all = s.kind == .category ? Double(s.categories.count) : s.b - s.a
      guard let v = said.visible, v > 0 else { return 2 }
      return max(1, all / v)
    }
    return (one(.horizontal, config.xScroll, x), one(.vertical, config.yScroll, y))
  }
}
