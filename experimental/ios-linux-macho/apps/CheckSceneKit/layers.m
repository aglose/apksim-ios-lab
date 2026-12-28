// Scenes of OpenUSD: as texts, as a binary layer, and in packages.
#import "Check.h"

static NSString *put(NSString *name, NSString *text) {
  NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
  [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL];
  [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  return path;
}
static SCNScene *loaded(NSString *text) {
  NSError *e = nil;
  SCNScene *s = [SCNScene sceneWithURL:[NSURL fileURLWithPath:put(@"scene.usda", [@"#usda 1.0\n" stringByAppendingString:text])] options:nil error:&e];
  if (!s) NSLog(@"%@", e);
  return s;
}
static SCNNode *named(SCNScene *s, NSString *name) { return [s.rootNode childNodeWithName:name recursively:YES]; }
static UIImage *shown(SCNScene *s, double time) {  // with the usual eye of these checks
  SCNNode *eye;
  SCNScene *f = flat(&eye);
  for (SCNNode *n in s.rootNode.childNodes) [f.rootNode addChildNode:n];
  UIImage *p = taken(f, time);
  for (SCNNode *n in f.rootNode.childNodes) if (n != eye) [s.rootNode addChildNode:n];
  return p;
}
static NSString *glowing(NSString *name, NSString *color) {  // a material that shows its color as it is
  return [NSString stringWithFormat:@"def Material \"%@\" { token outputs:surface.connect = <Surface.outputs:surface>\n def Shader \"Surface\" { uniform token info:id = \"UsdPreviewSurface\"\n"
                                    @"color3f inputs:diffuseColor = (0, 0, 0)\n color3f inputs:emissiveColor = %@\n token outputs:surface\n } }\n", name, color];
}
static NSString *square(NSString *name, NSString *more) {  // two units wide
  return [NSString stringWithFormat:@"def Mesh \"%@\" { point3f[] points = [(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0)]\n int[] faceVertexCounts = [4]\n int[] faceVertexIndices = [0, 1, 2, 3]\n %@ }\n", name, more];
}
static void places(void) {
  SCNScene *s = loaded(@"( upAxis = \"Y\"\n metersPerUnit = 0.5 /* half */ )\n"
                      @"def Xform \"Top\" ( kind = \"component\" ) {\n"
                      @"  double3 xformOp:translate = (1, 2, 3); float3 xformOp:rotateXYZ = (90, 90, 0)\n  float3 xformOp:scale:size = (2, 2, 2)\n"
                      @"  uniform token[] xformOpOrder = [\"xformOp:translate\", \"xformOp:rotateXYZ\", \"xformOp:scale:size\"]\n"
                      @"  def Xform \"Inner\" { matrix4d xformOp:transform = ( (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (0, 1, 0, 1) )\n uniform token[] xformOpOrder = [\"xformOp:transform\"] }\n"
                      @"  def Xform \"Back\" { double3 xformOp:translate:pivot = (5, 0, 0)\n quatf xformOp:orient = (0.7071068, 0, 0, 0.7071068)\n"
                      @"    uniform token[] xformOpOrder = [\"xformOp:translate:pivot\", \"xformOp:orient\", \"!invert!xformOp:translate:pivot\"] }\n"
                      @"  over \"Only\" { }\n  class Xform \"_kind\" { }\n  def Xform \"Off\" ( active = false ) { }\n"
                      @"  def Cube \"Unseen\" { token visibility = \"invisible\" }\n  def Cube \"Helper\" { uniform token purpose = \"guide\" }\n}\n");
  NEED(s != nil);
  SCNNode *top = named(s, @"Top"), *inner = named(s, @"Inner"), *back = named(s, @"Back");
  NEED(top && inner && back);
  AT(top.position, 1, 2, 3, 1e-5);
  AT([top convertPosition:SCNVector3Make(0, 1, 0) toNode:nil], 3, 2, 3, 1e-4);  // around x it comes to z, then around y to x
  AT(inner.worldPosition, 3, 2, 3, 1e-4);
  AT([back convertPosition:SCNVector3Make(6, 0, 0) toNode:top], 5, 1, 0, 1e-4);  // turned around its pivot
  CHECK(!named(s, @"Only") && !named(s, @"_kind") && !named(s, @"Off") && !named(s, @"Helper") && named(s, @"Unseen").hidden);
  SCNSceneSource *source = [SCNSceneSource sceneSourceWithURL:[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"scene.usda"]] options:nil];
  NEAR([[source propertyForKey:SCNSceneSourceAssetUnitKey][SCNSceneSourceAssetUnitMeterKey] doubleValue], .5, 1e-9);
  CHECK([source entryWithIdentifier:@"/Top/Inner" withClass:SCNNode.class] != nil);
  s = loaded([NSString stringWithFormat:@"( upAxis = \"Z\"\n metersPerUnit = 0.01 )\ndef Xform \"A\" { double3 xformOp:translate = (0, 0, 100)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] }"]);
  source = [SCNSceneSource sceneSourceWithURL:[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"scene.usda"]] options:nil];
  s = [source sceneWithOptions:@{SCNSceneSourceConvertToYUpKey : @YES, SCNSceneSourceConvertUnitsToMetersKey : @1} error:NULL];
  AT(named(s, @"A").worldPosition, 0, 1, 0, 1e-5);
}
static void surfaces(void) {
  SCNScene *s = loaded([NSString stringWithFormat:@"%@%@%@%@", glowing(@"Red", @"(1, 0, 0)"), glowing(@"Green", @"(0, 1, 0)"),
                       @"def Xform \"All\" { rel material:binding = </Red>\n"
                       @"def Cube \"Box\" { double size = 2\n double3 xformOp:translate = (-3, 3, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] }\n"
                       @"def Cylinder \"Tube\" { double radius = 0.5\n double height = 4\n uniform token axis = \"X\"\n rel material:binding = </Green>\n double3 xformOp:translate = (2, 3, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] } }\n"
                       @"def Mesh \"Two\" { point3f[] points = [(-4, -3, 0), (-2, -3, 0), (-2, -1, 0), (-4, -1, 0), (0, -3, 0), (0, -1, 0)]\n int[] faceVertexCounts = [4, 4]\n int[] faceVertexIndices = [0, 1, 2, 3, 1, 4, 5, 2]\n"
                       @"rel material:binding = </Red>\n uniform token subdivisionScheme = \"none\"\n"
                       @"def GeomSubset \"Right\" { uniform token elementType = \"face\"\n uniform token familyName = \"materialBind\"\n int[] indices = [1]\n rel material:binding = </Green> } }\n",
                       square(@"Turned", @"uniform token orientation = \"leftHanded\"\n rel material:binding = </Red>\n double3 xformOp:translate = (3, -2, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"]")]);
  NEED(s != nil);
  UIImage *p = shown(s, 0);
  saved(p, @"surfaces");
  DOT(p, 40, 40, UIColor.redColor), DOT(p, 22, 22, UIColor.redColor), DOT(p, 62, 40, UIColor.clearColor);
  DOT(p, 140, 40, UIColor.greenColor), DOT(p, 105, 40, UIColor.greenColor), DOT(p, 175, 40, UIColor.greenColor), DOT(p, 140, 55, UIColor.clearColor);
  DOT(p, 40, 140, UIColor.redColor), DOT(p, 80, 140, UIColor.greenColor), DOT(p, 160, 140, UIColor.clearColor);
  SCNGeometry *g = named(s, @"Two").geometry;
  CHECK(g.geometryElements.count == 2 && g.materials.count == 2 && g.geometryElements[0].primitiveType == SCNGeometryPrimitiveTypePolygon);
  SAME(g.materials[1].name, @"Green"), SAME(g.firstMaterial.lightingModelName, SCNLightingModelPhysicallyBased);
  float n[3] = {0};
  [[g geometrySourcesForSemantic:SCNGeometrySourceSemanticNormal].firstObject.data getBytes:n length:12];
  NEAR(n[2], 1, 1e-6);
  // colors that points and faces have, without a material; and a second set of coordinates that a face's corners share
  s = loaded([square(@"Painted", @"color3f[] primvars:displayColor = [(1, 1, 1)] ( interpolation = \"uniform\" )\n texCoord2f[] primvars:map = [(0, 0), (1, 0), (0.5, 0.25)] ( interpolation = \"faceVarying\" )\n int[] primvars:map:indices = [0, 1, 2, 2]") stringByAppendingString:
              square(@"Plain", @"rel material:binding = </M>\n texCoord2f[] primvars:map = [(0, 0), (1, 0), (0.5, 0.25)] ( interpolation = \"faceVarying\" )\n int[] primvars:map:indices = [0, 1, 2, 2]\n texCoord2f[] primvars:st = [(9, 9)] ( interpolation = \"constant\" )")]);
  NEED(s != nil);
  g = named(s, @"Painted").geometry;
  CHECK([g geometrySourcesForSemantic:SCNGeometrySourceSemanticColor].count == 1);
  // what is made of numbers
  s = loaded(@"def Material \"M\" { float inputs:rough = 0.25\n token outputs:surface.connect = </M/S.outputs:surface>\n def Shader \"S\" { uniform token info:id = \"UsdPreviewSurface\"\n float inputs:roughness.connect = </M.inputs:rough>\n float inputs:metallic = 1\n"
            @"float inputs:opacity = 0.5\n float inputs:clearcoat = 0.75\n float inputs:clearcoatRoughness = 0.125\n token outputs:surface } }\ndef Sphere \"Ball\" { rel material:binding = </M>\n double radius = 3 }\n");
  SCNMaterial *m = named(s, @"Ball").geometry.firstMaterial;
  NEED(m != nil);
  SAME(m.roughness.contents, @0.25), SAME(m.metalness.contents, @1), SAME(m.clearCoat.contents, @0.75), SAME(m.clearCoatRoughness.contents, @0.125);
  NEAR(m.transparency, .5, 1e-6), NEAR(((SCNSphere *)named(s, @"Ball").geometry).radius, 3, 1e-6);
}
static void arcs(void) {
  put(@"parts/leaf.usda", [NSString stringWithFormat:@"#usda 1.0\n( defaultPrim = \"Leaf\" )\ndef Xform \"Leaf\" ( prepend variantSets = \"color\"\n variants = { string color = \"red\" } ) {\n %@ variantSet \"color\" = { \"red\" { over \"Face\" { rel material:binding = </Leaf/Red> } %@ }\n"
                                                     @"\"green\" { over \"Face\" { rel material:binding = </Leaf/Green> } %@ } } }\n", square(@"Face", @""), glowing(@"Red", @"(1, 0, 0)"), glowing(@"Green", @"(0, 1, 0)")]);
  put(@"parts/tree.usda", @"#usda 1.0\ndef Xform \"Tree\" { def \"Leaf\" ( references = @./leaf.usda@ ) { double3 xformOp:translate = (3, 0, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] } }\n");
  put(@"under.usda", @"#usda 1.0\nover \"Low\" { double3 xformOp:translate = (0, 9, 0) }\ndef Xform \"FromBelow\" { }\n");
  SCNScene *s = loaded(@"( subLayers = [ @./under.usda@ ] )\n"
                      @"def \"First\" ( prepend references = @parts/leaf.usda@ ) { double3 xformOp:translate = (-3, 3, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] }\n"
                      @"def \"Second\" ( references = @parts/leaf.usda@</Leaf>\n variants = { string color = \"green\" } ) { double3 xformOp:translate = (3, 3, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"] }\n"
                      @"def \"Third\" ( payload = @parts/tree.usda@</Tree> ) { }\n"
                      @"class \"_low\" { double3 xformOp:translate = (0, -3, 0)\n uniform token[] xformOpOrder = [\"xformOp:translate\"]\n def Xform \"Given\" { } }\n"
                      @"def Xform \"Low\" ( inherits = </_low> ) { double3 xformOp:translate = (-3, -3, 0)\n def \"Leaf\" ( references = </First> ) { double3 xformOp:translate = (0, 0, 0) } }\n"
                      @"def Xform \"Ring\" ( references = </Ring/In> ) { def Xform \"In\" ( references = </Ring> ) { } }\n"  // refers to itself
                      @"def Xform \"Lost\" ( references = @nowhere.usda@ ) { }\n");
  NEED(s != nil);
  CHECK(named(s, @"FromBelow") && named(s, @"Ring") && named(s, @"Lost") && [named(s, @"Low") childNodeWithName:@"Given" recursively:NO]);
  AT(named(s, @"Low").position, -3, -3, 0, 1e-6);
  UIImage *p = shown(s, 0);
  saved(p, @"arcs");
  DOT(p, 40, 40, UIColor.redColor), DOT(p, 160, 40, UIColor.greenColor), DOT(p, 160, 100, UIColor.redColor), DOT(p, 40, 160, UIColor.redColor), DOT(p, 100, 100, UIColor.clearColor);
  // copies
  s = loaded([NSString stringWithFormat:@"%@def PointInstancer \"Many\" { rel prototypes = [</Many/Kinds/A>, </Many/Kinds/B>]\n int[] protoIndices = [0, 1, 0]\n point3f[] positions = [(-3, 0, 0), (0, 0, 0), (3, 0, 0)]\n float3[] scales = [(1, 1, 1), (0.5, 0.5, 0.5), (1, 1, 1)]\n"
                                      @"quath[] orientations = [(1, 0, 0, 0), (1, 0, 0, 0), (0.92388, 0, 0, 0.382683)]\n over \"Kinds\" { %@ %@ } }\n", glowing(@"Red", @"(1, 0, 0)"), square(@"A", @"rel material:binding = </Red>"), square(@"B", @"rel material:binding = </Red>")]);
  p = shown(s, 0);
  saved(p, @"many");
  DOT(p, 40, 100, UIColor.redColor), DOT(p, 22, 82, UIColor.redColor), DOT(p, 100, 100, UIColor.redColor), DOT(p, 85, 100, UIColor.clearColor);
  DOT(p, 142, 82, UIColor.clearColor), DOT(p, 160, 75, UIColor.redColor);  // stands on a corner
}
static void moving(void) {
  SCNScene *s = loaded([NSString stringWithFormat:@"( startTimeCode = 24\n endTimeCode = 72\n timeCodesPerSecond = 24 )\n%@%@", glowing(@"Red", @"(1, 0, 0)"),
                       square(@"Mover", @"rel material:binding = </Red>\n double3 xformOp:translate.timeSamples = { 72: (4, 0, 0), 24: (-4, 0, 0) }\n uniform token[] xformOpOrder = [\"xformOp:translate\"]")]);
  NEED(s != nil);
  SCNSceneSource *source = [SCNSceneSource sceneSourceWithURL:[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"scene.usda"]] options:nil];
  CAKeyframeAnimation *a = [source entryWithIdentifier:@"/Mover-animation" withClass:CAAnimation.class];
  NEED(a != nil);
  NEAR(a.duration, 2, 1e-6);
  AT(((NSValue *)a.values.lastObject).SCNMatrix4Value.m41 == 4 ? SCNVector3Make(1, 0, 0) : SCNVector3Zero, 1, 0, 0, 0);
  AT(named(s, @"Mover").position, -4, 0, 0, 1e-6);
  s = [source sceneWithOptions:@{SCNSceneSourceAnimationImportPolicyKey : SCNSceneSourceAnimationImportPolicyPlayUsingSceneTimeBase} error:NULL];
  SCNNode *eye;
  flat(&eye), [s.rootNode addChildNode:eye];
  SCNRenderer *r = [SCNRenderer rendererWithDevice:nil options:nil];
  r.scene = s, r.sceneTime = 1.5;
  UIImage *p = [r snapshotAtTime:0 withSize:CGSizeMake(200, 200) antialiasingMode:SCNAntialiasingModeNone];
  DOT(p, 140, 100, UIColor.redColor), DOT(p, 60, 100, UIColor.clearColor), DOT(p, 170, 100, UIColor.clearColor);
  // a strip of two bones that bends
  s = loaded([NSString stringWithFormat:@"( endTimeCode = 24\n timeCodesPerSecond = 24 )\n%@def SkelRoot \"Arm\" {\n"
                                      @"def Mesh \"Skin\" ( prepend apiSchemas = [\"SkelBindingAPI\"] ) { uniform bool doubleSided = 1\n rel material:binding = </Red>\n rel skel:skeleton = </Arm/Bones>\n"
                                      @"point3f[] points = [(0, -0.5, 0), (2, -0.5, 0), (2, 0.5, 0), (0, 0.5, 0), (4, -0.5, 0), (4, 0.5, 0)]\n int[] faceVertexCounts = [4, 4]\n int[] faceVertexIndices = [0, 1, 2, 3, 1, 4, 5, 2]\n"
                                      @"int[] primvars:skel:jointIndices = [0, 0, 1, 0, 1, 0, 0, 0, 1, 0, 1, 0] ( elementSize = 2\n interpolation = \"vertex\" )\n float[] primvars:skel:jointWeights = [1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0] ( elementSize = 2\n interpolation = \"vertex\" ) }\n"
                                      @"def Skeleton \"Bones\" { uniform token[] joints = [\"Root\", \"Root/Tip\"]\n rel skel:animationSource = </Arm/Bend>\n"
                                      @"uniform matrix4d[] bindTransforms = [((1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)), ((1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (2, 0, 0, 1))]\n"
                                      @"uniform matrix4d[] restTransforms = [((1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)), ((1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0), (2, 0, 0, 1))] }\n"
                                      @"def SkelAnimation \"Bend\" { uniform token[] joints = [\"Root/Tip\"]\n float3[] translations = [(2, 0, 0)]\n half3[] scales = [(1, 1, 1)]\n"
                                      @"quatf[] rotations.timeSamples = { 0: [(1, 0, 0, 0)], 24: [(0.7071068, 0, 0, 0.7071068)] } } }\n", glowing(@"Red", @"(1, 0, 0)")]);
  NEED(s != nil);
  SCNSkinner *skin = named(s, @"Skin").skinner;
  NEED(skin.bones.count == 2);
  SAME(skin.bones[0].name, @"Root"), SAME(skin.bones[1].name, @"Tip"), SAME(skin.bones[1].parentNode, skin.bones[0]);
  p = shown(s, 0);
  DOT(p, 110, 100, UIColor.redColor), DOT(p, 170, 100, UIColor.redColor);
  SCNNode *tip = skin.bones[1];
  [tip removeAllAnimations], tip.eulerAngles = SCNVector3Make(0, 0, M_PI_2);
  p = shown(s, 0);
  saved(p, @"arm");
  DOT(p, 170, 100, UIColor.clearColor), DOT(p, 140, 70, UIColor.redColor), DOT(p, 110, 100, UIColor.redColor);
}
static void packed(void) {
  NSURL *whole = [NSBundle.mainBundle URLForResource:@"whole" withExtension:@"usdz"], *binary = [NSBundle.mainBundle URLForResource:@"binary" withExtension:@"usdc"];
  NEED(whole && binary);
  NSError *e = nil;
  SCNScene *s = [SCNScene sceneWithURL:whole options:nil error:&e];
  if (!s) NSLog(@"%@", e);
  NEED(s != nil);
  AT(named(s, @"Square").position, -2.5, 0, 0, 1e-6), AT(named(s, @"Ball").position, 2, -1, 0, 1e-6);
  CHECK([named(s, @"Ball").geometry isKindOfClass:SCNSphere.class]);
  CHECK(alike(named(s, @"Ball").geometry.firstMaterial.diffuse.contents, UIColor.blueColor));  // of the variant that is chosen
  [named(s, @"Square") removeAllAnimations];
  UIImage *p = shown(s, 0);
  saved(p, @"packed");
  DOT(p, 50, 85, UIColor.greenColor), DOT(p, 50, 115, UIColor.blueColor);  // the picture stands upright
  CHECK([SCNScene sceneNamed:@"whole"] && [SCNScene sceneNamed:@"whole.usdz"]);
  NSArray *up = [s attributeForKey:SCNSceneUpAxisAttributeKey];
  AT([(NSValue *)up SCNVector3Value], 0, 0, 1, 0);
  NEAR([[s attributeForKey:SCNSceneEndTimeAttributeKey] doubleValue], 2, 1e-6);
  s = [SCNScene sceneWithURL:binary options:nil error:&e];  // the picture is not there
  NEED(s != nil);
  CHECK(named(s, @"Square").geometry.geometryElements[0].primitiveCount == 1);
  // damaged files end in an error, or in what is left of them
  NSData *all = [NSData dataWithContentsOfURL:whole];
  for (NSUInteger n = 0; n < all.length; n += 97) @autoreleasepool {
    NSMutableData *d = [all mutableCopy];
    ((uint8_t *)d.mutableBytes)[n] ^= 0x55;
    e = nil;
    SCNScene *t = [[SCNSceneSource sceneSourceWithData:d options:nil] sceneWithOptions:nil error:&e];
    if (!t && !e) { CHECK(e != nil); break; }
    d.length = n;
    [[SCNSceneSource sceneSourceWithData:d options:nil] sceneWithOptions:nil error:&e];
  }
  for (NSString *bad in @[@"", @"def", @"def Xform \"A\" {", @"def Xform \"A\" { float x = }", @"def Xform \"A\" { float[] x = [1, (2, 3), \"a\"] }", @"( a = ", @"def Mesh \"M\" { int[] faceVertexCounts = [9]\n int[] faceVertexIndices = [0]\n point3f[] points = [(0, 0, 0)] }",
                          @"def Mesh \"M\" { int[] faceVertexCounts = [3]\n int[] faceVertexIndices = [0, -1, 7]\n point3f[] points = [(0, 0, 0)] }"]) {
    e = nil;
    s = [[SCNSceneSource sceneSourceWithData:[[@"#usda 1.0\n" stringByAppendingString:bad] dataUsingEncoding:NSUTF8StringEncoding] options:nil] sceneWithOptions:nil error:&e];
    CHECK(s ? !named(s, @"M").geometry : e != nil);
  }
}
void layers(void) { places(), surfaces(), arcs(), moving(), packed(); }
