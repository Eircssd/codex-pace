#import <Foundation/Foundation.h>
#import "PaceCore.h"
#import <math.h>
#define OK(cond) do{if(!(cond)){fprintf(stderr,"FAIL %s:%d: %s\n",__FILE__,__LINE__,#cond);return 1;}}while(0)
int main(){@autoreleasepool{
 NSTimeInterval now=2000000000;NSDictionary *pro=@{@"rateLimits":@{@"planType":@"prolite",@"primary":@{@"usedPercent":@5,@"windowDurationMins":@10080,@"resetsAt":@(now+604800*.9956)},@"secondary":NSNull.null}};
 NSArray *qs=PaceParse(pro);OK(qs.count==1);PaceQuota *q=qs.firstObject;OK(fabs([q elapsed:now]-.44)<.001);OK([PaceStatus(q,now) isEqual:@"orange"]);OK([q.name isEqual:@"每周限额"]);
 NSDictionary *plus=@{@"rateLimits":@{@"planType":@"plus",@"primary":@{@"usedPercent":@23,@"windowDurationMins":@300,@"resetsAt":@(now+18000*.6)},@"secondary":@{@"usedPercent":@62,@"windowDurationMins":@10080,@"resetsAt":@(now+604800*.57)}}};
 qs=PaceParse(plus);OK(qs.count==2);q=PaceLimiting(qs,now);OK(q.used==62);OK(fabs([q elapsed:now]-43)<.001);OK([PaceStatus(q,now) isEqual:@"orange"]);OK([PaceStatus(qs.firstObject,now) isEqual:@"green"]);
 NSDictionary *plusSingle=@{@"rateLimits":@{@"planType":@"plus",@"primary":@{@"usedPercent":@12,@"windowDurationMins":@300,@"resetsAt":@(now+9000)},@"secondary":NSNull.null}};OK(PaceParse(plusSingle).count==1);OK(fabs([PaceParse(plusSingle).firstObject elapsed:now]-50)<.001);
 q.used=95;OK([PaceStatus(q,now) isEqual:@"red"]); q.resetsAt=now-1;OK(PaceLimiting(qs,now)==qs.firstObject);OK(isnan([q elapsed:now]));
 OK(PaceParse(@{@"rateLimits":NSNull.null}).count==0);OK(PaceParse(@{@"rateLimits":@{@"primary":@{@"usedPercent":@YES}}}).count==0);
 qs=PaceParse(@{@"rateLimits":@{@"primary":@{@"usedPercent":@0,@"resetsAt":NSNull.null}}});q=qs.firstObject;OK(q.used==0 && isnan([q elapsed:now]));OK([PaceStatus(q,now) isEqual:@"unknown"]);OK([PaceTimeText(NAN) isEqual:@"—"]);
 OK([PaceTimeText(604800) isEqual:@"7天0小时"]);puts("PASS: Pro, Plus 5h + weekly, selection, stale regression, zero/missing, red/green/orange, time formatting");
 return 0;
}}
