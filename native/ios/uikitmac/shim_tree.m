// In-process UIWindow/UIView hierarchy and UIAccessibility inspection for UIKitForMac apps.
// Mirrors the wire format of ViewTree.java and Nodes.java so apksim tooling (drive.py,
// crawl.py, mcp.py) works identically across Android and iOS.
#import "shim_tree.h"
#import "shim_input.h"

#include <math.h>

static void run_tree_main_sync(dispatch_block_t block) {
  if ([NSThread isMainThread]) {
    block();
  } else {
    dispatch_sync(dispatch_get_main_queue(), block);
  }
}

NSArray<UIWindow *> *apksim_shim_all_windows(BOOL visibleOnly) {
  UIApplication *app = [UIApplication sharedApplication];
  if (!app) return @[];

  NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
  for (UIScene *scene in app.connectedScenes) {
    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
    UIWindowScene *ws = (UIWindowScene *)scene;
    for (UIWindow *w in ws.windows) {
      if (visibleOnly && (w.hidden || w.alpha <= 0.001 || CGRectIsEmpty(w.bounds))) continue;
      [windows addObject:w];
    }
  }

  [windows sortUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
    if (a.windowLevel < b.windowLevel) return NSOrderedAscending;
    if (a.windowLevel > b.windowLevel) return NSOrderedDescending;
    return NSOrderedSame;
  }];
  return windows;
}

UIWindow *apksim_shim_key_window(void) {
  UIApplication *app = [UIApplication sharedApplication];
  if (!app) return nil;

  for (UIScene *scene in app.connectedScenes) {
    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
    UIWindowScene *ws = (UIWindowScene *)scene;
    for (UIWindow *w in ws.windows) {
      if (w.isKeyWindow && !w.hidden) return w;
    }
  }
  NSArray<UIWindow *> *vis = apksim_shim_all_windows(YES);
  return vis.lastObject;
}

CGFloat apksim_shim_display_scale(UIWindow *window) {
  if (window) {
    CGFloat s = window.traitCollection.displayScale;
    if (s > 0.0) return s;
    if (window.contentScaleFactor > 0.0) return window.contentScaleFactor;
  }
  return 2.0;
}

// Escapes quotes, backslashes, and line breaks identically to Nodes.quote().
static NSString *quote_value(NSString *v) {
  if (v.length == 0) return @"";
  NSMutableString *s = [v mutableCopy];
  [s replaceOccurrencesOfString:@"\\" withString:@"\\\\" options:0 range:NSMakeRange(0, s.length)];
  [s replaceOccurrencesOfString:@"\"" withString:@"\\\"" options:0 range:NSMakeRange(0, s.length)];
  [s replaceOccurrencesOfString:@"\n" withString:@"\\n" options:0 range:NSMakeRange(0, s.length)];
  [s replaceOccurrencesOfString:@"\r" withString:@"\\r" options:0 range:NSMakeRange(0, s.length)];
  return s;
}

static NSString *extract_view_text(UIView *v) {
  if ([v isKindOfClass:[UILabel class]]) {
    return ((UILabel *)v).text ?: @"";
  }
  if ([v isKindOfClass:[UIButton class]]) {
    UIButton *btn = (UIButton *)v;
    return btn.currentTitle ?: btn.titleLabel.text ?: @"";
  }
  if ([v isKindOfClass:[UITextField class]]) {
    return ((UITextField *)v).text ?: @"";
  }
  if ([v isKindOfClass:[UITextView class]]) {
    return ((UITextView *)v).text ?: @"";
  }
  if ([v isKindOfClass:[UISearchBar class]]) {
    return ((UISearchBar *)v).text ?: @"";
  }
  if ([v isKindOfClass:[UISegmentedControl class]]) {
    UISegmentedControl *seg = (UISegmentedControl *)v;
    NSInteger idx = seg.selectedSegmentIndex;
    if (idx >= 0 && (NSUInteger)idx < seg.numberOfSegments) {
      return [seg titleForSegmentAtIndex:(NSUInteger)idx] ?: @"";
    }
  }
  if ([v isKindOfClass:[UINavigationBar class]]) {
    return ((UINavigationBar *)v).topItem.title ?: @"";
  }
  return @"";
}

static NSString *extract_view_hint(UIView *v) {
  if ([v isKindOfClass:[UITextField class]]) {
    NSString *ph = ((UITextField *)v).placeholder;
    if (ph.length > 0) return ph;
  }
  if ([v isKindOfClass:[UISearchBar class]]) {
    NSString *ph = ((UISearchBar *)v).placeholder;
    if (ph.length > 0) return ph;
  }
  return v.accessibilityHint ?: @"";
}

static NSString *extract_view_desc(UIView *v, NSString *text) {
  NSString *label = v.accessibilityLabel ?: @"";
  NSString *val = v.accessibilityValue ?: @"";
  if (label.length > 0 && ![label isEqualToString:text]) {
    if (val.length > 0 && ![val isEqualToString:label] && ![val isEqualToString:text]) {
      return [NSString stringWithFormat:@"%@ (%@)", label, val];
    }
    return label;
  }
  if (val.length > 0 && ![val isEqualToString:text]) {
    return val;
  }
  return @"";
}

static BOOL view_is_editable(UIView *v) {
  if ([v isKindOfClass:[UITextField class]]) return ((UITextField *)v).enabled;
  if ([v isKindOfClass:[UITextView class]]) return ((UITextView *)v).editable;
  if ([v isKindOfClass:[UISearchBar class]]) return YES;
  return NO;
}

static BOOL view_is_password(UIView *v) {
  if ([v isKindOfClass:[UITextField class]]) return ((UITextField *)v).secureTextEntry;
  return NO;
}

static BOOL view_is_clickable(UIView *v) {
  if (!v.userInteractionEnabled) return NO;
  if ([v isKindOfClass:[UIControl class]]) return ((UIControl *)v).enabled;
  if ([v isKindOfClass:[UITableViewCell class]] || [v isKindOfClass:[UICollectionViewCell class]]) return YES;
  UIAccessibilityTraits traits = v.accessibilityTraits;
  if ((traits & UIAccessibilityTraitButton) || (traits & UIAccessibilityTraitLink)) return YES;
  for (UIGestureRecognizer *gr in v.gestureRecognizers) {
    if (gr.enabled && [gr isKindOfClass:[UITapGestureRecognizer class]]) return YES;
  }
  return NO;
}

static BOOL view_is_long_clickable(UIView *v) {
  if (!v.userInteractionEnabled) return NO;
  for (UIGestureRecognizer *gr in v.gestureRecognizers) {
    if (gr.enabled && [gr isKindOfClass:[UILongPressGestureRecognizer class]]) return YES;
  }
  return NO;
}

static BOOL view_is_scrollable(UIView *v) {
  if (![v isKindOfClass:[UIScrollView class]]) return NO;
  UIScrollView *sv = (UIScrollView *)v;
  if (!sv.scrollEnabled) return NO;
  return sv.contentSize.height > sv.bounds.size.height + 1.0 ||
         sv.contentSize.width > sv.bounds.size.width + 1.0;
}

static NSString *view_role(UIView *v) {
  UIAccessibilityTraits traits = v.accessibilityTraits;
  if (traits & UIAccessibilityTraitButton) return @"Button";
  if (traits & UIAccessibilityTraitLink) return @"Link";
  if (traits & UIAccessibilityTraitHeader) return @"Header";
  if (traits & UIAccessibilityTraitSearchField) return @"SearchField";
  if (traits & UIAccessibilityTraitAdjustable) return @"Slider";
  if (traits & UIAccessibilityTraitImage) return @"Image";
  if (traits & UIAccessibilityTraitStaticText) return @"StaticText";

  if ([v isKindOfClass:[UIButton class]]) return @"Button";
  if ([v isKindOfClass:[UITextField class]] || [v isKindOfClass:[UITextView class]]) return @"EditText";
  if ([v isKindOfClass:[UISwitch class]]) return @"Switch";
  if ([v isKindOfClass:[UISlider class]]) return @"Slider";
  if ([v isKindOfClass:[UILabel class]]) return @"TextView";
  if ([v isKindOfClass:[UIImageView class]]) return @"ImageView";
  if ([v isKindOfClass:[UIScrollView class]]) return @"ScrollView";
  return NSStringFromClass([v class]) ?: @"UIView";
}

static CGRect pixel_rect_in_window(UIView *v, UIWindow *w, CGFloat scale) {
  CGRect r = [w convertRect:v.bounds fromView:v];
  return CGRectMake(r.origin.x * scale, r.origin.y * scale, r.size.width * scale, r.size.height * scale);
}

static void walk_viewtree(UIView *v, UIWindow *win, CGFloat scale, int depth, NSMutableString *out, int *count) {
  (*count)++;
  for (int i = 0; i < depth; i++) [out appendString:@"  "];

  NSString *clsName = NSStringFromClass([v class]) ?: @"UIView";
  [out appendString:clsName];

  NSString *aid = v.accessibilityIdentifier;
  if (aid.length > 0) {
    [out appendFormat:@" #%@", aid];
  }

  CGRect px = pixel_rect_in_window(v, win, scale);
  [out appendFormat:@" @%d,%d %dx%d",
      (int)llround(px.origin.x), (int)llround(px.origin.y),
      (int)llround(px.size.width), (int)llround(px.size.height)];

  if (v.hidden) [out appendString:@" hidden"];
  if (v.alpha < 0.999) [out appendFormat:@" alpha=%.2f", v.alpha];
  if (!v.userInteractionEnabled) [out appendString:@" no-touch"];
  if (view_is_clickable(v)) [out appendString:@" click"];
  if (view_is_long_clickable(v)) [out appendString:@" longclick"];
  if ([v isFirstResponder]) [out appendString:@" focused"];

  NSString *text = extract_view_text(v);
  if (text.length > 0) {
    [out appendFormat:@" text=\"%@\"", view_is_password(v) ? @"•••" : quote_value(text)];
  }
  NSString *alabel = v.accessibilityLabel;
  if (alabel.length > 0 && ![alabel isEqualToString:text]) {
    [out appendFormat:@" a11y=\"%@\"", quote_value(alabel)];
  }
  [out appendString:@"\n"];

  for (UIView *sub in v.subviews) {
    walk_viewtree(sub, win, scale, depth + 1, out, count);
  }
}

NSString *apksim_shim_tree_viewtree(NSString *outFile) {
  __block NSString *tree = nil;
  run_tree_main_sync(^{
    NSArray<UIWindow *> *wins = apksim_shim_all_windows(NO);
    if (wins.count == 0) {
      tree = @"(no windows)\n";
      return;
    }
    NSMutableString *b = [NSMutableString string];
    for (NSUInteger i = 0; i < wins.count; i++) {
      UIWindow *w = wins[i];
      CGFloat scale = apksim_shim_display_scale(w);
      CGRect px = pixel_rect_in_window(w, w, scale);
      [b appendFormat:@"window %lu: %@@%d,%d %dx%d%@%@\n",
          (unsigned long)i,
          NSStringFromClass([w class]) ?: @"UIWindow",
          (int)llround(px.origin.x), (int)llround(px.origin.y),
          (int)llround(px.size.width), (int)llround(px.size.height),
          w.isKeyWindow ? @" focused" : @"",
          w.hidden ? @" hidden" : @""];
      int count = 0;
      walk_viewtree(w, w, scale, 1, b, &count);
      [b appendFormat:@"  (%d %@)\n", count, count == 1 ? @"view" : @"views"];
    }
    tree = [b copy];
  });

  if (outFile.length > 0) {
    NSError *err = nil;
    if (![tree writeToFile:outFile atomically:YES encoding:NSUTF8StringEncoding error:&err]) {
      return [NSString stringWithFormat:@"error: failed to write viewtree: %@", err.localizedDescription];
    }
    NSArray<NSString *> *lines = [tree componentsSeparatedByString:@"\n"];
    NSUInteger lineCount = lines.count > 0 && [lines.lastObject length] == 0 ? lines.count - 1 : lines.count;
    return [NSString stringWithFormat:@"ok, %lu lines in %@", (unsigned long)lineCount, outFile];
  }

  NSString *trimmed = [tree stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  return [trimmed stringByReplacingOccurrencesOfString:@"\n" withString:@"; "];
}

static void walk_nodes(UIView *v, UIWindow *win, CGFloat scale, CGRect winPx, int depth,
                       BOOL treeMode, BOOL includeIds, int *seqId, NSMutableString *out) {
  if (v.hidden || v.alpha <= 0.001) return;

  int myId = ++(*seqId);
  CGRect px = pixel_rect_in_window(v, win, scale);
  int l = (int)llround(px.origin.x);
  int t = (int)llround(px.origin.y);
  int r = (int)llround(px.origin.x + px.size.width);
  int b = (int)llround(px.origin.y + px.size.height);

  NSString *text = extract_view_text(v);
  NSString *hint = extract_view_hint(v);
  NSString *desc = extract_view_desc(v, text);
  NSString *resId = v.accessibilityIdentifier ?: @"";
  BOOL editable = view_is_editable(v);
  BOOL password = view_is_password(v);
  BOOL clickable = view_is_clickable(v);
  BOOL longClickable = view_is_long_clickable(v);
  BOOL scrollable = view_is_scrollable(v);
  BOOL offscreen = !CGRectIntersectsRect(px, winPx);

  BOOL useful = text.length > 0 || hint.length > 0 || desc.length > 0 ||
                resId.length > 0 || editable || clickable || v.isAccessibilityElement;

  NSMutableArray<NSString *> *actions = [NSMutableArray array];
  if (clickable) [actions addObject:@"click"];
  if (longClickable) [actions addObject:@"long-click"];
  if (editable) [actions addObject:@"set-text"];
  if (scrollable) [actions addObject:@"scroll"];

  if (treeMode) {
    if (out.length > 0) [out appendString:@"\x1e"];
    [out appendFormat:@"%d %@ ", depth, NSStringFromClass([v class]) ?: @"UIView"];
    if (includeIds) [out appendFormat:@"id=v%d ", myId];
    [out appendFormat:@"[%d,%d,%d,%d] ", l, t, r, b];
    if (editable) [out appendString:password ? @"password-field " : @"field "];
    if (clickable) [out appendString:@"clickable "];
    if (scrollable) [out appendString:@"scrollable "];
    if (offscreen) [out appendString:@"offscreen "];
    if (text.length > 0) [out appendFormat:@"text=\"%@\" ", password ? @"•••" : quote_value(text)];
    if (hint.length > 0) [out appendFormat:@"hint=\"%@\" ", quote_value(hint)];
    if (desc.length > 0) [out appendFormat:@"desc=\"%@\" ", quote_value(desc)];
    if (resId.length > 0) [out appendFormat:@"resId=\"%@\" ", quote_value(resId)];
    [out appendFormat:@"role=\"%@\" ", quote_value(view_role(v))];
    if (actions.count > 0) {
      [out appendFormat:@"actions=\"%@\" ", [actions componentsJoinedByString:@","]];
    }
  } else if (useful) {
    [out appendFormat:@"[%d,%d,%d,%d] ", l, t, r, b];
    if (editable) [out appendString:password ? @"password-field " : @"field "];
    if (clickable) [out appendString:@"clickable "];
    if (offscreen) [out appendString:@"offscreen "];
    if (text.length > 0) [out appendFormat:@"text=\"%@\" ", password ? @"•••" : quote_value(text)];
    if (hint.length > 0) [out appendFormat:@"hint=\"%@\" ", quote_value(hint)];
    if (desc.length > 0) [out appendFormat:@"desc=\"%@\" ", quote_value(desc)];
    if (resId.length > 0) [out appendFormat:@"resId=\"%@\" ", quote_value(resId)];
    [out appendFormat:@"role=\"%@\" ", quote_value(view_role(v))];
    if (actions.count > 0) {
      [out appendFormat:@"actions=\"%@\" ", [actions componentsJoinedByString:@","]];
    }
    [out appendString:@"; "];
  }

  for (UIView *sub in v.subviews) {
    walk_nodes(sub, win, scale, winPx, depth + 1, treeMode, includeIds, seqId, out);
  }
}

NSString *apksim_shim_tree_nodes(BOOL treeMode, BOOL includeAll, BOOL includeIds) {
  __block NSString *result = @"";
  run_tree_main_sync(^{
    NSArray<UIWindow *> *wins = apksim_shim_all_windows(!includeAll);
    NSMutableString *out = [NSMutableString string];
    int seqId = 0;
    for (UIWindow *w in wins) {
      CGFloat scale = apksim_shim_display_scale(w);
      CGRect winPx = CGRectMake(0, 0, w.bounds.size.width * scale, w.bounds.size.height * scale);
      walk_nodes(w, w, scale, winPx, 0, treeMode, includeIds, &seqId, out);
    }
    result = [out copy];
  });
  return result;
}

static BOOL view_matches_query(UIView *v, NSString *wantLower) {
  NSString *text = [extract_view_text(v) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (text.length > 0 && [text.lowercaseString isEqualToString:wantLower]) return YES;

  NSString *label = [v.accessibilityLabel stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (label.length > 0 && [label.lowercaseString isEqualToString:wantLower]) return YES;

  NSString *hint = [extract_view_hint(v) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (hint.length > 0 && [hint.lowercaseString isEqualToString:wantLower]) return YES;

  NSString *aid = [v.accessibilityIdentifier stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (aid.length > 0 && [aid.lowercaseString isEqualToString:wantLower]) return YES;

  return NO;
}

static BOOL find_centre_in_view(UIView *v, UIWindow *win, CGFloat scale, NSString *wantLower, int *cxOut, int *cyOut) {
  if (v.hidden || v.alpha <= 0.001) return NO;
  if (view_matches_query(v, wantLower)) {
    CGRect px = pixel_rect_in_window(v, win, scale);
    if (px.size.width > 0.0 && px.size.height > 0.0) {
      *cxOut = (int)llround(CGRectGetMidX(px));
      *cyOut = (int)llround(CGRectGetMidY(px));
      return YES;
    }
  }
  for (UIView *sub in v.subviews) {
    if (find_centre_in_view(sub, win, scale, wantLower, cxOut, cyOut)) return YES;
  }
  return NO;
}

NSString *apksim_shim_tree_tap_text(NSString *query) {
  NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (trimmed.length == 0) return @"not found: ";
  NSString *wantLower = trimmed.lowercaseString;

  __block BOOL found = NO;
  __block int cx = 0, cy = 0;
  run_tree_main_sync(^{
    NSArray<UIWindow *> *wins = apksim_shim_all_windows(YES);
    // Search topmost windows first so alerts/sheets win over background windows.
    for (UIWindow *w in [wins reverseObjectEnumerator]) {
      CGFloat scale = apksim_shim_display_scale(w);
      if (find_centre_in_view(w, w, scale, wantLower, &cx, &cy)) {
        found = YES;
        return;
      }
    }
  });

  if (!found) {
    return [NSString stringWithFormat:@"not found: %@", trimmed];
  }
  (void)apksim_shim_input_tap(cx, cy);
  return [NSString stringWithFormat:@"tapped %d,%d", cx, cy];
}
