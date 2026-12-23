// SceneKit is not there. A library that names it is compiled with these declarations and linked with its symbols undefined, so that the app starts and
// what uses SceneKit is reported as a gap: the runner does the same for an app that was built with Xcode.
#ifndef APX_ABSENT_SCENEKIT_H
#define APX_ABSENT_SCENEKIT_H
#import <UIKit/UIKit.h>
typedef struct { float x, y, z; } SCNVector3;
static inline SCNVector3 SCNVector3Make(float x, float y, float z) { return (SCNVector3){x, y, z}; }
@class SCNGeometry, SCNNode;
@interface SCNMaterialProperty : NSObject
@property (nonatomic, retain) id contents;
@end
@interface SCNMaterial : NSObject
@property (nonatomic, readonly) SCNMaterialProperty *diffuse;
@property (nonatomic, getter=isDoubleSided) BOOL doubleSided;
@end
@protocol SCNBoundingVolume <NSObject>
- (BOOL)getBoundingBoxMin:(SCNVector3 *)min max:(SCNVector3 *)max;
@end
@interface SCNGeometrySource : NSObject
+ (instancetype)geometrySourceWithVertices:(const SCNVector3 *)vertices count:(NSInteger)count;
@end
typedef NS_ENUM(NSInteger, SCNGeometryPrimitiveType) { SCNGeometryPrimitiveTypeTriangles, SCNGeometryPrimitiveTypeTriangleStrip, SCNGeometryPrimitiveTypeLine };
@interface SCNGeometryElement : NSObject
+ (instancetype)geometryElementWithData:(NSData *)data primitiveType:(SCNGeometryPrimitiveType)type primitiveCount:(NSInteger)count bytesPerIndex:(NSInteger)bytes;
@end
@interface SCNGeometry : NSObject <SCNBoundingVolume>
+ (instancetype)geometryWithSources:(NSArray<SCNGeometrySource *> *)sources elements:(NSArray<SCNGeometryElement *> *)elements;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<SCNMaterial *> *materials;
@property (nonatomic, retain) SCNMaterial *firstMaterial;
- (void)insertMaterial:(SCNMaterial *)material atIndex:(NSUInteger)index;
@end
@interface SCNShape : SCNGeometry
+ (instancetype)shapeWithPath:(UIBezierPath *)path extrusionDepth:(CGFloat)depth;
@end
@interface SCNText : SCNGeometry
@property (nonatomic, copy) id string;
@property (nonatomic, retain) UIFont *font;
@property (nonatomic, copy) NSString *alignmentMode, *truncationMode;
@property (nonatomic) CGRect containerFrame;
@property (nonatomic) CGFloat flatness;
@end
@interface SCNNode : NSObject <SCNBoundingVolume>
+ (instancetype)node;
+ (instancetype)nodeWithGeometry:(SCNGeometry *)geometry;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, retain) SCNGeometry *geometry;
@property (nonatomic) SCNVector3 position;
@property (nonatomic) CGFloat opacity;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic) NSInteger renderingOrder;
@property (nonatomic, readonly) SCNNode *parentNode;
@property (nonatomic, readonly) NSArray<SCNNode *> *childNodes;
- (void)addChildNode:(SCNNode *)child;
- (void)removeFromParentNode;
- (SCNVector3)convertPosition:(SCNVector3)position fromNode:(SCNNode *)node;
@end
@interface SCNScene : NSObject
@property (nonatomic, readonly) SCNNode *rootNode;
@property (nonatomic, readonly) SCNMaterialProperty *background;
@end
@interface SCNHitTestResult : NSObject
@property (nonatomic, readonly) SCNNode *node;
@end
@interface SCNView : UIView
@property (nonatomic, retain) SCNScene *scene;
@property (nonatomic) BOOL allowsCameraControl;
- (NSArray<SCNHitTestResult *> *)hitTest:(CGPoint)point options:(NSDictionary *)options;
@end
#endif
