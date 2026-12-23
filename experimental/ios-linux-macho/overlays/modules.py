"""What each overlay is made of, for overlays/build.py: sources of the releases that overlays/fetch.py gets, and changes to them."""
NEW, MID, OLD = "6.2.4/stdlib/public/Platform/", "5.4.3/stdlib/public/Darwin/", "5.2.5/stdlib/public/Darwin/"


def files(folder, names):
    return [folder + n for n in names.split()]


# The sources of _Concurrency, in the order of its CMakeLists.txt.
CONCURRENCY = """
Actor AsyncLet CheckedContinuation Errors Executor ExecutorBridge ExecutorAssertions AsyncCompactMapSequence AsyncDropFirstSequence
AsyncDropWhileSequence AsyncFilterSequence AsyncFlatMapSequence AsyncIteratorProtocol AsyncMapSequence AsyncPrefixSequence
AsyncPrefixWhileSequence AsyncSequence AsyncThrowingCompactMapSequence AsyncThrowingDropWhileSequence AsyncThrowingFilterSequence
AsyncThrowingFlatMapSequence AsyncThrowingMapSequence AsyncThrowingPrefixWhileSequence PartialAsyncTask GlobalActor
GlobalConcurrentExecutor MainActor PriorityQueue SourceCompatibilityShims Task Task+PriorityEscalation Task+TaskExecutor
TaskCancellation TaskGroup DiscardingTaskGroup TaskLocal TaskSleep AsyncStreamBuffer AsyncStream AsyncThrowingStream Deque/_DequeBuffer
Deque/_DequeBufferHeader Deque/_DequeSlot Deque/_UnsafeWrappedBuffer Deque/Compatibility Deque/Deque+Storage Deque/Deque+UnsafeHandle
Deque/Deque Deque/Deque+Codable Deque/Deque+Collection Deque/Deque+CustomDebugStringConvertible Deque/Deque+CustomReflectable
Deque/Deque+CustomStringConvertible Deque/Deque+Equatable Deque/Deque+ExpressibleByArrayLiteral Deque/Deque+Extras Deque/Deque+Hashable
Deque/Deque+Testing Deque/UnsafeMutableBufferPointer+Utilities Clock ContinuousClock SuspendingClock TaskSleepDuration
UnimplementedExecutor CooperativeExecutor PlatformExecutorDarwin PlatformExecutorLinux PlatformExecutorWindows PlatformExecutorOpenBSD
PlatformExecutorFreeBSD DispatchExecutor CFExecutor ExecutorImpl
Task+immediate.swift.gyb Task+init.swift.gyb TaskGroup+addTask.swift.gyb"""

OSLOG = """
OSLogMessage.swift OSLogIntegerFormatting.swift OSLogStringAlignment.swift OSLogIntegerTypes.swift OSLogStringTypes.swift
OSLogNSObjectType.swift OSLogFloatingPointTypes.swift OSLogSwiftProtocols.swift OSLogPrivacy.swift OSLogFloatFormatting.swift"""
FOUNDATION = """
AffineTransform.swift Boxing.swift Calendar.swift CharacterSet.swift CheckClass.swift Codable.swift Collections+DataProtocol.swift
ContiguousBytes.swift Data.swift DataProtocol.swift Date.swift DateComponents.swift DateInterval.swift Decimal.swift
DispatchData+DataProtocol.swift FileManager.swift Foundation.swift IndexPath.swift IndexSet.swift JSONEncoder.swift Locale.swift
Measurement.swift Notification.swift NSArray.swift NSCoder.swift NSData+DataProtocol.swift NSDate.swift NSDictionary.swift NSError.swift
NSExpression.swift NSFastEnumeration.swift NSGeometry.swift NSIndexSet.swift NSItemProvider.swift NSNumber.swift NSObject.swift
NSPredicate.swift NSRange.swift NSSet.swift NSSortDescriptor.swift NSString.swift NSStringAPI.swift
NSStringEncodings.swift NSTextCheckingResult.swift NSUndoManager.swift NSURL.swift PersonNameComponents.swift PlistEncoder.swift
Pointers+DataProtocol.swift Progress.swift ReferenceConvertible.swift Scanner.swift String.swift TimeZone.swift URL.swift URLCache.swift
URLComponents.swift URLRequest.swift URLSession.swift UUID.swift NSValue.swift.gyb"""
# In the order in which they need one another. `import CoreGraphics` in Swift is the overlay, which exports the framework.
MODULES = {
    "Darwin": {"sources": files(NEW, "Platform.swift TiocConstants.swift POSIXError.swift MachError.swift tgmath.swift.gyb Darwin.swift.gyb"),
               "flags": ["-DSWIFT_ENABLE_REFLECTION"]},
    # Only the module, for `async` in the overlays and in what is type-checked: the library itself is built with the core library.
    "_Concurrency": {
        "sources": files("6.2.4/stdlib/public/Concurrency/", " ".join(n if n.endswith(".gyb") else n + ".swift" for n in CONCURRENCY.split())),
        "flags": ["-parse-stdlib", "-DSWIFT_STDLIB_TASK_TO_THREAD_MODEL_CONCURRENCY=0", "-DSWIFT_CONCURRENCY_USES_DISPATCH",
                  "-DSWIFT_CONCURRENCY_ENABLE_DISPATCH", *(a for f in (
                      "IsolatedAny Extern BitwiseCopyable AllowUnsafeAttribute NonescapableTypes LifetimeDependence Lifetimes "
                      "MemorySafetyAttributes BuiltinModule").split() for a in ("-enable-experimental-feature", f))],
        "include": "6.2.4/stdlib/public/Concurrency/InternalShims", "link": "swift_Concurrency", "module only": True},
    "ObjectiveC": {"sources": files(MID, "ObjectiveC/ObjectiveC.swift")},
    "Dispatch": {"sources": files(MID + "Dispatch/", "Dispatch.swift Block.swift Data.swift IO.swift Private.swift Queue.swift Source.swift Time.swift")},
    "CoreFoundation": {"sources": files(MID, "CoreFoundation/CoreFoundation.swift")},
    "CoreGraphics": {"sources": files(MID + "CoreGraphics/", "CoreGraphics.swift Private.swift CGFloat.swift.gyb")},
    "os": {"sources": files(OLD + "os/", "os_log.swift os_signpost.swift format.m os_trace_blob.c") + files("6.2.4/stdlib/private/OSLog/", OSLOG)},
    # A stand-in, the overlay as Swift last had it (iOS 14, without Combine): enough for the ones below and for type-checking.
    "Foundation": {"sources": files(MID + "Foundation/", FOUNDATION), "module only": True, "concurrency": True},
    "CoreAudio": {"sources": files(OLD, "CoreAudio/CoreAudio.swift")},
    "CoreMedia": {"sources": files(OLD + "CoreMedia/", "CMTime.swift CMTimeRange.swift")},
    "QuartzCore": {"sources": files(OLD, "QuartzCore/NSValue.swift.gyb")},
    "CoreImage": {"sources": files(OLD, "CoreImage/CoreImage.swift")},
    "CoreLocation": {"sources": files(OLD + "CoreLocation/", "CLError.swift NSValue.swift.gyb")},
    "CoreData": {"sources": files(OLD + "CoreData/", "CocoaError.swift NSManagedObjectContext.swift CoreData.mm"), "concurrency": True},
    "Contacts": {"sources": files(OLD, "Contacts/CNError.swift")},
    "UniformTypeIdentifiers": {},
    "UIKit": {"sources": files(OLD + "UIKit/", "UIKit.swift UIKit_FoundationExtensions.swift.gyb DesignatedInitializers.mm"), "concurrency": True},
    "MapKit": {"sources": files(OLD, "MapKit/NSValue.swift.gyb")},
    "Photos": {"sources": files(OLD + "Photos/", "PHChange.swift")},
    "PhotosUI": {"concurrency": True},
    "AVFoundation": {"sources": files(OLD + "AVFoundation/", "AVCapturePhotoOutput.swift NSValue.swift.gyb")},
}

# {"<Module>/<file>": [(old text, new text)]}
PATCHES = {
    # The initializer that newer versions of it leave in programs.
    "Dispatch/Block.swift": [("\t// Used by DispatchQueue.synchronously<T>", """\t@usableFromInline internal init(flags: DispatchWorkItemFlags, block: @escaping @convention(block) () -> Void) {
\t\t_block = _swift_dispatch_block_create_with_qos_class(
\t\t\t__dispatch_block_flags_t(rawValue: flags.rawValue), QOS_CLASS_UNSPECIFIED, 0, block)
\t}

\t// Used by DispatchQueue.synchronously<T>""")],
    "UIKit/UIKit.swift": [("import _SwiftUIKitOverlayShims\n", "")],
    "Foundation/Codable.swift": [("#if !(os(iOS) && (arch(i386) || arch(arm)))", "#if canImport(Combine)")],
    "Foundation/Locale.swift": [("CFLocaleCopyDisplayNameForPropertyValue(unsafeBitCast(_wrapped, to: CFLocale.self), .calendarIdentifier, "
                                 "Calendar._toNSCalendarIdentifier(calendarIdentifier).rawValue as CFString) as String?",
                                 "_wrapped.localizedString(forCalendarIdentifier: Calendar._toNSCalendarIdentifier(calendarIdentifier).rawValue)")],
    "Foundation/URL.swift": [("        if url.isFileReferenceURL() {", "        if false {")],
}
# {"<Module>/<file>": [first words of a declaration]}: what the stand-in goes without, as the framework here has nothing below it.
WITHOUT = {
    "AVFoundation/AVCapturePhotoOutput.swift": ["extension AVCapturePhotoSettings"],
    "AVFoundation/NSValue.swift.gyb": ["extension CMTimeMapping:"],
    # There are no focus engine, drag and drop or paste configuration here.
    "UIKit/UIKit.swift": ["extension UIFocusEnvironment", "extension UIFocusItem", "extension UIDragDropSession", "extension UIDropSession",
                          "extension UIPasteConfiguration", "extension UIPasteboard"],
    "UIKit/UIKit_FoundationExtensions.swift.gyb": ["public var thumbnailDictionary :"],
    "CoreData/CocoaError.swift": ["public var persistentStoreSaveConflicts:"],
    "Foundation/Locale.swift": ["public static func identifier(fromWindowsLocaleCode", "public static func windowsLocaleCode("],
    "Foundation/NSStringAPI.swift": ["public func completePath(", "public func enumerateLinguisticTags<", "public func linguisticTags<",
                                     "public func enumerateLinguisticTagsIn(", "public func linguisticTagsIn(", "public func completePathInto("],
    "Foundation/NSItemProvider.swift": ["public func registerObject<"],
    "Foundation/URL.swift": [
        "public var fileSecurity:", "public var ubiquitousItemDownloadingStatus :", "public var ubiquitousSharedItemCurrentUserRole:",
        "public var ubiquitousSharedItemCurrentUserPermissions:", "public init(resolvingAliasFileAt", "public func checkPromisedItemIsReachable(",
        "public mutating func setTemporaryResourceValue(", "public func promisedItemResourceValues(",
        "public static func resourceValues(forKeys", "public static func writeBookmarkData(", "public static func bookmarkData(withContentsOf"],
    "Foundation/URLSession.swift": ["public var negotiatedTLSProtocolVersion:", "public var negotiatedTLSCipherSuite:",
                                    "public var localPort:", "public var remotePort:"],
}
# {"<Framework>": [(old text, new text)]}: the same for API notes.
NOTES = {
    # There is no NSPointerFunctions class here for its options to be in.
    # And two names that were changed after those notes.
    "Foundation": [("- Name: NSPointerFunctionsOptions\n  SwiftName: NSPointerFunctions.Options\n", ""), ("SwiftName: rangeAt(_:)", "SwiftName: range(at:)"),
                   ("SwiftName: resultByAdjustingRangesWithOffset(_:)", "SwiftName: adjustingRanges(offset:)")],
}
