// What SceneKit has for Swift alone, from the public documentation: vectors of any numbers, geometry from arrays, the bounds as tuples.
@_exported import SceneKit
import Foundation
import simd

extension SCNVector3 {
  public init(_ x: Float, _ y: Float, _ z: Float) { self.init(x: x, y: y, z: z) }
  public init(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { self.init(x: Float(x), y: Float(y), z: Float(z)) }
  public init(_ x: Double, _ y: Double, _ z: Double) { self.init(x: Float(x), y: Float(y), z: Float(z)) }
  public init(_ x: Int, _ y: Int, _ z: Int) { self.init(x: Float(x), y: Float(y), z: Float(z)) }
  public init(_ v: SIMD3<Float>) { self.init(x: v.x, y: v.y, z: v.z) }
  public init(_ v: SIMD3<Double>) { self.init(x: Float(v.x), y: Float(v.y), z: Float(v.z)) }
}
extension SCNVector4 {
  public init(_ x: Float, _ y: Float, _ z: Float, _ w: Float) { self.init(x: x, y: y, z: z, w: w) }
  public init(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ w: CGFloat) { self.init(x: Float(x), y: Float(y), z: Float(z), w: Float(w)) }
  public init(_ x: Double, _ y: Double, _ z: Double, _ w: Double) { self.init(x: Float(x), y: Float(y), z: Float(z), w: Float(w)) }
  public init(_ x: Int, _ y: Int, _ z: Int, _ w: Int) { self.init(x: Float(x), y: Float(y), z: Float(z), w: Float(w)) }
  public init(_ v: SIMD4<Float>) { self.init(x: v.x, y: v.y, z: v.z, w: v.w) }
  public init(_ v: SIMD4<Double>) { self.init(x: Float(v.x), y: Float(v.y), z: Float(v.z), w: Float(v.w)) }
}
extension SIMD3 where Scalar == Float {
  public init(_ v: SCNVector3) { self.init(v.x, v.y, v.z) }
}
extension SIMD3 where Scalar == Double {
  public init(_ v: SCNVector3) { self.init(Double(v.x), Double(v.y), Double(v.z)) }
}
extension SIMD4 where Scalar == Float {
  public init(_ v: SCNVector4) { self.init(v.x, v.y, v.z, v.w) }
}
extension SIMD4 where Scalar == Double {
  public init(_ v: SCNVector4) { self.init(Double(v.x), Double(v.y), Double(v.z), Double(v.w)) }
}
extension SCNMatrix4 {
  public init(_ m: simd_float4x4) { self = SCNMatrix4FromMat4(m) }
}

extension SCNGeometryElement {
  /// `primitiveType` is one whose primitives have a fixed number of indices, which excludes polygons.
  public convenience init<IndexType: FixedWidthInteger>(indices: [IndexType], primitiveType: SCNGeometryPrimitiveType) {
    let count: Int
    switch primitiveType {
    case .triangles: count = indices.count / 3
    case .triangleStrip: count = max(0, indices.count - 2)
    case .line: count = indices.count / 2
    case .point: count = indices.count
    default: preconditionFailure("SCNGeometryElement: polygons do not have a fixed number of indices")
    }
    self.init(data: indices.withUnsafeBytes { Data($0) }, primitiveType: primitiveType, primitiveCount: count, bytesPerIndex: MemoryLayout<IndexType>.stride)
  }
}
extension SCNGeometrySource {
  @nonobjc public convenience init(vertices: [SCNVector3]) { self.init(__vertices: vertices, count: vertices.count) }
  @nonobjc public convenience init(normals: [SCNVector3]) { self.init(__normals: normals, count: normals.count) }
  @nonobjc public convenience init(textureCoordinates: [CGPoint]) { self.init(__textureCoordinates: textureCoordinates, count: textureCoordinates.count) }
}

extension SCNBoundingVolume {
  public var boundingBox: (min: SCNVector3, max: SCNVector3) {
    get {
      var low = SCNVector3(), high = SCNVector3()
      _ = __getBoundingBoxMin(&low, max: &high)
      return (low, high)
    }
    set {
      var low = newValue.min, high = newValue.max
      __setBoundingBoxMin(&low, max: &high)
    }
  }
  public var boundingSphere: (center: SCNVector3, radius: Float) {
    var center = SCNVector3(), radius: CGFloat = 0
    _ = __getBoundingSphereCenter(&center, radius: &radius)
    return (center, Float(radius))
  }
}
extension SCNSceneSource {
  public func entryWithIdentifier<T: AnyObject>(_ uid: String, withClass entryClass: T.Type) -> T? {
    __entry(withIdentifier: uid, with: entryClass) as? T
  }
}

// In Objective-C's collections and in `Any` that goes there, vectors and matrices are what NSValue holds.
extension SCNVector3: _ObjectiveCBridgeable {
  public func _bridgeToObjectiveC() -> NSValue { NSValue(scnVector3: self) }
  public static func _forceBridgeFromObjectiveC(_ source: NSValue, result: inout SCNVector3?) {
    precondition(_conditionallyBridgeFromObjectiveC(source, result: &result), "NSValue does not contain a SCNVector3")
  }
  public static func _conditionallyBridgeFromObjectiveC(_ source: NSValue, result: inout SCNVector3?) -> Bool {
    result = strcmp(source.objCType, NSValue(scnVector3: SCNVector3()).objCType) == 0 ? source.scnVector3Value : nil
    return result != nil
  }
  public static func _unconditionallyBridgeFromObjectiveC(_ source: NSValue?) -> SCNVector3 {
    var result: SCNVector3?
    _forceBridgeFromObjectiveC(source!, result: &result)
    return result!
  }
}
extension SCNVector4: _ObjectiveCBridgeable {
  public func _bridgeToObjectiveC() -> NSValue { NSValue(scnVector4: self) }
  public static func _forceBridgeFromObjectiveC(_ source: NSValue, result: inout SCNVector4?) {
    precondition(_conditionallyBridgeFromObjectiveC(source, result: &result), "NSValue does not contain a SCNVector4")
  }
  public static func _conditionallyBridgeFromObjectiveC(_ source: NSValue, result: inout SCNVector4?) -> Bool {
    result = strcmp(source.objCType, NSValue(scnVector4: SCNVector4()).objCType) == 0 ? source.scnVector4Value : nil
    return result != nil
  }
  public static func _unconditionallyBridgeFromObjectiveC(_ source: NSValue?) -> SCNVector4 {
    var result: SCNVector4?
    _forceBridgeFromObjectiveC(source!, result: &result)
    return result!
  }
}
extension SCNMatrix4: _ObjectiveCBridgeable {
  public func _bridgeToObjectiveC() -> NSValue { NSValue(scnMatrix4: self) }
  public static func _forceBridgeFromObjectiveC(_ source: NSValue, result: inout SCNMatrix4?) {
    precondition(_conditionallyBridgeFromObjectiveC(source, result: &result), "NSValue does not contain a SCNMatrix4")
  }
  public static func _conditionallyBridgeFromObjectiveC(_ source: NSValue, result: inout SCNMatrix4?) -> Bool {
    result = strcmp(source.objCType, NSValue(scnMatrix4: SCNMatrix4()).objCType) == 0 ? source.scnMatrix4Value : nil
    return result != nil
  }
  public static func _unconditionallyBridgeFromObjectiveC(_ source: NSValue?) -> SCNMatrix4 {
    var result: SCNMatrix4?
    _forceBridgeFromObjectiveC(source!, result: &result)
    return result!
  }
}
