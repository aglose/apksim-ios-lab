// What a child presents in its own context (definesPresentationContext) lies beside the child's view in the container's,
// or in its place. When the container moves the child or takes it away, all of that goes along: it is gathered in one
// view for as long.
#import "VC_Private.h"

__attribute__((objc_runtime_name("UIViewControllerWrapperView"))) @interface ApxWrapperView : UIView
@end
@implementation ApxWrapperView
@end

UIPresentationController *apx_vc_in_context(UIViewController *vc) {
  UIPresentationController *pc = vc && vc->_presented ? vc->_presented->_presentationController : nil;
  return pc && pc->_inContext && pc->_container ? pc : nil;
}
BOOL apx_vc_is_covered(UIViewController *vc) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  return pc && pc->_keepsView && !vc->_transition;  // until that is over both are there
}
ApxAppearance apx_vc_seen(UIViewController *vc) {
  while (apx_vc_is_covered(vc)) vc = vc->_presented;
  return vc->_appearance;
}
// It is found by what is in it: the presentation may end, or begin, while it is there.
static UIView *wrapper_of(UIViewController *vc) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  UIView *up = vc->_view.superview, *other = pc ? pc->_container.superview : nil;
  return [up isKindOfClass:[ApxWrapperView class]]      ? up
         : [other isKindOfClass:[ApxWrapperView class]] ? other
                                                        : nil;
}

UIView *apx_vc_gather(UIViewController *vc) {
  if (!vc) return nil;
  UIPresentationController *pc = apx_vc_in_context(vc);
  UIView *wrapper = wrapper_of(vc), *view = vc->_view;
  if (!pc) return wrapper ?: view;
  UIView *box = pc->_container;
  if (!wrapper) {
    wrapper = [[ApxWrapperView alloc] initWithFrame:box.frame];
    wrapper.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [box.superview insertSubview:wrapper aboveSubview:box];
  }
  pc->_wrapper = wrapper;
  // An animator may have put the child's view elsewhere, also one that is not to be seen now.
  if (apx_vc_is_covered(vc)) [view removeFromSuperview];
  else if (view.superview != wrapper) [wrapper insertSubview:view atIndex:0];
  if (box.superview != wrapper) [wrapper addSubview:box];
  apx_vc_place(vc, wrapper.frame);
  return wrapper;
}

void apx_vc_place(UIViewController *vc, CGRect frame) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  UIView *wrapper = wrapper_of(vc), *view = vc->_view;
  if (wrapper) {
    if (!CGRectEqualToRect(wrapper.frame, frame)) wrapper.frame = frame;
    frame = wrapper.bounds;
  }
  if (!CGRectEqualToRect(view.frame, frame)) view.frame = frame;
  if (!pc) return;
  UIView *box = pc->_container, *room = box.superview;
  if (!CGRectEqualToRect(box.frame, frame)) box.frame = frame;
  if (!pc->_keepsView) return;
  pc->_place = room;
  pc->_placeIndex = (NSInteger)[room.subviews indexOfObjectIdenticalTo:box];
  pc->_placeFrame = frame;
  pc->_placeSize = room.bounds.size;
}

void apx_vc_show(UIViewController *vc, UIView *room, CGRect frame) {
  [vc loadViewIfNeeded];
  UIPresentationController *pc = apx_vc_in_context(vc);
  if ((!apx_vc_is_covered(vc) && vc->_view.superview != room) || (pc && pc->_container.superview != room)) {
    UIView *all = apx_vc_gather(vc);
    if (all.superview != room) {
      apx_vc_place(vc, frame);
      [room addSubview:all];
    }
    if (all != vc->_view) {
      for (UIView *v in [all.subviews copy]) [room insertSubview:v belowSubview:all];
      [all removeFromSuperview];
    }
  }
  apx_vc_place(vc, frame);
}

void apx_vc_take_out(UIViewController *vc, UIView *room, BOOL leaves) {
  if (leaves && !vc->_removed) apx_vc_context_ends(vc);
  UIPresentationController *pc = apx_vc_in_context(vc);
  if ([vc->_view isDescendantOfView:room] || (pc && [pc->_container isDescendantOfView:room]))
    [apx_vc_gather(vc) removeFromSuperview];
}

// ---- A child that leaves its parent ----

void apx_vc_context_ends(UIViewController *vc) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  if (!pc) return;
  UIView *box = pc->_container, *wrapper = wrapper_of(vc);
  if (apx_vc_is_covered(vc)) [vc->_view removeFromSuperview];
  apx_vc_loses_place(vc);
  // It is dismissed before its views go: what it hears of that is that it is being dismissed.
  apx_dismiss(vc, NO, nil);
  [box removeFromSuperview];
  if (!wrapper.subviews.count) [wrapper removeFromSuperview];
}

void apx_vc_context_leaves(UIViewController *vc) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  if (!pc) return;
  if (!vc->_presented->_beingDismissed) apx_vc_finish_presentations(vc);
  if (apx_vc_in_context(vc) != pc) return;
  UIView *box = pc->_container, *wrapper = wrapper_of(vc);
  // If the child's view lies there still, either it goes when that does, or both stay.
  if (wrapper || vc->_presented->_beingDismissed || vc->_view.superview != box.superview)
    [wrapper ?: box removeFromSuperview];
  apx_vc_loses_place(vc);
}

// The containers of UIKit see to both views themselves. With one of the app's own, which knows only the child's, what
// that presents has to go after it. One that had no parent when it began to present is not a child.
static BOOL follows(UIViewController *vc) {
  UIPresentationController *pc = apx_vc_in_context(vc);
  return pc && !pc->_presentingVC && !vc->_transition && !vc->_presented->_beingDismissed &&
         ![vc->_parent _apxPlacesChildren] && vc->_view.superview != pc->_container.superview;
}
// In the next turn: the app gives the view its frame, or constraints, right after it has put it there.
void apx_vc_context_follows(UIViewController *vc) {
  if (!apx_vc_in_context(vc)) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!vc->_view.window || !follows(vc)) return;
    [vc->_view.window layoutIfNeeded];
    if (vc->_view.window && follows(vc)) apx_vc_present_beside(vc);
  });
}
void apx_vc_view_moved(UIViewController *vc) {
  if (!follows(vc)) return;
  UIPresentationController *pc = apx_vc_in_context(vc);
  if (vc->_view.window) apx_vc_context_follows(vc);
  else if (!pc->_keepsView) [pc->_container removeFromSuperview];
}
