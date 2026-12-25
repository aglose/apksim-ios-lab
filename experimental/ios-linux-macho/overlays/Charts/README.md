# Charts

Swift Charts, written from Apple's [public documentation](https://developer.apple.com/documentation/charts) over the public API of our SwiftUI.
The library is loaded only by an app that imports it.

An evaluator (`Content.swift`, `Modifiers.swift`) turns the content of a chart into a flat list of marks. `Model.swift` stacks them, finds the
scales, the axes and the colors, and gives each mark its place as parts of the plot, 0 to 1. `Draw.swift` draws that at a size, in one canvas,
and animates the parts. `Chart.swift` lays out the plot, the labels, the titles and the legend. `Plots.swift` has the plots of iOS 18: they make
the same marks, one for each element. `Proxy.swift` answers what an app asks, and says where a scroll rests.

## What is there

- `BarMark`, `LineMark`, `AreaMark`, `PointMark`, `RuleMark`, `RectangleMark`, `SectorMark` with every initializer of iOS 16 to 18; `Plot`, `ForEach`,
  conditions, optionals, `AnyChartContent`, content types of the app's own.
- Numbers, dates with units, categories and the app's own `Plottable` types; `ChartBinRange`, `NumberBins`, `DateBins`.
- Stacking (standard, normalized, center, unstacked), `position(by:)`, `foregroundStyle(by:)`, `symbol(by:)`, `symbolSize(by:)`, `lineStyle(by:)`; all
  interpolation methods; symbols, also views; annotations; opacity, blur, shadow, clip shape, mask, corner radius, offset, z index.
- Axes with `AxisMarks`, grid lines, ticks, labels, formats, presets, positions and titles; linear, logarithmic, power, square root,
  symmetric logarithmic, date and category scales with their domains and ranges; scales for colors, symbols, sizes and lines; legends.
- `ChartProxy`, `chartOverlay`, `chartBackground`, `chartPlotStyle`, axis styles, `chartGesture`, selection of a value, a range or an angle.
- Charts that scroll in one or both directions, with positions, visible domains and `ChartScrollTargetBehavior`.
- `BarPlot`, `LinePlot`, `AreaPlot`, `PointPlot`, `RulePlot`, `RectanglePlot`, `SectorPlot` with key paths, and lines and areas of a function.
- Right to left, numbers and dates of the locale, dark appearance, an accessibility element for each mark.

## What is missing

- **Charts in three dimensions** (iOS 26): `Chart3D`, `SurfacePlot`, their content and `chartZ...`. The names are not in the library, and an app that
  reaches one gets the gap of a missing name. A mark with a `z` value reports a gap and is drawn without it.
- `AnnotationOverflowResolution.Strategy.padScale` reports a gap and moves the annotation into the chart instead.
- `compositingLayer(style:)` reports a gap and passes the content through.
- VoiceOver's audio graph: there is no reader here. The accessibility elements of the marks are there, those of plotted functions are not.

## What is guessed

The documentation gives few numbers. What follows is from its pictures or chosen, and marked `UNDOCUMENTED` in the code:

- An axis has a mark for about each 75 points of its length, 3 to 8 of them, at multiples of 1, 2, 2.5 or 5 times a power of ten, and the domain is
  widened to the marks (that it is, is documented). Numbers start at zero.
- The x axis is at the bottom with dashed lines, labels stand 4 points after their line; the y axis is on the trailing side with solid ones; an axis
  of categories stands on the leading side, its first category on top.
- A bar takes 70 % of its step, 8 points without one. A `RectangleMark` fills its cell, as in the picture; the text beside it says 70 %.
- A line is 2 points wide, a symbol has an area of 50, the outer corners of a bar a radius of 2.
- Colors in order: blue, green, orange, purple, red, cyan, yellow, pink, indigo, mint, brown, teal.
- An annotation is 4 points away and moved into the chart; over a sector it stands at the middle of the ring.
- A selection lasts as long as the finger is down; a range is chosen by dragging and ends with a tap. On a chart that scrolls a drag scrolls.
- What a value-aligned scroll does with its limit, and the steps of `NumberBins` without a count (Scott's rule).
- The layout in memory of the types that apps hold directly is taken from the names that two published apps import (`swift/wanted/Charts.tsv`).

## Checks

`CheckCharts` has 29 pages. Its check measures bars, stacks, curves, sectors and scales in pixels, reads the labels, touches, scrolls and animates
the charts, gives them no data, single values and numbers that are none, and compares the gaps. Its pictures of each page, and of five in the dark,
are in `build/shots`. `swift/wanted/coverage.py` compares the names: all 131 that the two apps import are there.
