#import <GameplayKit/GameplayKit.h>
#include "apx.h"
@interface GKObstacle ()
// The way out of it for a round thing at p: how far its edge is, less than nothing inside; `away` points out of it.
- (double)_apxGapFrom:(vector_float2)p away:(vector_float2 *)away;
@end
@interface GKGraph () {
 @package
  NSMutableOrderedSet<GKGraphNode *> *_all;
}
- (void)_apxConnect:(GKGraphNode *)a to:(GKGraphNode *)b both:(BOOL)both;
@end
@interface GKRandomSource ()
- (uint32_t)_apxNext;  // 32 bits; a subclass says how
@end
