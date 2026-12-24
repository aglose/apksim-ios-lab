// A managed object tells SwiftUI and others that it is about to change, as documented.
import Combine
import CoreData

extension NSManagedObject: ObservableObject {}
