# Test apps in Swift and SwiftUI

Only Xcode can build these: SwiftUI's interface comes with it. `.github/workflows/ios-swift-fixtures.yml` does so on a Mac
(started by hand, or by a push that changes this folder) and keeps the unsigned `.ipa` files as the artifact `swift-fixtures`. Put them into
`build/swift-fixtures/`, and `python3 tests/run.py Counter-ios15` runs one, without a name all of them. On a Mac:
`python3 build.py --targets 15.0 17.0 [NAME...]`. An app is built once for each deployment target that it can have, as the compiler
calls other functions of the system's libraries for each.

| App | From iOS | What it needs |
|---|---|---|
| HelloSwift | 15 | UIKit from Swift: one class, a button, string interpolation |
| SwiftCheck | 15 | the core library, concurrency, Foundation's Swift side and bridging: some 160 assertions in 16 groups, no SwiftUI |
| HelloUI | 15 | the least of SwiftUI: `App`, `WindowGroup`, `Text` |
| Counter | 15 | `@State`, stacks, buttons, `Stepper`, a view that comes and goes |
| Feed | 15 | UIKit: scenes, a table with a diffable data source, search, alerts, `URLSession`, `Codable`, user defaults |
| Classic | 15 | `ObservableObject`, `@Published`, Combine, `NavigationView`, `Form`, sheet, alert, `LazyVGrid`, `@AppStorage`, `@FocusState` |
| Quotes | 15 | an actor, a task group, `AsyncStream`, `@MainActor`, `.task`, `.searchable`, Combine's `debounce` |
| Ledger | 15 | Core Data: `NSManagedObject`, a background context, `@FetchRequest` |
| Todo | 17 | `@Observable`, `@Bindable`, `NavigationStack` with a path, form controls, `Grid`, swipe actions, error alerts |
| Layouts | 17 | `Layout`, `PreferenceKey`, `ViewModifier`, `Shape`, styles, `Canvas`, gestures, animations, `AsyncImage`, UIKit views |
| Notebook | 17 | SwiftData: `@Model`, `@Query`, `#Predicate`, a relationship |

`check.py` drives an app as those of `apps/` do; `server.py` is the small server that the network apps are pointed at with a link.
SwiftCheck's `Checks.swift` needs no UIKit and compiles with swift.org's compiler on Linux too, which shows whether a check is right.

`../demand.py` lists what apps import from the system's libraries, for these and for any other `.ipa`; `../../tests/demand.py`
checks it.
