// Shared by QuartzCore's files and UIKit/core: the layer's storage, the commit cycle and the animation clock.
#ifndef QUARTZCORE_PRIVATE_H
#define QUARTZCORE_PRIVATE_H
#import <QuartzCore/QuartzCore.h>
#include "../CoreGraphics/CGPrivate.h"
#include "apx.h"

@class ApxAnimRecord, ApxTransaction, ApxClock;

// Plain values of a layer: copied in one assignment to its presentation copy.
typedef struct {
  CGRect bounds;
  CGPoint position, anchorPoint;
  CGFloat zPosition, anchorPointZ;
  CATransform3D transform, sublayerTransform;
  CGRect contentsRect, contentsCenter;
  CGFloat contentsScale, rasterizationScale;
  CGFloat cornerRadius, borderWidth, shadowRadius;
  CGSize shadowOffset;
  float opacity, shadowOpacity, minificationFilterBias;
  CACornerMask maskedCorners;
  CAEdgeAntialiasingMask edgeAntialiasingMask;
  // CAMediaTiming
  CFTimeInterval beginTime, duration, timeOffset, repeatDuration;
  float speed, repeatCount;
  unsigned hidden : 1, doubleSided : 1, geometryFlipped : 1, masksToBounds : 1, opaque : 1, needsDisplayOnBoundsChange : 1,
      drawsAsynchronously : 1, allowsEdgeAntialiasing : 1, allowsGroupOpacity : 1, shouldRasterize : 1, autoreverses : 1,
      hasTransform : 1, hasSublayerTransform : 1;
} ApxLayerValues;

@interface CALayer () {
 @package
  ApxLayerValues _v;
  NSMutableArray<CALayer *> *_sublayers;
  __unsafe_unretained CALayer *_superlayer;  // the parent clears it when it goes away
  __weak id<CALayerDelegate> _delegate;
  id _contents;
  CGColorRef _backgroundColor, _borderColor, _shadowColor;
  CGPathRef _shadowPath;
  CALayer *_mask;
  NSString *_contentsGravity, *_name, *_minificationFilter, *_magnificationFilter, *_cornerCurve, *_contentsFormat, *_fillMode;
  NSDictionary *_actions, *_style;
  NSArray *_filters, *_backgroundFilters;
  id _compositingFilter;
  NSMutableDictionary *_extra;  // keys CALayer has no property for, and @dynamic properties of subclasses
  NSMutableArray<ApxAnimRecord *> *_anims;
  __unsafe_unretained CALayer *_model;  // set on presentation copies only
  cairo_surface_t *_backing;       // what display drew; _contents wins
  cairo_surface_t *_shadowCache;   // A8, device pixels
  double _shadowKey[8];
  CGPoint _shadowOrigin;
  unsigned _needsLayout : 1, _subNeedsLayout : 1, _needsDisplay : 1, _subNeedsDisplay : 1, _inLayout : 1, _committed : 1,
      _isMask : 1, _isRoot : 1, _delegateIsView : 1, _delegateHasActions : 1, _ownActions : 1;
}
// Draws what a subclass shows in place of (or over) contents, in the layer's own coordinates.
- (void)_apxDrawContentInCairo:(cairo_t *)cr alpha:(double)alpha;
// YES when _apxDrawContentInCairo: draws something, so group opacity is needed with a background or a border.
- (BOOL)_apxHasOwnContent;
@end

@interface CAAnimation () {
 @package
  CFTimeInterval _beginTime, _duration, _timeOffset, _repeatDuration;
  float _speed, _repeatCount;
  BOOL _autoreverses, _removedOnCompletion;
  NSString *_fillMode;
  CAMediaTimingFunction *_timingFunction;
  id<CAAnimationDelegate> _delegate;
  CAFrameRateRange _frameRange;
  NSMutableDictionary *_extra;
  // UIKit's: called when the animation ends, before the delegate. Not archived.
  void (^_apxDone)(BOOL finished);
  ApxClock *_apxClock;      // a UIViewPropertyAnimator drives the time
  BOOL _apxTouchThrough;    // UIViewAnimationOptionAllowUserInteraction
  // One piece of a UIView keyframe animation: the whole's curve bends the time first.
  CAMediaTimingFunction *_apxWarp;
  CFTimeInterval _apxWarpDuration, _apxPieceStart;
  NSUInteger _apxPhases;    // the piece repeats with its whole
}
@end

// Time of the animations of one UIViewPropertyAnimator.
@interface ApxClock : NSObject {
 @package
  double _time;     // position at _since, in seconds of the animation
  double _since;    // apx_now() when it was last set
  double _rate;     // 0 paused, 1 forwards, -1 backwards
  double _length;
  BOOL _done;
}
- (double)now;
@end

@interface ApxAnimRecord : NSObject {
 @package
  CAAnimation *_anim;
  NSString *_key;
  double _start;       // the layer's time at which it starts; negative until the first commit
  double _length;      // of the whole, repeats included; HUGE_VAL when endless
  double _scale;       // animscale when it was added
  BOOL _started, _over;
  NSArray<ApxTransaction *> *_transactions;
  id _fromContents;    // CATransition: the old picture, a CGImage
}
@end

@interface CATransition () {
 @package
  id _apxFrom;       // CGImage taken before the change (UIView transitions), else taken when added
  int _apxFlip;      // 0, or 1..4: flip from left, right, top, bottom
}
@end

@interface CAMediaTimingFunction ()
- (double)_apxSolve:(double)x;
@end
@interface CASpringAnimation ()
- (double)_apxValueAt:(double)t;
@end

// ---- The commit cycle (CACommit.m) ----
// Something changed: a commit (layout, display, start of animations) runs at the end of this turn of the main loop.
void ApxCASetDirty(void);
// The picture changed without needing a commit (an animation frame).
void ApxCANeedsRender(void);
int ApxCANeedsRenderFlag(void);
void ApxCACommit(void);
// Finite animations are running or about to.
int ApxCABusy(void);
// Root layers, bottom to top, whose trees are laid out and drawn; the hook prepares UIKit's layout before each pass.
extern NSArray<CALayer *> *(*ApxCARoots)(void);
extern void (*ApxCAPrepareLayout)(CALayer *root);
extern void (*ApxCADidCommit)(void);
// Draws the roots into a cairo context scaled to device pixels.
void ApxCARenderRoots(cairo_t *cr, double scale);
// Draws one layer's tree in its own coordinates (bounds origin at bounds.origin).
void ApxCARenderLayer(CALayer *layer, cairo_t *cr, double scale, BOOL presentation);
// A picture of the layer's bounds as it was last shown, +1.
CGImageRef ApxCASnapshot(CALayer *layer, CGRect rect, double scale, BOOL presentation) CF_RETURNS_RETAINED;
void ApxCALayoutTree(CALayer *layer);
void ApxCADisplayTree(CALayer *layer);
void ApxCAFrameNow(void);  // steps display links and animations to apx_now()

// ---- Animations (CALayer+Animations.m) ----
extern double ApxAnimScale;  // 0 = instantly
extern CFMutableSetRef ApxAnimatedLayers;
double ApxLayerTime(CALayer *layer, double t);  // from CACurrentMediaTime to the layer's time
void ApxLayerStartAnimations(CALayer *layer, double now);
BOOL ApxLayerStepAnimations(CALayer *layer, double now);  // ends what is over; YES when some still run
CALayer *ApxLayerForRender(CALayer *layer, double now);
void ApxLayerRemoveRecord(CALayer *layer, ApxAnimRecord *r, BOOL finished);
void ApxLayerAnimationsLeaveTree(CALayer *layer);
id ApxInterpolate(id from, id to, double p);
id ApxValueAdd(id a, id b);
id ApxValueSubtract(id a, id b);
CFTimeInterval ApxSpringSettling(double mass, double stiffness, double damping, double velocity);

// ---- Transactions (CATransaction.m) ----
@interface ApxTransaction : NSObject {
 @package
  NSMutableDictionary *_values;
  int _animations;
  BOOL _committed, _implicit;
}
@end
NSArray<ApxTransaction *> *ApxTransactionsOpen(void);  // those with a completion block to tell about an animation
void ApxTransactionAnimationEnded(NSArray<ApxTransaction *> *list);
void ApxTransactionFlushImplicit(void);

// ---- Layer internals (CALayer.m) ----
BOOL ApxLayerHasDrawing(CALayer *layer);
CGAffineTransform ApxLayerToParent(CALayer *l);  // includes position, anchor, transform and the parent's sublayerTransform
NSArray<CALayer *> *ApxLayerSorted(CALayer *layer);
void ApxLayersCommitted(void);
CALayer *ApxLayerRoot(CALayer *layer);
// Around a change of a property: the first finds the action, which starts from the old value, the second runs it.
id<CAAction> ApxLayerWillChange(CALayer *layer, NSString *key);
void ApxLayerDidChange(CALayer *layer, NSString *key, id<CAAction> action);

// ---- KVC (CALayer+KVC.m) ----
id ApxLayerValue(CALayer *layer, NSString *keyPath);  // fast path of -valueForKeyPath:
void ApxLayerSetPresentationValue(CALayer *layer, NSString *keyPath, id value);

// ---- Implemented by UIKit/core (UIView.m) ----
@protocol ApxLayerView
- (BOOL)_apxDrawsLayer;  // drawRect: or a layer delegate drawing method is implemented by the class
@end
extern BOOL ApxViewAnimationActive;  // inside an animation block
void ApxViewLayerGeometryChanged(id view, CGRect oldBounds, BOOL boundsChanged);
#endif
