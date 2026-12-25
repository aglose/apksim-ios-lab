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

// Selecting, the caret and the loupe of a view that takes text by itself. Typing does not need it; the gestures are a gap.
@implementation UITextInteraction
@synthesize view = _view;
+ (instancetype)textInteractionForMode:(UITextInteractionMode)mode { UITextInteraction *i = [self new]; i->_textInteractionMode = mode; return i; }
- (NSArray<UIGestureRecognizer *> *)gesturesForFailureRequirements { return @[]; }
- (void)willMoveToView:(UIView *)view {}
- (void)didMoveToView:(UIView *)view {
  _view = view;
  if (view) apx_gap("UITextInteraction: selecting text by touch in a view of the app's own");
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
