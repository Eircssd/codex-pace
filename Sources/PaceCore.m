#import "PaceCore.h"
#import <math.h>
#import <poll.h>
#import <unistd.h>
#import <errno.h>
@implementation PaceQuota
- (double)elapsed:(NSTimeInterval)now {
    if (self.duration <= 0 || !isfinite(self.resetsAt) || self.resetsAt <= now) return NAN;
    return fmax(0,fmin(100,100*(1-(self.resetsAt-now)/self.duration)));
}
- (double)remainingSeconds:(NSTimeInterval)now { return self.resetsAt > now ? self.resetsAt-now : NAN; }
@end
static BOOL IsNum(id x) { return [x isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)x)!=CFBooleanGetTypeID() && isfinite([x doubleValue]); }
NSArray<PaceQuota *> *PaceParse(NSDictionary *r) {
    id raw=r[@"rateLimits"]; if (![raw isKindOfClass:NSDictionary.class]) return @[];
    NSMutableArray *out=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    for(NSString *key in @[@"primary",@"secondary"]) {
        id w=raw[key]; if(![w isKindOfClass:NSDictionary.class] || !IsNum(w[@"usedPercent"]) || [w[@"usedPercent"] doubleValue]<0) continue;
        PaceQuota *q=[PaceQuota new]; q.used=[w[@"usedPercent"] doubleValue];
        q.duration=IsNum(w[@"windowDurationMins"]) && [w[@"windowDurationMins"] doubleValue]>0?[w[@"windowDurationMins"] doubleValue]*60:0;
        q.resetsAt=IsNum(w[@"resetsAt"])?[w[@"resetsAt"] doubleValue]:NAN;
        if(q.duration==7*24*3600)q.name=@"每周限额";else if(q.duration==5*3600)q.name=@"5 小时限额";else if(q.duration>0 && fmod(q.duration,86400)==0)q.name=[NSString stringWithFormat:@"%.0f 天限额",q.duration/86400];else if(q.duration>0 && fmod(q.duration,3600)==0)q.name=[NSString stringWithFormat:@"%.0f 小时限额",q.duration/3600];else if(q.duration>0)q.name=[NSString stringWithFormat:@"%.0f 分钟限额",q.duration/60];else q.name=[key isEqual:@"primary"]?@"主要限额":@"次要限额";
        NSString *fingerprint=[NSString stringWithFormat:@"%f/%f/%f",q.used,q.duration,q.resetsAt];if([seen containsObject:fingerprint])continue; [seen addObject:fingerprint];[out addObject:q];
    } return out;
}
PaceQuota *PaceLimiting(NSArray<PaceQuota *> *quotas,NSTimeInterval now){
    // Use the most consumed valid window; tie-break by earlier reset (known first).
    PaceQuota *best=nil;for(PaceQuota *q in quotas){ if(isfinite(q.resetsAt)&&q.resetsAt<=now)continue; if(!best||q.used>best.used||(q.used==best.used&&isfinite(q.resetsAt)&&(!isfinite(best.resetsAt)||q.resetsAt<best.resetsAt)))best=q; }return best;
}
NSString *PaceStatus(PaceQuota *q,NSTimeInterval now){double e=[q elapsed:now];if(q.used>=95 || (isfinite(e)&&q.used-e>=20))return @"red";if(!isfinite(e))return @"unknown";return q.used-e>=3?@"orange":@"green";}
NSString *PaceTimeText(NSTimeInterval secs){if(!isfinite(secs)||secs<0)return @"—";NSInteger m=(NSInteger)ceil(secs/60);NSInteger d=m/1440,h=(m%1440)/60;if(d>0)return [NSString stringWithFormat:@"%ld天%ld小时",(long)d,(long)h];if(h>0)return [NSString stringWithFormat:@"%ld小时%ld分钟",(long)h,(long)(m%60)];return [NSString stringWithFormat:@"%ld分钟",(long)m];}
NSString *PaceFindCLI(void){
    NSFileManager *fm=NSFileManager.defaultManager;NSMutableArray *c=[NSMutableArray array];NSString *override=NSProcessInfo.processInfo.environment[@"CODEX_PACE_CLI"];if(override.length&&[override hasPrefix:@"/"])[c addObject:override];
    for(NSString *home in @[@"/Applications",[NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]])for(NSString *app in @[@"ChatGPT.app",@"Codex.app"]){NSString *r=[[home stringByAppendingPathComponent:app] stringByAppendingPathComponent:@"Contents/Resources"];for(NSString *p in @[@"codex-cli/bin/codex",@"codex",@"CodexCLI.app/Contents/MacOS/codex"]) [c addObject:[r stringByAppendingPathComponent:p]];}
    for(NSString *p in @[ @"/opt/homebrew/bin/codex",@"/usr/local/bin/codex",[NSHomeDirectory() stringByAppendingPathComponent:@".local/bin/codex"], [NSHomeDirectory() stringByAppendingPathComponent:@".npm-global/bin/codex"] ]) [c addObject:p];
    for(NSString *p in [NSProcessInfo.processInfo.environment[@"PATH"] componentsSeparatedByString:@":"]) if([p hasPrefix:@"/"])[c addObject:[p stringByAppendingPathComponent:@"codex"]];
    for(NSString *p in c)if([fm isExecutableFileAtPath:p])return p;return nil;
}
static NSError *Err(NSString *s){return [NSError errorWithDomain:@"CodexPace" code:1 userInfo:@{NSLocalizedDescriptionKey:s}];}
static BOOL WriteJSON(NSFileHandle *h,NSDictionary *value){@try{ NSData *d=[NSJSONSerialization dataWithJSONObject:value options:0 error:nil];if(!d)return NO; [h writeData:d];[h writeData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]];return YES;}@catch(NSException *e){return NO;}}
static NSDictionary *ReadReply(int fd,NSMutableData *buf,NSInteger wanted, NSTimeInterval deadline){
    while(NSDate.date.timeIntervalSince1970<deadline){
        while(buf.length){const char *bytes=buf.bytes;const char *nl=memchr(bytes,'\n',buf.length);if(!nl)break;NSUInteger count=(NSUInteger)(nl-bytes);NSData *line=[buf subdataWithRange:NSMakeRange(0,count)];[buf replaceBytesInRange:NSMakeRange(0,count+1) withBytes:NULL length:0];id j=[NSJSONSerialization JSONObjectWithData:line options:0 error:nil];if([j isKindOfClass:NSDictionary.class] && IsNum(j[@"id"]) && [j[@"id"] integerValue]==wanted)return j;}
        struct pollfd p={.fd=fd,.events=POLLIN};int wait=(int)fmax(1,fmin(500,(deadline-NSDate.date.timeIntervalSince1970)*1000));int n=poll(&p,1,wait);if(n<0){if(errno==EINTR)continue;return nil;}if(n==0)continue;char b[8192];ssize_t k=read(fd,b,sizeof(b));if(k<=0)return nil;[buf appendBytes:b length:k];if(buf.length>2*1024*1024)return nil;
    } return nil;
}
NSDictionary *PaceReadCLI(NSString *cli,NSError **err){
    NSTask *task=[NSTask new];NSPipe *input=[NSPipe pipe],*output=[NSPipe pipe];task.executableURL=[NSURL fileURLWithPath:cli];task.arguments=@[@"app-server",@"--listen",@"stdio://"];task.standardInput=input;task.standardOutput=output;task.standardError=NSFileHandle.fileHandleWithNullDevice;task.currentDirectoryURL=[NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
    NSError *launch=nil;if(![task launchAndReturnError:&launch]){if(err)*err=Err(@"无法启动 Codex CLI");return nil;}
    NSDictionary *answer=nil;NSMutableData *buffer=[NSMutableData data];NSFileHandle *h=input.fileHandleForWriting;int fd=output.fileHandleForReading.fileDescriptor;
    if(WriteJSON(h,@{@"id":@1,@"method":@"initialize",@"params":@{@"clientInfo":@{@"name":@"codex-pace",@"version":@"1.0"}}})){
        NSDictionary *initReply=ReadReply(fd,buffer,1,NSDate.date.timeIntervalSince1970+10);
        if([initReply[@"result"] isKindOfClass:NSDictionary.class]&&WriteJSON(h,@{@"method":@"initialized"})&&WriteJSON(h,@{@"id":@2,@"method":@"account/rateLimits/read",@"params":@{@"excludeResetCreditDetails":@YES}})){
            NSDictionary *r=ReadReply(fd,buffer,2,NSDate.date.timeIntervalSince1970+15);if([r[@"result"] isKindOfClass:NSDictionary.class])answer=r[@"result"];
        }
    }
    @try{[h closeFile]; if(task.isRunning){[task terminate];} [output.fileHandleForReading closeFile];}@catch(NSException *e){}
    if(!answer&&err)*err=Err(@"未获取额度，请确认 Codex 已登录或稍后刷新");return answer;
}
