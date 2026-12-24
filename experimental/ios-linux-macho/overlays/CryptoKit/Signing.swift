import Foundation
@_implementationOnly import _ApxCrypto

public enum Curve25519 {
  public enum Signing {
    public struct PublicKey: Sendable {
      public let rawRepresentation: Data
      public init<D: ContiguousBytes>(rawRepresentation data: D) throws {
        rawRepresentation = data.withUnsafeBytes { Data($0) }
        guard rawRepresentation.count == 32 else { throw CryptoKitError.incorrectKeySize }
      }
      public func isValidSignature<S: DataProtocol, D: DataProtocol>(_ signature: S, for data: D) -> Bool {
        read(rawRepresentation) { p in read(Data(signature)) { s in read(Data(data)) { d in
          apx_ed25519_verify(p, s, d) == 1
        }}}
      }
    }
    public struct PrivateKey: Sendable {
      public let rawRepresentation: Data
      public init() { rawRepresentation = random(32) }
      public init<D: ContiguousBytes>(rawRepresentation data: D) throws {
        rawRepresentation = data.withUnsafeBytes { Data($0) }
        guard rawRepresentation.count == 32 else { throw CryptoKitError.incorrectKeySize }
      }
      public var publicKey: PublicKey {
        let bytes = read(rawRepresentation) { k in output(32) { apx_ed25519_public(k, $0) } }
        return try! PublicKey(rawRepresentation: bytes!)
      }
      public func signature<D: DataProtocol>(for data: D) throws -> Data {
        let signature = read(rawRepresentation) { k in read(Data(data)) { d in output(64) { apx_ed25519_sign(k, d, $0) } } }
        guard let signature else { throw CryptoKitError.authenticationFailure }
        return signature
      }
    }
  }
}

private func x963<D: ContiguousBytes>(_ key: D, size: Int) throws -> Data {
  let raw = key.withUnsafeBytes { Data($0) }
  guard raw.count == size else { throw CryptoKitError.incorrectKeySize }
  let point = read(raw) { k in output(1 + 2 * size) { apx_ec_public(k, $0) } }
  guard let point else { throw CryptoKitError.incorrectParameterSize }
  return point + raw
}

public enum P256 {
  public enum Signing {
    public struct PrivateKey: Sendable {
      public let x963Representation: Data
      public var rawRepresentation: Data { Data(x963Representation.suffix(32)) }
      public init<D: ContiguousBytes>(rawRepresentation data: D) throws {
        x963Representation = try x963(data, size: 32)
      }
    }
  }
}

public enum P384 {
  public enum Signing {
    public struct PrivateKey: Sendable {
      public let x963Representation: Data
      public var rawRepresentation: Data { Data(x963Representation.suffix(48)) }
      public init<D: ContiguousBytes>(rawRepresentation data: D) throws {
        x963Representation = try x963(data, size: 48)
      }
    }
  }
}

public enum P521 {
  public enum Signing {
    public struct PrivateKey: Sendable {
      public let x963Representation: Data
      public var rawRepresentation: Data { Data(x963Representation.suffix(66)) }
      public init<D: ContiguousBytes>(rawRepresentation data: D) throws {
        x963Representation = try x963(data, size: 66)
      }
    }
  }
}

extension P256.Signing {
  public struct ECDSASignature: Sendable {
    public let rawRepresentation: Data
    public init<D: DataProtocol>(rawRepresentation data: D) throws {
      guard data.count == 64 else { throw CryptoKitError.incorrectParameterSize }
      rawRepresentation = Data(data)
    }
  }
  public struct PublicKey: Sendable {
    public let x963Representation: Data
    public init<D: ContiguousBytes>(x963Representation data: D) throws {
      let point = data.withUnsafeBytes { Data($0) }
      guard read(point, { apx_p256_validate($0) }) == 1 else { throw CryptoKitError.incorrectParameterSize }
      x963Representation = point
    }
    public func isValidSignature<D: DataProtocol>(_ signature: ECDSASignature, for data: D) -> Bool {
      read(x963Representation) { p in read(Data(data)) { m in read(signature.rawRepresentation) { s in
        apx_p256_verify(p, m, s) == 1
      }}}
    }
  }
}

extension P256.Signing.PrivateKey {
  public var publicKey: P256.Signing.PublicKey {
    try! P256.Signing.PublicKey(x963Representation: x963Representation.prefix(65))
  }
  public func signature<D: DataProtocol>(for data: D) throws -> P256.Signing.ECDSASignature {
    let raw = read(x963Representation) { k in read(Data(data)) { m in output(64) { apx_p256_sign(k, m, $0) } } }
    guard let raw else { throw CryptoKitError.authenticationFailure }
    return try P256.Signing.ECDSASignature(rawRepresentation: raw)
  }
}
