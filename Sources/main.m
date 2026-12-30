#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#import "PaceCore.h"
#import <math.h>

static NSColor *RGB(CGFloat r,CGFloat g,CGFloat b,CGFloat a){return [NSColor colorWithSRGBRed:r green:g blue:b alpha:a];}
static BOOL Dark(NSAppearance *appearance){return [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];}
static NSColor *StatusColor(NSString *status,BOOL dark){
    if([status isEqual:@"green"])return dark?RGB(.35,.91,.60,1):RGB(.04,.48,.22,1);
    if([status isEqual:@"orange"])return dark?RGB(1,.70,.34,1):RGB(.77,.35,.01,1);
    if([status isEqual:@"red"])return dark?RGB(1,.42,.46,1):RGB(.79,.12,.19,1);
    return NSColor.secondaryLabelColor;
}
static NSColor *TimeColor(BOOL dark){return dark?RGB(.38,.75,1,1):RGB(.04,.37,.84,1);}
// AppKit composites status-item images into each display's menu bar, including
// the system inactive-display dimming. An attributedTitle instead stayed fully
// opaque on the inactive display. Preserve the two independent text colors in
// a contextual, resolution-independent image rather than overriding opacity.
static NSImage *StatusTitleImage(NSAttributedString *title, NSAppearance *appearance){
 NSAttributedString *snapshot=[title copy];
 NSSize textSize=snapshot.size;
 NSSize size=NSMakeSize(ceil(textSize.width),ceil(textSize.height));
 NSImage *image=[NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect){
  [appearance performAsCurrentDrawingAppearance:^{[snapshot drawAtPoint:NSMakePoint(0,(NSHeight(rect)-textSize.height)/2)];}];
  return YES;
 }];
 image.template=NO; // Do not collapse the green/orange/red quota tint into the time text color.
 return image;
}

static void RoundRect(NSRect r,CGFloat radius,NSColor *color){[color setFill];[[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];}
// Renamed wrapper to avoid Carbon's Rect typedef.
static void L(CGFloat x,CGFloat y,CGFloat xx,CGFloat yy,NSColor *color){NSBezierPath *p=[NSBezierPath bezierPath];[p moveToPoint:NSMakePoint(x,y)];[p lineToPoint:NSMakePoint(xx,yy)];p.lineWidth=1;[color setStroke];[p stroke];}
static NSSize Text(NSString *s,CGFloat x,CGFloat y,CGFloat font,NSFontWeight weight,NSColor *color,BOOL right){NSDictionary *a=@{NSFontAttributeName:[NSFont systemFontOfSize:font weight:weight],NSForegroundColorAttributeName:color};NSSize z=[s sizeWithAttributes:a];[s drawAtPoint:NSMakePoint(right?x-z.width:x,y) withAttributes:a];return z;}
static NSString *Pct(double e,BOOL compact){if(!isfinite(e))return @"—"; NSString *s=[NSString stringWithFormat:compact?@"%.1f":@"%.2f",e];while([s hasSuffix:@"0"]&&[s containsString:@"."])s=[s substringToIndex:s.length-1];if([s hasSuffix:@"."])s=[s substringToIndex:s.length-1];return s;}
static NSString *ResetDate(NSTimeInterval date){if(!isfinite(date)||date<=0)return @"—";NSDateFormatter *df=[NSDateFormatter new];df.dateFormat=@"M月d日 HH:mm";return [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]];}
static NSString *ShortDate(NSDate *d){if(!d)return @"—";NSDateFormatter *df=[NSDateFormatter new];df.dateFormat=@"HH:mm";return [df stringFromDate:d];}
static NSString *DeltaText(PaceQuota *q,double now){double e=[q elapsed:now];if(!isfinite(e))return @"时间进度不可用";double delta=q.used-e;if(fabs(delta)<.05)return @"进度同步";return [NSString stringWithFormat:@"%@ %@ 个百分点",delta>=0?@"超前":@"余量",Pct(fabs(delta),NO)];}
static void Meter(CGFloat x,CGFloat y,CGFloat w,PaceQuota *q,double now,NSColor *quotaColor,BOOL dark){
 double e=[q elapsed:now];RoundRect(NSMakeRect(x,y,w,10),5,dark?RGB(1,1,1,.20):RGB(.13,.16,.23,.15)); CGFloat fw=w*fmax(0,fmin(q.used,100))/100;
 if(fw>0)RoundRect(NSMakeRect(x,y,fw,10),fmin(5,fw/2),quotaColor);
 if(isfinite(e)){CGFloat pos=MAX(x+1.25,MIN(x+w-1.25,x+w*e/100));RoundRect(NSMakeRect(pos-1.25,y-4,2.5,18),1.25,TimeColor(dark));}
}
@interface PaceContent:NSView
@property NSArray<PaceQuota *> *quotas;
@property NSDate *lastSuccess;
@property NSString *errorText;
@property BOOL refreshing;
@property NSButton *refreshButton;
@property NSButton *optionsButton;
- (CGFloat)desiredHeight;
@end
@implementation PaceContent
-(BOOL)isFlipped{return YES;}
-(NSUInteger)activeCount:(NSTimeInterval)now { NSUInteger count=0;for(PaceQuota *q in self.quotas)if(!isfinite(q.resetsAt)||q.resetsAt>now)count++;return count; }
-(CGFloat)desiredHeight { NSUInteger count=[self activeCount:NSDate.date.timeIntervalSince1970];return count?340+92*(count-1):190; }
-(void)layout {
 [super layout];CGFloat w=NSWidth(self.bounds);NSUInteger count=[self activeCount:NSDate.date.timeIntervalSince1970];
 CGFloat footerTextY=count?302+92*(count-1):NSHeight(self.bounds)-35;
 CGFloat y=footerTextY-4;self.optionsButton.frame=NSMakeRect(w-20-22,y,22,22);
 self.refreshButton.frame=NSMakeRect(NSMinX(self.optionsButton.frame)-5-45,y,45,22);
}

-(void)viewDidChangeEffectiveAppearance{[super viewDidChangeEffectiveAppearance];[self setNeedsDisplay:YES];}
-(void)drawRect:(NSRect)dirty{
 [super drawRect:dirty];double now=NSDate.date.timeIntervalSince1970;CGFloat w=self.bounds.size.width;BOOL dark=Dark(self.effectiveAppearance);NSColor *ink=NSColor.labelColor,*muted=NSColor.secondaryLabelColor,*blue=TimeColor(dark);
 PaceQuota *q=PaceLimiting(self.quotas,now);
 Text(@"Codex Pace",20,17,17,NSFontWeightSemibold,ink,NO); Text(q?q.name:@"额度监控",w-20,22,11,NSFontWeightMedium,muted,YES);
 L(20,47,w-20,47,[muted colorWithAlphaComponent:.20]);
 if(!q){Text(self.refreshing?@"正在获取额度…":@"暂时无法获取额度",20,66,15,NSFontWeightSemibold,ink,NO);Text(self.errorText?:@"请确认 Codex 已安装并登录",20,97,11,NSFontWeightRegular,muted,NO);Text(@"不会将未知额度显示为 0%",20,120,11,NSFontWeightRegular,muted,NO);return;}
 NSString *status=self.errorText?@"unknown":PaceStatus(q,now);NSColor *tint=StatusColor(status,dark);NSString *used=[NSString stringWithFormat:@"%.0f%%",q.used];NSSize z=Text(used,20,60,40,NSFontWeightSemibold,ink,NO);Text(@"已用",20+z.width+7,80,11,NSFontWeightMedium,muted,NO);Text([NSString stringWithFormat:@"剩余 %.0f%%",MAX(0,100-q.used)],w-20,81,12,NSFontWeightMedium,muted,YES);
 double e=[q elapsed:now];NSString *ts=isfinite(e)?[NSString stringWithFormat:@"时间 %@%%",Pct(e,NO)]:@"时间 —";
 RoundRect(NSMakeRect(20,125,9,7),3,tint);Text([NSString stringWithFormat:@"额度 %.0f%%",q.used],35,120,12,NSFontWeightSemibold,tint,NO);
 Text(ts,w-20,120,12,NSFontWeightSemibold,blue,YES);Meter(20,146,w-40,q,now,tint,dark);
 RoundRect(NSMakeRect(20,175,w-40,29),10,[tint colorWithAlphaComponent:.12]);Text(DeltaText(q,now),31,182,12,NSFontWeightMedium,tint,NO);
 L(20,219,w-20,219,[muted colorWithAlphaComponent:.20]);
 Text(@"距离重置",20,231,11,NSFontWeightMedium,muted,NO);Text(PaceTimeText([q remainingSeconds:now]),20,248,14,NSFontWeightSemibold,ink,NO);Text(ResetDate(q.resetsAt),20,271,10,NSFontWeightRegular,muted,NO);
 if(q.duration>=24*3600){double remain=[q remainingSeconds:now];Text(@"日均可用",w-20,231,11,NSFontWeightMedium,muted,YES);Text(isfinite(remain)&&remain>0?[NSString stringWithFormat:@"%.1f%%",MAX(0,100-q.used)*86400/MAX(remain,86400)]:@"—",w-20,248,14,NSFontWeightSemibold,ink,YES);Text(@"占本周期总额度",w-20,271,10,NSFontWeightRegular,muted,YES);}else{Text(@"剩余比例",w-20,231,11,NSFontWeightMedium,muted,YES);Text([NSString stringWithFormat:@"%.0f%%",MAX(0,100-q.used)],w-20,248,14,NSFontWeightSemibold,ink,YES);}
 CGFloat bottom=289;
 for(PaceQuota *other in self.quotas){if(other==q)continue;double oe=[other elapsed:now];if(isfinite(other.resetsAt)&&other.resetsAt<=now)continue;NSColor *ot=StatusColor(self.errorText?@"unknown":PaceStatus(other,now),dark);L(20,bottom+1,w-20,bottom+1,[muted colorWithAlphaComponent:.2]);Text(other.name,20,bottom+14,12,NSFontWeightSemibold,ink,NO);Text([NSString stringWithFormat:@"%.0f/%@%%",other.used,Pct(oe,YES)],w-20,bottom+14,12,NSFontWeightSemibold,ot,YES);Meter(20,bottom+39,w-40,other,now,ot,dark);Text([NSString stringWithFormat:@"重置 %@ · %@",ResetDate(other.resetsAt),PaceTimeText([other remainingSeconds:now])],20,bottom+63,10,NSFontWeightRegular,muted,NO);bottom+=92;}
 L(20,bottom+2,w-20,bottom+2,[muted colorWithAlphaComponent:.20]);
 NSString *stamp=self.errorText?@"刷新失败 · 显示上次数据":self.refreshing?@"正在刷新…":[NSString stringWithFormat:@"%@ 更新 · 5分钟刷新",ShortDate(self.lastSuccess)];Text(stamp,20,bottom+13,10,NSFontWeightRegular,self.errorText?StatusColor(@"orange",dark):muted,NO);
}
@end

@interface AppDelegate:NSObject<NSApplicationDelegate,NSPopoverDelegate>
@property NSStatusItem *item; @property NSString *statusTitleText; @property NSPopover *popover; @property PaceContent *content;
@property NSButton *refreshButton; @property NSButton *optionsButton;
@property id globalClickMonitor; @property id localEventMonitor;
@property NSArray<PaceQuota *> *quotas; @property NSDate *lastSuccess; @property NSString *errorText; @property BOOL refreshing; @property BOOL demo; @property BOOL smoke; @property NSTimer *pollTimer; @property NSTimer *displayTimer;
@end
@implementation AppDelegate
-(void)applicationDidFinishLaunching:(NSNotification *)n {
 self.quotas=@[]; self.item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
 self.item.autosaveName=@"CodexPace.NumericItem";NSStatusBarButton *b=self.item.button;b.target=self;b.action=@selector(toggle:);[b sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
 b.imagePosition=NSImageOnly;b.imageScaling=NSImageScaleNone; b.toolTip=@"Codex Pace：额度消耗 / 时间进度"; b.accessibilityLabel=@"Codex Pace 额度监控";
 self.popover=[NSPopover new]; self.popover.behavior=NSPopoverBehaviorTransient;self.popover.animates=YES;self.popover.delegate=self;
 // NSPopover itself renders the native Liquid Glass material on macOS 26+.
 // A second NSGlassEffectView here caused a doubled edge, clipping and incorrect insets.
 self.content=[[PaceContent alloc] initWithFrame:NSMakeRect(0,0,304,348)];self.content.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
 self.refreshButton=[NSButton buttonWithTitle:@"刷新" target:self action:@selector(refreshClicked:)];self.refreshButton.bezelStyle=NSBezelStyleAccessoryBarAction;self.refreshButton.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];self.refreshButton.controlSize=NSControlSizeSmall;
 self.optionsButton=[NSButton buttonWithTitle:@"⋯" target:self action:@selector(optionsClicked:)];self.optionsButton.bezelStyle=NSBezelStyleAccessoryBarAction;self.optionsButton.font=[NSFont systemFontOfSize:15 weight:NSFontWeightMedium];self.optionsButton.controlSize=NSControlSizeSmall;
 self.content.refreshButton=self.refreshButton;self.content.optionsButton=self.optionsButton;[self.content addSubview:self.refreshButton];[self.content addSubview:self.optionsButton];NSViewController *vc=[NSViewController new];vc.view=self.content;self.popover.contentViewController=vc;
 [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver:self selector:@selector(woke:) name:NSWorkspaceDidWakeNotification object:nil];
 [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver:self selector:@selector(otherAppActivated:) name:NSWorkspaceDidActivateApplicationNotification object:nil];
 self.pollTimer=[NSTimer scheduledTimerWithTimeInterval:300 target:self selector:@selector(poll:) userInfo:nil repeats:YES];self.pollTimer.tolerance=10;
 self.displayTimer=[NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(tick:) userInfo:nil repeats:YES];self.displayTimer.tolerance=5;
 if(self.demo){double now=NSDate.date.timeIntervalSince1970;self.quotas=PaceParse(@{@"rateLimits":@{@"primary":@{@"usedPercent":@62,@"windowDurationMins":@10080,@"resetsAt":@(now+604800*.57)},@"secondary":@{@"usedPercent":@23,@"windowDurationMins":@300,@"resetsAt":@(now+18000*.6)}}});self.lastSuccess=NSDate.date;[self render];[NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *t){[self openPopover];if(self.smoke){NSString *dest=NSProcessInfo.processInfo.environment[@"CODEX_PACE_SMOKE_SCREENSHOT"];[NSTimer scheduledTimerWithTimeInterval:0.8 repeats:NO block:^(NSTimer *t2){NSWindow *w=self.content.window;if(w.visible&&[dest hasPrefix:@"/tmp/"]){NSTask *task=[NSTask new];task.executableURL=[NSURL fileURLWithPath:@"/usr/sbin/screencapture"];task.arguments=@[@"-x",@"-o",@"-l",[NSString stringWithFormat:@"%ld",(long)w.windowNumber],dest];[task launchAndReturnError:nil];}}];}}];}else{[self render];[self refresh];}
}
-(void)woke:(NSNotification *)n { [self refresh]; }
-(void)poll:(NSTimer *)n{[self refresh];}
-(void)tick:(NSTimer *)n{[self render];}
-(void)refreshClicked:(id)sender{[self refresh];}
-(void)refresh {
 if(self.refreshing||self.demo)return;self.refreshing=YES;[self render];
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{@autoreleasepool{
  NSError *err=nil;NSString *cli=PaceFindCLI();NSDictionary *r=cli?PaceReadCLI(cli,&err):nil;NSArray<PaceQuota *> *qs=r?PaceParse(r):@[];
  NSString *error=qs.count?nil:(err.localizedDescription?: (cli?@"当前账号暂无可报告的 Codex 额度":@"未找到 Codex 或 ChatGPT CLI"));
  dispatch_async(dispatch_get_main_queue(),^{self.refreshing=NO;self.errorText=error;if(qs.count){self.quotas=qs;self.lastSuccess=NSDate.date;}[self render];if(self.smoke){self.smoke=NO;[self openPopover];[NSTimer scheduledTimerWithTimeInterval:0.45 repeats:NO block:^(NSTimer *t){NSWindow *w=self.content.window;NSLog(@"Smoke: window=%ld, visible=%d, title=%@, outsideClickMonitor=%@, localMonitor=%@",(long)w.windowNumber,w.visible,self.statusTitleText,self.globalClickMonitor?@"registered":@"unavailable",self.localEventMonitor?@"registered":@"unavailable");NSLog(@"Smoke: content frame %@ in window %@, footer %@ / %@",NSStringFromRect(self.content.frame),NSStringFromRect(w.frame),NSStringFromRect(self.refreshButton.frame),NSStringFromRect(self.optionsButton.frame));if(w.visible){NSString *dest=NSProcessInfo.processInfo.environment[@"CODEX_PACE_SMOKE_SCREENSHOT"];if(dest.length&&[dest hasPrefix:@"/tmp/"]){NSTask *task=[NSTask new];task.executableURL=[NSURL fileURLWithPath:@"/usr/sbin/screencapture"];task.arguments=@[@"-x",@"-o",@"-l",[NSString stringWithFormat:@"%ld",(long)w.windowNumber],dest];[task launchAndReturnError:nil];}}}];}});
 }});
}
-(void)render {
 double now=NSDate.date.timeIntervalSince1970;PaceQuota *q=PaceLimiting(self.quotas,now);BOOL dark=Dark(self.item.button.effectiveAppearance);NSFont *font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightSemibold];
 NSMutableAttributedString *title=[NSMutableAttributedString new];
 if(q){double e=[q elapsed:now];NSString *used=[NSString stringWithFormat:@"%.0f",q.used];NSString *time=[NSString stringWithFormat:@"/%@%%",Pct(e,YES)];if(self.errorText)used=[@"~" stringByAppendingString:used];
  [title appendAttributedString:[[NSAttributedString alloc]initWithString:used attributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:self.errorText?NSColor.secondaryLabelColor:StatusColor(PaceStatus(q,now),dark)}]];
  [title appendAttributedString:[[NSAttributedString alloc]initWithString:time attributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:NSColor.labelColor}]];
  self.item.button.toolTip=[NSString stringWithFormat:@"%@\n已用 %.0f%% · 时间 %@%%\n%@\n重置 %@%@",q.name,q.used,Pct(e,NO),DeltaText(q,now),ResetDate(q.resetsAt),self.errorText?@"\n刷新失败，显示上次数据":@""];
  self.item.button.accessibilityValue=self.item.button.toolTip;
 }else{[title appendAttributedString:[[NSAttributedString alloc]initWithString:self.refreshing?@"…":@"—/—%" attributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:NSColor.secondaryLabelColor}]];self.item.button.toolTip=self.errorText?:@"正在读取额度";self.item.button.accessibilityValue=self.item.button.toolTip;}
 self.statusTitleText=title.string; self.item.button.image=StatusTitleImage(title,self.item.button.effectiveAppearance);
 self.content.quotas=self.quotas;self.content.lastSuccess=self.lastSuccess;self.content.errorText=self.errorText;self.content.refreshing=self.refreshing;
 CGFloat h=[self.content desiredHeight];NSSize size=NSMakeSize(304,h);self.popover.contentSize=size; // Preserve AppKit’s content origin and the native popover insets.
 [self.content setNeedsLayout:YES];[self.content layoutSubtreeIfNeeded];self.refreshButton.enabled=!self.refreshing&&!self.demo;[self.content setNeedsDisplay:YES];
}
-(void)closePopover { if(self.popover.shown)[self.popover performClose:nil]; }
-(void)otherAppActivated:(NSNotification *)n {
 NSRunningApplication *other=n.userInfo[NSWorkspaceApplicationKey];if(other&&other.processIdentifier!=NSProcessInfo.processInfo.processIdentifier)[self closePopover];
 [self render];
}
-(void)stopPopoverMonitors {
 if(self.globalClickMonitor){[NSEvent removeMonitor:self.globalClickMonitor];self.globalClickMonitor=nil;}
 if(self.localEventMonitor){[NSEvent removeMonitor:self.localEventMonitor];self.localEventMonitor=nil;}
}
-(void)popoverDidClose:(NSNotification *)notification {[self stopPopoverMonitors];}
-(void)startPopoverMonitors {
 [self stopPopoverMonitors];__weak typeof(self) weakSelf=self;
 // A status-menu accessory app is not necessarily the active app. NSPopover's transient mode
 // alone may not dismiss when another app or the desktop receives a click. Monitor only mouse
 // button-down events globally; no global keyboard monitor or Accessibility permission needed.
 self.globalClickMonitor=[NSEvent addGlobalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown|NSEventMaskRightMouseDown|NSEventMaskOtherMouseDown) handler:^(NSEvent *event){dispatch_async(dispatch_get_main_queue(),^{[weakSelf closePopover];});}];
 self.localEventMonitor=[NSEvent addLocalMonitorForEventsMatchingMask:(NSEventMaskKeyDown|NSEventMaskLeftMouseDown|NSEventMaskRightMouseDown|NSEventMaskOtherMouseDown) handler:^NSEvent *(NSEvent *event){
  AppDelegate *selfRef=weakSelf;if(!selfRef||!selfRef.popover.shown)return event;
  if(event.type==NSEventTypeKeyDown){if(event.keyCode==53){[selfRef closePopover];return nil;}return event;}
  if(event.window!=selfRef.content.window&&event.window!=selfRef.item.button.window)[selfRef closePopover];return event;
 }];
}
-(void)openPopover { if(!self.item.button.window)return;
 // Keep the system popover material and semantic text in the same appearance, independent of wallpaper/menu-bar tint.
 self.popover.appearance=NSApp.effectiveAppearance;self.content.appearance=NSApp.effectiveAppearance;[self render];[self.popover showRelativeToRect:self.item.button.bounds ofView:self.item.button preferredEdge:NSRectEdgeMinY];[self startPopoverMonitors]; }

-(void)toggle:(id)sender{if(NSApp.currentEvent.type==NSEventTypeRightMouseUp){[self closePopover];[self showMenu];return;}if(self.popover.shown){[self.popover performClose:nil];return;}[self openPopover];if(!self.lastSuccess||[NSDate.date timeIntervalSinceDate:self.lastSuccess]>300)[self refresh];}
-(NSMenu *)menu {NSMenu *m=[NSMenu new];[m addItemWithTitle:@"立即刷新" action:@selector(refreshClicked:) keyEquivalent:@""];NSMenuItem *login=[m addItemWithTitle:@"登录时启动" action:@selector(login:) keyEquivalent:@""];login.state=SMAppService.mainAppService.status==SMAppServiceStatusEnabled?NSControlStateValueOn:NSControlStateValueOff;[m addItem:NSMenuItem.separatorItem];[m addItemWithTitle:@"退出 Codex Pace" action:@selector(quit:) keyEquivalent:@"q"];for(NSMenuItem *item in m.itemArray)item.target=self;return m;}
-(void)showMenu{NSMenu *m=[self menu];[m popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:self.item.button];}
-(void)optionsClicked:(id)sender{NSMenu *m=[self menu];[m popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,self.optionsButton.bounds.size.height) inView:self.optionsButton];}
-(void)login:(id)sender {NSError *err=nil;SMAppService *s=SMAppService.mainAppService;BOOL ok=s.status==SMAppServiceStatusEnabled?[s unregisterAndReturnError:&err]:[s registerAndReturnError:&err];if(!ok||s.status==SMAppServiceStatusRequiresApproval){NSAlert *a=[NSAlert new];a.messageText=@"登录启动设置";a.informativeText=@"请在系统设置 → 通用 → 登录项中确认 Codex Pace。";[a addButtonWithTitle:@"知道了"];[a runModal];}}
-(void)quit:(id)sender{[NSApp terminate:nil];}
-(void)applicationWillTerminate:(NSNotification *)n{[self stopPopoverMonitors];[self.pollTimer invalidate];[self.displayTimer invalidate];[NSStatusBar.systemStatusBar removeStatusItem:self.item];[[NSWorkspace sharedWorkspace].notificationCenter removeObserver:self];}
@end

int main(int argc,const char *argv[]){@autoreleasepool{
 NSArray *args=NSProcessInfo.processInfo.arguments;
 if([args containsObject:@"--check"]){NSString *cli=PaceFindCLI();NSError *err=nil;NSDictionary *r=cli?PaceReadCLI(cli,&err):nil;NSArray *qs=r?PaceParse(r):@[];if(!qs.count){fprintf(stderr,"%s\n",(err.localizedDescription?:@"未获取额度").UTF8String);return 1;}double now=NSDate.date.timeIntervalSince1970;for(PaceQuota *q in qs)printf("%s: used %.0f%%, elapsed %s%%, reset %s, status %s\n",q.name.UTF8String,q.used,Pct([q elapsed:now],NO).UTF8String,ResetDate(q.resetsAt).UTF8String,PaceStatus(q,now).UTF8String);return 0;}
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];AppDelegate *delegate=[AppDelegate new];delegate.demo=[args containsObject:@"--demo"];delegate.smoke=[args containsObject:@"--smoke"];NSApp.delegate=delegate;[NSApp run];
 }return 0;}
