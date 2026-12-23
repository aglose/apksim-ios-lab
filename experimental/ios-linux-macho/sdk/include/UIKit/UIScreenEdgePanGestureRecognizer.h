#ifndef APX_UISCREENEDGEPANGESTURERECOGNIZER_H
#define APX_UISCREENEDGEPANGESTURERECOGNIZER_H
#import <UIKit/UIPanGestureRecognizer.h>
@interface UIScreenEdgePanGestureRecognizer : UIPanGestureRecognizer
@property(readwrite, nonatomic, assign) UIRectEdge edges;
@end
#endif
