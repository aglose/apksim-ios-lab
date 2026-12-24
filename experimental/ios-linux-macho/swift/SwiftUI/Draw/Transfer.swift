// An Image is given to other programs as a PNG, and made from any picture.
#if canImport(UIKit)
import CoreTransferable
import Foundation
import UIKit
import UniformTypeIdentifiers

extension Image: Transferable {
  public static var transferRepresentation: some TransferRepresentation {
    DataRepresentation<Image>(contentType: .png, exporting: { image in
      let picture: UIImage? = await MainActor.run {
        switch image.box.kind {
        case .native(let o): return o as? UIImage
        case .named(let n, let b): return UIImage(named: n, in: b, with: nil)
        case .system(let n): return UIImage(systemName: n)
        }
      }
      guard let data = picture?.pngData() else { throw _ApxTransferError.noSuchContent }
      return data
    }, importing: { data in
      guard let picture = UIImage(data: data) else { throw _ApxTransferError.noSuchContent }
      return Image(uiImage: picture)
    })
  }
}
#endif
