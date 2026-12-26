// Handwriting, text interactions, placeholders and the spelling checker. Nobody writes with a pencil here, so the first two only
// say so; there is no dictionary of words, so the checker finds every text right and says once that it did not look.
#import <UIKit/UIKit.h>
#include "apx.h"

@implementation UIScribbleInteraction
@synthesize view = _view;
+ (BOOL)isPencilInputExpected { return NO; }
- (instancetype)initWithDelegate:(id<UIScribbleInteractionDelegate>)delegate { if ((self = [super init])) _delegate = delegate; return self; }
- (void)willMoveToView:(UIView *)view {}
- (void)didMoveToView:(UIView *)view { _view = view; }
@end
@implementation UIIndirectScribbleInteraction
@synthesize view = _view;
- (instancetype)initWithDelegate:(id<UIIndirectScribbleInteractionDelegate>)delegate { if ((self = [super init])) _delegate = delegate; return self; }
- (void)willMoveToView:(UIView *)view {}
- (void)didMoveToView:(UIView *)view { _view = view; }
@end

// Selecting, the caret and range gestures for a custom UITextInput view.
@implementation UITextInteraction {
  UITapGestureRecognizer *_tap;
  UITapGestureRecognizer *_doubleTap;
  UIPanGestureRecognizer *_pan;
  UITextPosition *_panAnchor;
  BOOL _panActive;
}
@synthesize view = _view;
+ (instancetype)textInteractionForMode:(UITextInteractionMode)mode { UITextInteraction *i = [self new]; i->_textInteractionMode = mode; return i; }
- (NSArray<UIGestureRecognizer *> *)gesturesForFailureRequirements {
  NSMutableArray *all = [NSMutableArray array];
  if (_tap) [all addObject:_tap];
  if (_doubleTap) [all addObject:_doubleTap];
  if (_pan) [all addObject:_pan];
  return all;
}
- (id<UITextInput>)_apxTarget {
  if (_textInput) return _textInput;
  if ([_view conformsToProtocol:@protocol(UITextInput)]) return (id<UITextInput>)_view;
  return nil;
}
- (BOOL)_apxShouldBeginAt:(CGPoint)pt {
  id<UITextInteractionDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(interactionShouldBegin:atPoint:)]) return [d interactionShouldBegin:self atPoint:pt];
  return YES;
}
- (void)_apxSetRange:(UITextRange *)range on:(id<UITextInput>)ti {
  if (!range) return;
  id<UITextInputDelegate> idel = [ti respondsToSelector:@selector(inputDelegate)] ? ti.inputDelegate : nil;
  [idel selectionWillChange:ti];
  ti.selectedTextRange = range;
  [idel selectionDidChange:ti];
}
- (UIView *)_apxCoordViewFor:(id<UITextInput>)ti {
  if ([ti respondsToSelector:@selector(textInputView)]) {
    UIView *tv = ti.textInputView;
    if (tv) return tv;
  }
  return _view;
}
- (void)_apxTap:(UITapGestureRecognizer *)g {
  if (g.state != UIGestureRecognizerStateEnded) return;
  id<UITextInput> ti = [self _apxTarget];
  if (!ti || !_view) return;
  CGPoint pt = [g locationInView:_view];
  if (![self _apxShouldBeginAt:pt]) return;
  id<UITextInteractionDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(interactionWillBegin:)]) [d interactionWillBegin:self];
  if (_textInteractionMode == UITextInteractionModeEditable) {
    UIResponder *r = [ti isKindOfClass:UIResponder.class] ? (UIResponder *)ti : _view;
    if (r.canBecomeFirstResponder && !r.isFirstResponder) [r becomeFirstResponder];
  }
  UITextPosition *p = [ti closestPositionToPoint:[g locationInView:[self _apxCoordViewFor:ti]]];
  if (p) [self _apxSetRange:[ti textRangeFromPosition:p toPosition:p] on:ti];
  if ([d respondsToSelector:@selector(interactionDidEnd:)]) [d interactionDidEnd:self];
}
- (void)_apxDoubleTap:(UITapGestureRecognizer *)g {
  if (g.state != UIGestureRecognizerStateEnded) return;
  id<UITextInput> ti = [self _apxTarget];
  if (!ti || !_view) return;
  CGPoint pt = [g locationInView:_view];
  if (![self _apxShouldBeginAt:pt]) return;
  id<UITextInteractionDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(interactionWillBegin:)]) [d interactionWillBegin:self];
  UITextPosition *p = [ti closestPositionToPoint:[g locationInView:[self _apxCoordViewFor:ti]]];
  UITextRange *r = nil;
  if (p && [ti respondsToSelector:@selector(tokenizer)] && ti.tokenizer) {
    r = [ti.tokenizer rangeEnclosingPosition:p withGranularity:UITextGranularityWord inDirection:UITextStorageDirectionForward];
    if (!r) r = [ti.tokenizer rangeEnclosingPosition:p withGranularity:UITextGranularityWord inDirection:UITextStorageDirectionBackward];
  }
  if (!r && p) r = [ti textRangeFromPosition:p toPosition:p];
  [self _apxSetRange:r on:ti];
  if ([d respondsToSelector:@selector(interactionDidEnd:)]) [d interactionDidEnd:self];
}
- (UITextRange *)_apxRangeFrom:(UITextPosition *)a to:(UITextPosition *)b on:(id<UITextInput>)ti {
  if (!a || !b) return nil;
  if ([ti comparePosition:a toPosition:b] == NSOrderedDescending) { UITextPosition *t = a; a = b; b = t; }
  return [ti textRangeFromPosition:a toPosition:b];
}
- (void)_apxPan:(UIPanGestureRecognizer *)g {
  id<UITextInput> ti = [self _apxTarget];
  if (!ti || !_view) return;
  UIView *cv = [self _apxCoordViewFor:ti];
  CGPoint viewPt = [g locationInView:_view];
  CGPoint pt = [g locationInView:cv];
  id<UITextInteractionDelegate> d = _delegate;
  if (g.state == UIGestureRecognizerStateBegan) {
    CGPoint viewTr = [g translationInView:_view];
    CGPoint viewStart = CGPointMake(viewPt.x - viewTr.x, viewPt.y - viewTr.y);
    if (![self _apxShouldBeginAt:viewStart]) { _panActive = NO; return; }
    CGPoint tr = [g translationInView:cv];
    CGPoint start = CGPointMake(pt.x - tr.x, pt.y - tr.y);
    _panActive = YES;
    if ([d respondsToSelector:@selector(interactionWillBegin:)]) [d interactionWillBegin:self];
    _panAnchor = [ti closestPositionToPoint:start];
    if (_panAnchor) [self _apxSetRange:[self _apxRangeFrom:_panAnchor to:[ti closestPositionToPoint:pt] ?: _panAnchor on:ti] on:ti];
  } else if (g.state == UIGestureRecognizerStateChanged) {
    if (!_panActive || !_panAnchor) return;
    UITextPosition *cur = [ti closestPositionToPoint:pt];
    if (cur) [self _apxSetRange:[self _apxRangeFrom:_panAnchor to:cur on:ti] on:ti];
  } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
    if (_panActive) {
      if (g.state == UIGestureRecognizerStateEnded && _panAnchor) {
        UITextPosition *cur = [ti closestPositionToPoint:pt];
        if (cur) [self _apxSetRange:[self _apxRangeFrom:_panAnchor to:cur on:ti] on:ti];
      }
      _panActive = NO;
      _panAnchor = nil;
      if ([d respondsToSelector:@selector(interactionDidEnd:)]) [d interactionDidEnd:self];
    }
  }
}
- (void)willMoveToView:(UIView *)view {
  if (_view && _view != view) {
    if (_tap) [_view removeGestureRecognizer:_tap];
    if (_doubleTap) [_view removeGestureRecognizer:_doubleTap];
    if (_pan) [_view removeGestureRecognizer:_pan];
  }
}
- (void)didMoveToView:(UIView *)view {
  _view = view;
  if (!view) return;
  if (!_tap) {
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_apxTap:)];
    _tap.numberOfTapsRequired = 1;
    _tap.cancelsTouchesInView = NO;
  }
  if (!_doubleTap) {
    _doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_apxDoubleTap:)];
    _doubleTap.numberOfTapsRequired = 2;
    _doubleTap.cancelsTouchesInView = NO;
  }
  if (!_pan) {
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(_apxPan:)];
    _pan.cancelsTouchesInView = NO;
  }
  [view addGestureRecognizer:_tap];
  [view addGestureRecognizer:_doubleTap];
  [view addGestureRecognizer:_pan];
}
@end

@implementation UITextPlaceholder
- (NSArray<UITextSelectionRect *> *)rects { return @[]; }
@end

@implementation UITextChecker {
  NSMutableOrderedSet<NSString *> *_ignored;
}
static NSString *const LEARNED = @"ApxLearnedWords";
+ (NSArray<NSString *> *)availableLanguages { return @[]; }
+ (NSArray<NSString *> *)_apxLearned { return [NSUserDefaults.standardUserDefaults stringArrayForKey:LEARNED] ?: @[]; }
+ (void)learnWord:(NSString *)word { if (![self hasLearnedWord:word]) [NSUserDefaults.standardUserDefaults setObject:[self._apxLearned arrayByAddingObject:word] forKey:LEARNED]; }
+ (BOOL)hasLearnedWord:(NSString *)word { return [self._apxLearned containsObject:word]; }
+ (void)unlearnWord:(NSString *)word {
  NSMutableArray *all = [self._apxLearned mutableCopy];
  [all removeObject:word];
  [NSUserDefaults.standardUserDefaults setObject:all forKey:LEARNED];
}
- (NSRange)rangeOfMisspelledWordInString:(NSString *)s range:(NSRange)range startingAt:(NSInteger)start wrap:(BOOL)wrap language:(NSString *)language {
  apx_gap("UITextChecker: there is no dictionary, so no word is found wrong");
  return NSMakeRange(NSNotFound, 0);
}
- (NSArray<NSString *> *)guessesForWordRange:(NSRange)range inString:(NSString *)s language:(NSString *)language { return nil; }
- (NSArray<NSString *> *)completionsForPartialWordRange:(NSRange)range inString:(NSString *)s language:(NSString *)language { return nil; }
- (void)ignoreWord:(NSString *)word { if (!_ignored) _ignored = [NSMutableOrderedSet new]; [_ignored addObject:word]; }
- (NSArray<NSString *> *)ignoredWords { return _ignored.array; }
- (void)setIgnoredWords:(NSArray<NSString *> *)words { _ignored = words ? [NSMutableOrderedSet orderedSetWithArray:words] : nil; }
@end
