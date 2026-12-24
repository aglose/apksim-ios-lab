// Shaders of an app, written in Metal: they are named and kept, and what they would have done is left out and said.
#if canImport(UIKit)
import CoreGraphics
import Foundation

@dynamicMemberLookup public struct ShaderLibrary: Equatable, @unchecked Sendable {
  enum Source: Equatable { case bundle(Bundle), data(Data), url(URL) }
  let source: Source
  public static let `default` = ShaderLibrary.bundle(.main)
  public static func bundle(_ bundle: Bundle) -> ShaderLibrary { ShaderLibrary(source: .bundle(bundle)) }
  init(source: Source) { self.source = source }
  public init(data: Data) { source = .data(data) }
  public init(url: URL) { source = .url(url) }
  public static subscript(dynamicMember name: String) -> ShaderFunction { ShaderFunction(library: .default, name: name) }
  public subscript(dynamicMember name: String) -> ShaderFunction { ShaderFunction(library: self, name: name) }
}
@dynamicCallable public struct ShaderFunction: Equatable, Sendable {
  public var library: ShaderLibrary, name: String
  public init(library: ShaderLibrary, name: String) { self.library = library; self.name = name }
  public func dynamicallyCall(withArguments args: [Shader.Argument]) -> Shader { Shader(function: self, arguments: args) }
}
public struct Shader: Equatable, Sendable {
  public struct Argument: Equatable, Sendable {
    enum Kind: Equatable, @unchecked Sendable { case floats([Float]), array([Float]), box, color(Color), colors([Color]), image(Image), data(Data) }
    let kind: Kind
    public static func float<T: BinaryFloatingPoint>(_ x: T) -> Argument { Argument(kind: .floats([Float(x)])) }
    public static func float2<T: BinaryFloatingPoint>(_ x: T, _ y: T) -> Argument { Argument(kind: .floats([Float(x), Float(y)])) }
    public static func float3<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T) -> Argument { Argument(kind: .floats([Float(x), Float(y), Float(z)])) }
    public static func float4<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T, _ w: T) -> Argument { Argument(kind: .floats([Float(x), Float(y), Float(z), Float(w)])) }
    public static func float2(_ point: CGPoint) -> Argument { float2(point.x, point.y) }
    public static func float2(_ size: CGSize) -> Argument { float2(size.width, size.height) }
    public static func float2(_ vector: CGVector) -> Argument { float2(vector.dx, vector.dy) }
    public static func floatArray(_ array: [Float]) -> Argument { Argument(kind: .array(array)) }
    public static var boundingRect: Argument { Argument(kind: .box) }
    public static func color(_ color: Color) -> Argument { Argument(kind: .color(color)) }
    public static func colorArray(_ array: [Color]) -> Argument { Argument(kind: .colors(array)) }
    public static func image(_ image: Image) -> Argument { Argument(kind: .image(image)) }
    public static func data(_ data: Data) -> Argument { Argument(kind: .data(data)) }
  }
  public struct UsageType: Hashable, Sendable {
    let name: String
    public static let shapeStyle = UsageType(name: "shapeStyle"), colorEffect = UsageType(name: "colorEffect"), distortionEffect = UsageType(name: "distortionEffect"), layerEffect = UsageType(name: "layerEffect")
  }
  public var function: ShaderFunction, arguments: [Argument], dithersColor = false
  public init(function: ShaderFunction, arguments: [Argument]) { self.function = function; self.arguments = arguments }
  public func compile(as type: UsageType) async throws { _apxGap("Shader.compile") }
}
extension Shader: ShapeStyle {
  public typealias Resolved = Never
  /// A gray stands where the shader would have painted.
  public static func _apxFill(_ s: Self, _ e: EnvironmentValues, level: Int) -> _ApxFill { _apxGap("the shader \(s.function.name) as a style: Metal shaders are not run"); return Color.gray.box.kind.fill(e) }
}
extension ShapeStyle where Self == Shader { public static func shader(_ shader: Shader) -> Shader { shader } }
extension View {
  nonisolated public func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some View { if isEnabled { _apxGap("the shader \(shader.function.name) as an effect: Metal shaders are not run") }; return self }
  nonisolated public func distortionEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some View { colorEffect(shader, isEnabled: isEnabled) }
  nonisolated public func layerEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some View { colorEffect(shader, isEnabled: isEnabled) }
}
#endif
