# Experimental Linux ARM64 Mach-O `.ipa` Runner

Clean-room proof-of-concept that unpacks and executes unmodified Xcode-compiled `arm64` `PLATFORM_IOS` `.ipa`
binaries directly inside an Ubuntu 24.04 Linux container (no macOS VM, no Xcode inside the container).

## What it implements
- **Mach-O loader**: `mmap`, `LC_DYLD_CHAINED_FIXUPS` (symbol binds + rebases), `__objc_classlist` registration with
  non-fragile ivar sliding, relative `__objc_methlist` decoding, `__objc_classrefs` / `__objc_superrefs` patching,
  and `mprotect(PROT_READ|PROT_EXEC)` + icache flush.
- **ARM64 Objective-C ABI**: `objc_msgSend` / `objc_msgSendSuper2` preserving `x0-x8` / `d0-d7`, Apple Darwin
  stack-passed varargs (`NSString +stringWithFormat:`), and heap promotion of capturing Objective-C blocks
  (`_objc_retainBlock` / `_NSConcreteStackBlock`).
- **Mini-Foundation & Mini-UIKit**: `NSString`, `NSArray`/`NSMutableArray`, persistent `NSUserDefaults`, `UIColor`,
  `UIFont`, `UIScreen`, `UIView`/`CALayer`, `UILabel`, `UIButton`, `UITextField`, `UISwitch`, `UIScrollView`,
  `UIViewController`, `UINavigationController`, `UIAlertController`/`UIAlertAction`, software `786x1704 @2x` RGBA/PNG
  renderer, and the `apksim` TCP `--control` server.

## Scope & Limits
This proves the clean-room Linux Mach-O + mini-UIKit model works for basic Objective-C UIKit `.ipa`s (~21 ms boot,
~7 MB RSS). Production SwiftUI/Metal/WebKit/MapKit apps still require the macOS `uikitmac` or `coresim` backends.

## Run
```bash
docker build -t apksim-ios-linux experimental/ios-linux-macho
docker run --rm --entrypoint python3 apksim-ios-linux /opt/apksim-ios-linux/verify_linux_ipa.py
```
