#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface BCSettingsBackend : NSObject
@property(nonatomic, assign, nullable) void *context;
- (NSString *)assetRoot;
- (NSDictionary<NSString *, NSNumber *> *)options;
- (NSDictionary<NSString *, id> *)snapshot;
- (NSString *)text:(NSString *)key fallback:(NSString *)fallback NS_SWIFT_NAME(text(_:_:));
- (nullable NSString *)apply:(NSString *)action target:(NSString *)target value:(NSString *)value
    NS_SWIFT_NAME(apply(_:_:_:));
- (nullable NSString *)importFolders:(NSArray<NSURL *> *)folders NS_SWIFT_NAME(importFolders(_:));
- (nullable NSString *)keyName:(unsigned short)keyCode;
@end
NS_ASSUME_NONNULL_END
