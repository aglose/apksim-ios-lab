// In-process UIWindow/UIView hierarchy and UIAccessibility tree inspection for libapksim_ios_shim.dylib.
// Powers `viewtree`, `nodes`, `tap-text`, and shared window discovery on the main thread.
#ifndef APKSIM_IOS_UIKITMAC_SHIM_TREE_H
#define APKSIM_IOS_UIKITMAC_SHIM_TREE_H

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Returns connected UIWindows sorted ascending by windowLevel. Must be called on the main thread.
NSArray<UIWindow *> *apksim_shim_all_windows(BOOL visibleOnly);

/// Returns the active key UIWindow (or topmost visible window). Must be called on the main thread.
UIWindow * _Nullable apksim_shim_key_window(void);

/// Returns the display scale factor (pixels per point) for a window. Must be called on the main thread.
CGFloat apksim_shim_display_scale(UIWindow * _Nullable window);

/// Handles `viewtree [FILE]`: walks all windows and views on the main thread.
/// When outFile is non-nil, writes multiline output to outFile and returns "ok, N lines in PATH".
NSString *apksim_shim_tree_viewtree(NSString * _Nullable outFile);

/// Handles `nodes [tree] [all] [ids]`: walks accessibility/UIView properties on the main thread.
NSString *apksim_shim_tree_nodes(BOOL treeMode, BOOL includeAll, BOOL includeIds);

/// Handles `tap-text TEXT`: locates the first visible element matching TEXT (case-insensitive)
/// and taps its center pixel via shim_input. Returns "tapped X,Y" or "not found: TEXT".
NSString *apksim_shim_tree_tap_text(NSString *query);

/// Invokes `accessibilityActivate` on the deepest interactive SwiftUI accessibility element
/// containing device-pixel coordinate (px, py) in `window`. Must be called on the main thread.
BOOL apksim_shim_tree_activate_swiftui_at(UIWindow *window, double px, double py);

NS_ASSUME_NONNULL_END

#endif  // APKSIM_IOS_UIKITMAC_SHIM_TREE_H
