#ifndef APX_UIRESPONDER_H
#define APX_UIRESPONDER_H
#import <Foundation/Foundation.h>
#import <UIKit/UIEvent.h>
#import <UIKit/UIKitDefines.h>
@class UIPress, UIPressesEvent, UIInputViewController, UITextInputMode, UITextInputAssistantItem, UIKeyCommand, UIMenu;
@protocol UIMenuBuilder;

@protocol UIResponderStandardEditActions <NSObject>
@optional
- (void)cut:(id)sender;
- (void)copy:(id)sender;
- (void)paste:(id)sender;
- (void)pasteAndMatchStyle:(id)sender;
- (void)pasteAndGo:(id)sender;
- (void)pasteAndSearch:(id)sender;
- (void)select:(id)sender;
- (void)selectAll:(id)sender;
- (void)delete:(id)sender;
- (void)makeTextWritingDirectionLeftToRight:(id)sender;
- (void)makeTextWritingDirectionRightToLeft:(id)sender;
- (void)toggleBoldface:(id)sender;
- (void)toggleItalics:(id)sender;
- (void)toggleUnderline:(id)sender;
- (void)updateTextAttributesWithConversionHandler:
    (NSDictionary<NSString *, id> *(^)(NSDictionary<NSString *, id> *))conversionHandler;
- (void)find:(id)sender;
- (void)print:(id)sender;
- (void)increaseSize:(id)sender;
- (void)decreaseSize:(id)sender;
@end

@interface UIResponder : NSObject <UIResponderStandardEditActions>
@property(nonatomic, readonly) UIResponder *nextResponder;
@property(nonatomic, readonly) BOOL canBecomeFirstResponder;
- (BOOL)becomeFirstResponder;
@property(nonatomic, readonly) BOOL canResignFirstResponder;
- (BOOL)resignFirstResponder;
@property(nonatomic, readonly) BOOL isFirstResponder;
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event;
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event;
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event;
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event;
- (void)touchesEstimatedPropertiesUpdated:(NSSet<UITouch *> *)touches;
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event;
- (void)pressesChanged:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event;
- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event;
- (void)pressesCancelled:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event;
- (void)motionBegan:(UIEventSubtype)motion withEvent:(UIEvent *)event;
- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event;
- (void)motionCancelled:(UIEventSubtype)motion withEvent:(UIEvent *)event;
- (void)remoteControlReceivedWithEvent:(UIEvent *)event;
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender;
- (id)targetForAction:(SEL)action withSender:(id)sender;
- (void)buildMenuWithBuilder:(id<UIMenuBuilder>)builder;
- (void)validateCommand:(id)command;
@property(nonatomic, readonly) NSUndoManager *undoManager;
@end

@interface UIResponder (UIResponderKeyCommands)
@property(nonatomic, readonly) NSArray<UIKeyCommand *> *keyCommands;
@end

@interface UIResponder (UIResponderInputViewAdditions)
@property(nonatomic, readonly, strong) __kindof UIView *inputView;
@property(nonatomic, readonly, strong) __kindof UIView *inputAccessoryView;
@property(nonatomic, readonly, strong) UITextInputAssistantItem *inputAssistantItem;
@property(nonatomic, readonly, strong) UIInputViewController *inputViewController;
@property(nonatomic, readonly, strong) UIInputViewController *inputAccessoryViewController;
@property(nonatomic, readonly, strong) UITextInputMode *textInputMode;
@property(nonatomic, readonly, strong) NSString *textInputContextIdentifier;
+ (void)clearTextInputContextIdentifier:(NSString *)identifier;
- (void)reloadInputViews;
@end

@interface UIResponder (ActivityContinuation)
@property(nonatomic, strong) NSUserActivity *userActivity;
- (void)updateUserActivityState:(NSUserActivity *)activity;
- (void)restoreUserActivityState:(NSUserActivity *)activity;
@end

UIKIT_EXTERN NSString *const UIKeyInputUpArrow, *const UIKeyInputDownArrow, *const UIKeyInputLeftArrow,
    *const UIKeyInputRightArrow, *const UIKeyInputEscape, *const UIKeyInputPageUp, *const UIKeyInputPageDown,
    *const UIKeyInputHome, *const UIKeyInputEnd, *const UIKeyInputDelete, *const UIKeyInputF1, *const UIKeyInputF2,
    *const UIKeyInputF3, *const UIKeyInputF4, *const UIKeyInputF5, *const UIKeyInputF6, *const UIKeyInputF7,
    *const UIKeyInputF8, *const UIKeyInputF9, *const UIKeyInputF10, *const UIKeyInputF11, *const UIKeyInputF12;
#endif
