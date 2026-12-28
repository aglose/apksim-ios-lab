// Shaders and what is handed to them. They are kept, not run: their language is that of a graphics processor.
#import "SpriteKit_Private.h"

@implementation SKShader
APX_VALUE(@"source", @"uniforms", @"attributes")
- (instancetype)initWithSource:(NSString *)source uniforms:(NSArray<SKUniform *> *)uniforms {
  if ((self = [super init])) _source = [source copy], _uniforms = [uniforms copy] ?: @[], _attributes = @[];
  return self;
}
- (instancetype)init { return [self initWithSource:nil uniforms:nil]; }
- (instancetype)initWithSource:(NSString *)source { return [self initWithSource:source uniforms:nil]; }
+ (instancetype)shader { return [self new]; }
+ (instancetype)shaderWithSource:(NSString *)source { return [[self alloc] initWithSource:source]; }
+ (instancetype)shaderWithSource:(NSString *)source uniforms:(NSArray *)uniforms { return [[self alloc] initWithSource:source uniforms:uniforms]; }
+ (instancetype)shaderWithFileNamed:(NSString *)name {
  NSString *path = [NSBundle.mainBundle pathForResource:name.stringByDeletingPathExtension ofType:name.pathExtension.length ? name.pathExtension : @"fsh"];
  return [self shaderWithSource:path ? [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] : nil];
}
- (void)addUniform:(SKUniform *)u { self.uniforms = [_uniforms arrayByAddingObject:u]; }
- (SKUniform *)uniformNamed:(NSString *)name {
  for (SKUniform *u in _uniforms) if ([u.name isEqual:name]) return u;
  return nil;
}
- (void)removeUniformNamed:(NSString *)name { self.uniforms = [_uniforms filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"name != %@", name]]; }
@end

@implementation SKAttribute
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithName:(NSString *)name type:(SKAttributeType)type {
  if ((self = [super init])) _name = [name copy], _type = type;
  return self;
}
+ (instancetype)attributeWithName:(NSString *)name type:(SKAttributeType)type { return [[self alloc] initWithName:name type:type]; }
- (instancetype)initWithCoder:(NSCoder *)coder { return [self initWithName:[coder decodeObjectOfClass:NSString.class forKey:@"name"] ?: @"" type:[coder decodeIntegerForKey:@"type"]]; }
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_name forKey:@"name"], [coder encodeInteger:_type forKey:@"type"]; }
@end

@implementation SKAttributeValue {
  float _v[4];
}
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [super init])) for (int i = 0; i < 4; i++) _v[i] = [coder decodeFloatForKey:[NSString stringWithFormat:@"%d", i]];
  return self;
}
- (void)encodeWithCoder:(NSCoder *)coder { for (int i = 0; i < 4; i++) [coder encodeFloat:_v[i] forKey:[NSString stringWithFormat:@"%d", i]]; }
#define FLOATS \
  - (float)floatValue { return _v[0]; } \
  - (void)setFloatValue:(float)v { _v[0] = v; } \
  - (vector_float2)vectorFloat2Value { return (vector_float2){_v[0], _v[1]}; } \
  - (void)setVectorFloat2Value:(vector_float2)v { _v[0] = v.x, _v[1] = v.y; } \
  - (vector_float3)vectorFloat3Value { return (vector_float3){_v[0], _v[1], _v[2]}; } \
  - (void)setVectorFloat3Value:(vector_float3)v { _v[0] = v.x, _v[1] = v.y, _v[2] = v.z; } \
  - (vector_float4)vectorFloat4Value { return (vector_float4){_v[0], _v[1], _v[2], _v[3]}; } \
  - (void)setVectorFloat4Value:(vector_float4)v { _v[0] = v.x, _v[1] = v.y, _v[2] = v.z, _v[3] = v.w; }
FLOATS
#define VALUE(name, type, key) + (instancetype)name:(type)v { SKAttributeValue *a = [self new]; a.key = v; return a; }
VALUE(valueWithFloat, float, floatValue)
VALUE(valueWithVectorFloat2, vector_float2, vectorFloat2Value)
VALUE(valueWithVectorFloat3, vector_float3, vectorFloat3Value)
VALUE(valueWithVectorFloat4, vector_float4, vectorFloat4Value)
@end

@implementation SKUniform {
  float _v[4];
}
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)_apxInit:(NSString *)name type:(SKUniformType)type __attribute__((objc_method_family(init))) {
  if ((self = [super init])) _name = [name copy], _uniformType = type;
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [self _apxInit:[coder decodeObjectOfClass:NSString.class forKey:@"name"] ?: @"" type:[coder decodeIntegerForKey:@"type"]])) {
    for (int i = 0; i < 4; i++) _v[i] = [coder decodeFloatForKey:[NSString stringWithFormat:@"%d", i]];
    _textureValue = [coder decodeObjectOfClass:SKTexture.class forKey:@"texture"];
  }
  return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeObject:_name forKey:@"name"], [coder encodeInteger:_uniformType forKey:@"type"], [coder encodeObject:_textureValue forKey:@"texture"];
  for (int i = 0; i < 4; i++) [coder encodeFloat:_v[i] forKey:[NSString stringWithFormat:@"%d", i]];
}
- (id)copyWithZone:(NSZone *)zone {
  SKUniform *u = [[SKUniform alloc] _apxInit:_name type:_uniformType];
  memcpy(u->_v, _v, sizeof _v);
  u.textureValue = _textureValue;
  return u;
}
FLOATS
- (instancetype)initWithName:(NSString *)name { return [self _apxInit:name type:SKUniformTypeNone]; }
#define MADE(word, kindOf, key, kind) \
  - (instancetype)initWithName:(NSString *)name word:(kindOf)v { if ((self = [self _apxInit:name type:kind])) self.key = v; return self; } \
  + (instancetype)uniformWithName:(NSString *)name word:(kindOf)v { return [[self alloc] initWithName:name word:v]; }
MADE(float, float, floatValue, SKUniformTypeFloat)
MADE(texture, SKTexture *, textureValue, SKUniformTypeTexture)
MADE(vectorFloat2, vector_float2, vectorFloat2Value, SKUniformTypeFloatVector2)
MADE(vectorFloat3, vector_float3, vectorFloat3Value, SKUniformTypeFloatVector3)
MADE(vectorFloat4, vector_float4, vectorFloat4Value, SKUniformTypeFloatVector4)
+ (instancetype)uniformWithName:(NSString *)name { return [[self alloc] initWithName:name]; }
@end
