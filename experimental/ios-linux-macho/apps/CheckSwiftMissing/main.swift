// An app starts although it is linked with frameworks that are not there, and says so. What it then does with one of them is in $USE.
import Foundation
import Later
import Needed

struct Own: Sensor { func read() -> Reading { Reading(value: 1) } }
final class OwnStation: Station { override func report() -> String { "own" } }
struct Plain { var n = 3 }

setvbuf(stdout, nil, _IOLBF, 0)
print("started", Plain().n)
if #available(iOS 99, *) { print("shines", shine(Glow(radius: 1))) }
print("class", NSClassFromString("CheckSwiftMissing.OwnStation") as Any)
switch ProcessInfo.processInfo.environment["USE"] ?? "" {
case "nothing": makeNothing { _ in }; print("went on")
case "static": Center.prepare(limit: 3)
case "number": print("number", makeNumber())
case "type": print("type", Reading.self)
case "name": print("name", [Reading].self)  // by its mangled name, which points at the type's descriptor
case "value": print("value", Own().read().value)
case "class": print("class", OwnStation().report())
case "protocol": print("protocol", (Plain() as Any) is any Sensor)
case "async": Task { print("async", (try? await Center.current().fetch()) as Any) }; RunLoop.main.run(until: Date(timeIntervalSinceNow: 2))
default: break
}
print("DONE")
