#ifndef APX_NSUNDOMANAGER_H
#define APX_NSUNDOMANAGER_H
#include <Foundation/NSNotification.h>
#include <Foundation/NSRunLoop.h>
NS_ASSUME_NONNULL_BEGIN
@interface NSUndoManager : NSObject
- (void)beginUndoGrouping;
- (void)endUndoGrouping;
@property(readonly) NSInteger groupingLevel;
- (void)disableUndoRegistration;
- (void)enableUndoRegistration;
@property(readonly, getter=isUndoRegistrationEnabled) BOOL undoRegistrationEnabled;
@property BOOL groupsByEvent;
@property NSUInteger levelsOfUndo;
@property(copy) NSArray<NSRunLoopMode> *runLoopModes;
- (void)undo;
- (void)redo;
- (void)undoNestedGroup;
@property(readonly) BOOL canUndo;
@property(readonly) BOOL canRedo;
@property(readonly, getter=isUndoing) BOOL undoing;
@property(readonly, getter=isRedoing) BOOL redoing;
- (void)removeAllActions;
- (void)removeAllActionsWithTarget:(id)target;
- (void)registerUndoWithTarget:(id)target selector:(SEL)selector object:(nullable id)anObject;
- (id)prepareWithInvocationTarget:(id)target;
- (void)registerUndoWithTarget:(id)target handler:(void (^)(id target))undoHandler;
@property(readonly, copy) NSString *undoActionName;
@property(readonly, copy) NSString *redoActionName;
- (void)setActionName:(NSString *)actionName;
@end
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerCheckpointNotification, NSUndoManagerWillUndoChangeNotification,
    NSUndoManagerWillRedoChangeNotification, NSUndoManagerDidUndoChangeNotification,
    NSUndoManagerDidRedoChangeNotification, NSUndoManagerDidOpenUndoGroupNotification,
    NSUndoManagerWillCloseUndoGroupNotification, NSUndoManagerDidCloseUndoGroupNotification;
NS_ASSUME_NONNULL_END
#endif
