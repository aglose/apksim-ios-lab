// What works on the picture or on neighbors in it: filters of nodes, reflections of what is on the screen, the change from pixel to pixel in modifiers.
#import "Check.h"
#import <CoreImage/CoreImage.h>

static SCNNode *square(double x, double y, double z, double side, UIColor *color) {
  SCNNode *n = plain([SCNPlane planeWithWidth:side height:side], color);
  n.position = SCNVector3Make(x, y, z);
  return n;
}
static void filters(void) {
  SCNNode *eye;
  SCNScene *s = flat(&eye);
  s.background.contents = UIColor.whiteColor;
  SCNNode *group = [SCNNode node], *red = square(-2, 2, 0, 2, UIColor.redColor), *behind = square(2, 2, -1, 2, UIColor.greenColor), *other = square(-2, -2, 0, 2, UIColor.redColor);
  [group addChildNode:red], [group addChildNode:square(2, -2, 0, 2, UIColor.blueColor)];
  [s.rootNode addChildNode:group], [s.rootNode addChildNode:behind], [s.rootNode addChildNode:other];
  CIFilter *turn = [CIFilter filterWithName:@"CIColorInvert"];
  group.filters = @[turn];
  UIImage *p = taken(s, 0);
  saved(p, @"filters");
  DOT(p, 60, 60, UIColor.cyanColor);  // it and what is below it, but nothing else
  DOT(p, 140, 140, UIColor.yellowColor);
  DOT(p, 140, 60, UIColor.greenColor);
  DOT(p, 60, 140, UIColor.redColor);
  DOT(p, 100, 100, UIColor.whiteColor);
  // Something before it hides it, and it hides what is behind.
  SCNNode *front = square(-2, 2, 2, 1, UIColor.blackColor);
  [s.rootNode addChildNode:front];
  behind.position = SCNVector3Make(-1.2, 2, -1);
  p = taken(s, 0);
  DOT(p, 60, 60, UIColor.blackColor);
  DOT(p, 74, 60, UIColor.cyanColor);
  DOT(p, 90, 60, UIColor.greenColor);
  [front removeFromParentNode], [behind removeFromParentNode], [other removeFromParentNode];
  // Two in a row, the second by its name, also in an animation; the edges run over what they do not cover.
  CIFilter *soft = [CIFilter filterWithName:@"CIGaussianBlur"];
  soft.name = @"soft";
  group.filters = @[turn, soft];
  [group setValue:@0 forKeyPath:@"filters.soft.inputRadius"];
  NEAR([[soft valueForKey:@"inputRadius"] doubleValue], 0, 1e-6);
  double before = light(taken(s, 0), 84, 60);
  NEAR(before, 1, .02);
  [group setValue:@8 forKeyPath:@"filters.soft.inputRadius"];
  p = taken(s, 0);
  saved(p, @"soft");
  CHECK(light(p, 84, 60) < .97 && light(p, 76, 60) > .7);
  [group setValue:@0 forKeyPath:@"filters.soft.inputRadius"];
  CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"filters.soft.inputRadius"];
  a.fromValue = a.toValue = @8, a.duration = 100, a.usesSceneTimeBase = YES;
  [group addAnimation:a forKey:nil];
  SCNRenderer *r = [SCNRenderer rendererWithDevice:nil options:nil];
  r.scene = s, r.sceneTime = 1;
  p = [r snapshotAtTime:0 withSize:CGSizeMake(200, 200) antialiasingMode:SCNAntialiasingModeMultisampling4X];
  CHECK(light(p, 84, 60) < .97);
  NEAR([[soft valueForKey:@"inputRadius"] doubleValue], 0, 1e-6);
  [group removeAllAnimations];
  // One within the other: turned twice it is what it was.
  group.filters = @[turn], red.filters = @[[CIFilter filterWithName:@"CIColorInvert"]];
  p = taken(s, 0);
  DOT(p, 60, 60, UIColor.redColor);
  DOT(p, 140, 140, UIColor.yellowColor);
  group.filters = nil, red.filters = nil;
  DOT(taken(s, 0), 60, 60, UIColor.redColor);
}
static void mirrors(void) {
  SCNScene *s = [SCNScene scene];
  s.background.contents = UIColor.blackColor;
  SCNNode *eye = [SCNNode node];
  eye.camera = [SCNCamera camera], eye.position = SCNVector3Make(0, 3, 8);
  [eye lookAt:SCNVector3Make(0, 0.5, 0)];
  [s.rootNode addChildNode:eye];
  SCNNode *floor = lit([SCNPlane planeWithWidth:20 height:20], UIColor.whiteColor), *box = plain([SCNBox boxWithWidth:2 height:2 length:.5 chamferRadius:0], UIColor.redColor);
  floor.eulerAngles = SCNVector3Make(-M_PI_2, 0, 0), box.position = SCNVector3Make(0, 1.2, 0);
  SCNMaterial *metal = floor.geometry.firstMaterial;
  metal.lightingModelName = SCNLightingModelPhysicallyBased, metal.metalness.contents = @1, metal.roughness.contents = @0;
  [s.rootNode addChildNode:floor], [s.rootNode addChildNode:box];
  SCNRenderer *r = [SCNRenderer rendererWithDevice:nil options:nil];
  r.scene = s, r.pointOfView = eye;
  UIImage *(^shot)(void) = ^{ return [r snapshotAtTime:0 withSize:CGSizeMake(200, 200) antialiasingMode:SCNAntialiasingModeNone]; };
  SCNVector3 on = [r projectPoint:SCNVector3Make(0, 0, 1.2)], beside = [r projectPoint:SCNVector3Make(3, 0, 1.2)];  // the box is mirrored before it, and nothing beside it
  CGFloat x = on.x * 200 / r.currentViewport.size.width, y = on.y * 200 / r.currentViewport.size.height;
  if (!(r.currentViewport.size.width > 0)) x = 100, y = 125;
  (void)beside;
  UIImage *p = shot();
  CHECK(light(p, 100, 85) > .3 && light(p, x, y) < .05);
  s.wantsScreenSpaceReflection = YES;
  p = shot();
  saved(p, @"mirrors");
  CGFloat red = 0, green = 0, blue = 0;
  [dot(p, x, y) getRed:&red green:&green blue:&blue alpha:NULL];
  CHECK(red > .8 && green < .1 && blue < .1);
  CHECK(light(p, 30, y) < .05);  // the mirror picture of nothing
  double sharp = light(p, x, y);
  metal.roughness.contents = @.5;
  CHECK(light(shot(), x, y) < sharp && light(shot(), x, y) > .05);
  metal.roughness.contents = @0;
  s.screenSpaceReflectionMaximumDistance = .1;  // the box is further away
  CHECK(light(shot(), x, y) < .05);
  s.screenSpaceReflectionMaximumDistance = 1000, s.screenSpaceReflectionSampleCount = 0;
  CHECK(light(shot(), x, y) < .05);
}
static void neighbors(void) {
  SCNScene *s = flat(NULL);
  SCNNode *n = plain([SCNPlane planeWithWidth:10 height:10], UIColor.whiteColor);
  [s.rootNode addChildNode:n];
  // A pixel is a 200th of the plane, whose coordinates go down in v.
  n.geometry.shaderModifiers = @{SCNShaderModifierEntryPointSurface : @"float2 uv = _surface.diffuseTexcoord; _surface.diffuse = float4(dfdx(uv.x) * 100.0, dfdy(uv.y) * 200.0, fwidth(uv.x + uv.y) * 25.0 + dfdy(uv.x), 1.0);"};
  UIImage *p = taken(s, 0);
  CGFloat r = 0, g = 0, b = 0;
  for (int i = 0; i < 4; i++) {
    [dot(p, i & 1 ? 151 : 40, i & 2 ? 171 : 20) getRed:&r green:&g blue:&b alpha:NULL];
    NEAR(r, .735, .015), NEAR(g, 1, .015), NEAR(b, .537, .015);  // .5, 1 and .25 as they are shown
  }
  n.geometry.shaderModifiers = @{SCNShaderModifierEntryPointFragment : @"_output.color = vec4(dFdx(_surface.diffuseTexcoord.x) * 100.0, -dFdy(_surface.diffuseTexcoord.y) * 200.0, 0.0, 1.0);"};
  p = taken(s, 0);
  [dot(p, 77, 88) getRed:&r green:&g blue:&b alpha:NULL];
  NEAR(r, .735, .015), NEAR(g, 1, .015), NEAR(b, 0, .015);
}
void screen(void) { filters(), mirrors(), neighbors(); }
