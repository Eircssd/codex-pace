#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface PaceQuota : NSObject
@property (nonatomic) double used;
@property (nonatomic) double duration;
@property (nonatomic) NSTimeInterval resetsAt;
@property (nonatomic, copy) NSString *name;
- (double)elapsed:(NSTimeInterval)now;
- (double)remainingSeconds:(NSTimeInterval)now;
@end
NSArray<PaceQuota *> *PaceParse(NSDictionary *result);
PaceQuota * _Nullable PaceLimiting(NSArray<PaceQuota *> *quotas, NSTimeInterval now);
NSString *PaceStatus(PaceQuota *quota, NSTimeInterval now);
NSString *PaceTimeText(NSTimeInterval seconds);
NSString * _Nullable PaceFindCLI(void);
NSDictionary * _Nullable PaceReadCLI(NSString *cli, NSError **error);
NS_ASSUME_NONNULL_END
