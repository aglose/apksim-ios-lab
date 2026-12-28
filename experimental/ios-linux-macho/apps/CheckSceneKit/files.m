// Scenes in files: Wavefront, Collada, and archives.
#import "Check.h"

static NSString *put(NSString *name, NSString *text) {
  NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
  [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  return path;
}
static void wavefront(void) {
  put(@"two.mtl", @"newmtl red\nKd 1 0 0\nillum 0\nnewmtl painted\nKd 1 1 1\nillum 0\nmap_Kd two.png\n");
  UIImage *i = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(8, 8)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
    [UIColor.greenColor setFill], UIRectFill(CGRectMake(0, 0, 8, 4)), [UIColor.blueColor setFill], UIRectFill(CGRectMake(0, 4, 8, 4));
  }];
  [UIImagePNGRepresentation(i) writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"two.png"] atomically:YES];
  NSString *path = put(@"two.obj", @"# two squares\nmtllib two.mtl\nv -4 -2 0\nv -1 -2 0\nv -1 2 0\nv -4 2 0\nv 1 -2 0\nv 4 -2 0\nv 4 2 0\nv 1 2 0\nvt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\nvn 0 0 1\n"
                                   @"o left\nusemtl red\nf 1//1 2//1 \\\n 3//1 4//1\no right\nusemtl painted\nf -4/1/1 -3/2/1 -2/3/1 -1/4/1\n");
  NSError *e = nil;
  SCNScene *s = [SCNScene sceneWithURL:[NSURL fileURLWithPath:path] options:nil error:&e];
  NEED(s != nil);
  SCNNode *left = [s.rootNode childNodeWithName:@"left" recursively:YES], *right = [s.rootNode childNodeWithName:@"right" recursively:YES];
  NEED(left.geometry && right.geometry);
  SAME(left.geometry.firstMaterial.name, @"red");
  CHECK(left.geometry.geometryElements[0].primitiveCount == 2 && [left.geometry geometrySourcesForSemantic:SCNGeometrySourceSemanticNormal].count == 1);
  SCNNode *eye;
  SCNScene *f = flat(&eye);
  [f.rootNode addChildNode:left], [f.rootNode addChildNode:right];
  UIImage *p = taken(f, 0);
  saved(p, @"wavefront");
  DOT(p, 50, 100, UIColor.redColor), DOT(p, 150, 80, UIColor.greenColor), DOT(p, 150, 120, UIColor.blueColor), DOT(p, 100, 100, UIColor.clearColor);
  CHECK(![SCNScene sceneWithURL:[NSURL fileURLWithPath:put(@"bad.obj", @"v 0 0 0\nf 1 2 3\n")] options:nil error:&e] && e);
  SAME(e.domain, SCNErrorDomain);
}
static NSString *const collada = @"<?xml version='1.0'?><COLLADA xmlns='http://www.collada.org/2005/11/COLLADASchema' version='1.4.1'>"
    @"<asset><contributor><author>somebody</author></contributor><created>2020-01-02T03:04:05Z</created><unit name='centimeter' meter='0.01'/><up_axis>Y_UP</up_axis></asset>"
    @"<library_effects><effect id='fx'><profile_COMMON><technique sid='c'><constant><emission><color>0 0 0 1</color></emission></constant></technique></profile_COMMON></effect>"
    @"<effect id='fy'><profile_COMMON><technique sid='c'><lambert><diffuse><color>0 1 0 1</color></diffuse></lambert></technique></profile_COMMON></effect></library_effects>"
    @"<library_materials><material id='m' name='grass'><instance_effect url='#fy'/></material></library_materials>"
    @"<library_lights><light id='l'><technique_common><ambient><color>1 1 1</color></ambient></technique_common></light></library_lights>"
    @"<library_cameras><camera id='c'><optics><technique_common><orthographic><ymag>5</ymag><znear>1</znear><zfar>100</zfar></orthographic></technique_common></optics></camera></library_cameras>"
    @"<library_geometries><geometry id='g' name='square'><mesh><source id='gp'><float_array id='gpa' count='12'>-1 -1 0 1 -1 0 1 1 0 -1 1 0</float_array><technique_common><accessor source='#gpa' count='4' stride='3'>"
    @"<param name='X' type='float'/><param name='Y' type='float'/><param name='Z' type='float'/></accessor></technique_common></source><vertices id='gv'><input semantic='POSITION' source='#gp'/></vertices>"
    @"<polylist count='1' material='s'><input semantic='VERTEX' source='#gv' offset='0'/><vcount>4</vcount><p>0 1 2 3</p></polylist></mesh></geometry></library_geometries>"
    @"<library_animations><animation id='slide'><source id='ai'><float_array id='aia' count='2'>0 2</float_array><technique_common><accessor source='#aia' count='2' stride='1'><param name='TIME' type='float'/></accessor></technique_common></source>"
    @"<source id='ao'><float_array id='aoa' count='2'>-2 2</float_array><technique_common><accessor source='#aoa' count='2' stride='1'><param name='X' type='float'/></accessor></technique_common></source>"
    @"<source id='ah'><Name_array id='aha' count='2'>LINEAR LINEAR</Name_array><technique_common><accessor source='#aha' count='2' stride='1'><param name='INTERPOLATION' type='name'/></accessor></technique_common></source>"
    @"<sampler id='as'><input semantic='INPUT' source='#ai'/><input semantic='OUTPUT' source='#ao'/><input semantic='INTERPOLATION' source='#ah'/></sampler><channel source='#as' target='n/move.X'/></animation></library_animations>"
    @"<library_visual_scenes><visual_scene id='v'><node id='eye'><translate>0 0 10</translate><instance_camera url='#c'/></node><node id='sky'><instance_light url='#l'/></node>"
    @"<node id='n' name='mover'><translate sid='move'>-2 3 0</translate><rotate sid='r'>0 0 1 90</rotate><instance_geometry url='#g'><bind_material><technique_common><instance_material symbol='s' target='#m'/></technique_common></bind_material></instance_geometry>"
    @"<node id='kid'><matrix>1 0 0 0 0 1 0 5 0 0 1 0 0 0 0 1</matrix></node></node></visual_scene></library_visual_scenes><scene><instance_visual_scene url='#v'/></scene></COLLADA>";
static void exchange(void) {
  SCNSceneSource *source = [SCNSceneSource sceneSourceWithData:[collada dataUsingEncoding:NSUTF8StringEncoding] options:nil];
  NEED(source != nil);
  SAME([source propertyForKey:SCNSceneSourceAssetAuthorKey], @"somebody");
  NEAR([[source propertyForKey:SCNSceneSourceAssetUnitKey][SCNSceneSourceAssetUnitMeterKey] doubleValue], .01, 1e-6);
  SAME([source identifiersOfEntriesWithClass:SCNGeometry.class], @[@"g"]);
  CHECK(((CAAnimation *)[source entryWithIdentifier:@"slide" withClass:CAAnimation.class]).duration == 2);
  NSError *e = nil;
  SCNScene *s = [source sceneWithOptions:nil error:&e];
  NEED(s != nil);
  SCNNode *n = [s.rootNode childNodeWithName:@"mover" recursively:YES];
  NEED(n.geometry != nil);
  SAME(n.geometry.firstMaterial.name, @"grass"), SAME(n.geometry.firstMaterial.lightingModelName, SCNLightingModelLambert);
  AT(n.childNodes[0].worldPosition, -7, 3, 0, 1e-4);
  CHECK(n.animationKeys.count == 1);
  SCNRenderer *r = [SCNRenderer rendererWithDevice:nil options:nil];
  r.scene = s;
  [r updateAtTime:1], [r updateAtTime:1.01];
  UIImage *p = [r snapshotAtTime:1.02 withSize:CGSizeMake(200, 200) antialiasingMode:SCNAntialiasingModeNone];
  saved(p, @"collada");
  DOT(p, 60, 40, UIColor.greenColor), DOT(p, 100, 40, UIColor.clearColor);
  for (int i = 0; i <= 60; i++) [r updateAtTime:1.02 + i / 60.];
  NEAR(n.presentationNode.position.x, 0, .1);
  s = [source sceneWithOptions:@{SCNSceneSourceAnimationImportPolicyKey : SCNSceneSourceAnimationImportPolicyDoNotPlay, SCNSceneSourceConvertUnitsToMetersKey : @1} error:&e];
  n = [s.rootNode childNodeWithName:@"mover" recursively:YES];
  CHECK(n && n.animationKeys.count == 0);
  AT(n.worldPosition, -.02, .03, 0, 1e-5);
  CHECK(![[SCNSceneSource sceneSourceWithData:[@"<COLLADA><library_" dataUsingEncoding:NSUTF8StringEncoding] options:nil] sceneWithOptions:nil error:&e] && [e.domain isEqual:SCNErrorDomain]);
  CHECK(![[SCNSceneSource sceneSourceWithData:[@"PK\x03\x04 a usdz file" dataUsingEncoding:NSUTF8StringEncoding] options:nil] sceneWithOptions:nil error:&e] && e);
}
static void archives(void) {
  SCNNode *eye;
  SCNScene *s = flat(&eye);
  SCNNode *n = lit([SCNBox boxWithWidth:2 height:2 length:2 chamferRadius:0], UIColor.redColor);
  n.name = @"box", n.position = SCNVector3Make(1, 0, 0), n.geometry.firstMaterial.lightingModelName = SCNLightingModelConstant;
  n.physicsBody = [SCNPhysicsBody dynamicBody], n.physicsBody.mass = 3, n.physicsBody.velocity = SCNVector3Make(0, 1, 0);
  [s.rootNode addChildNode:n];
  SCNNode *own = plain([SCNGeometry geometryWithSources:@[[SCNGeometrySource geometrySourceWithVertices:(SCNVector3[]){{-4, 0, 0}, {-2, 0, 0}, {-2, 2, 0}} count:3]]
                                              elements:@[[SCNGeometryElement geometryElementWithData:[NSData dataWithBytes:(uint8_t[]){0, 1, 2} length:3] primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:1 bytesPerIndex:1]]], UIColor.greenColor);
  [s.rootNode addChildNode:own];
  s.physicsWorld.gravity = SCNVector3Make(0, -1, 0);
  NSURL *u = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"kept.scn"]];
  __block float progress = 0;
  CHECK([s writeToURL:u options:nil delegate:nil progressHandler:^(float p, NSError *e, BOOL *stop) { progress = p; if (e) NSLog(@"%@", e); }]);
  NEAR(progress, 1, 0);
  NSError *e = nil;
  SCNScene *t = [SCNScene sceneWithURL:u options:nil error:&e];
  if (!t) NSLog(@"%@", e);
  NEED(t != nil);
  SCNNode *m = [t.rootNode childNodeWithName:@"box" recursively:YES];
  AT(m.position, 1, 0, 0, 0), AT(t.physicsWorld.gravity, 0, -1, 0, 0), AT(m.physicsBody.velocity, 0, 1, 0, 1e-6);
  CHECK([m.geometry isKindOfClass:SCNBox.class] && m.physicsBody.mass == 3);
  UIImage *p = taken(t, 0);
  DOT(p, 120, 100, UIColor.redColor), DOT(p, 50, 95, UIColor.greenColor), DOT(p, 90, 60, UIColor.clearColor);
}
void files(void) { wavefront(), exchange(), archives(); }
