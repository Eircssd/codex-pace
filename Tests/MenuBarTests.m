#import <Cocoa/Cocoa.h>
#import "PaceMenuBar.h"
#define OK(c) do { if(!(c)){fprintf(stderr,"FAIL %s:%d: %s\n",__FILE__,__LINE__,#c);return 1;} } while(0)
static NSData *Render(NSImage *image) {
    NSInteger w=(NSInteger)image.size.width*2,h=(NSInteger)image.size.height*2;
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
    CGContextClearRect(ctx,CGRectMake(0,0,w,h));
    CGContextScaleCTM(ctx,2,2);
    [image drawInRect:NSMakeRect(0,0,image.size.width,image.size.height) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [NSGraphicsContext restoreGraphicsState];
    return [NSData dataWithBytes:rep.bitmapData length:rep.bytesPerRow*h];
}
int main(void) {@autoreleasepool {
    NSString *s=@"30/18.1%";
    NSImage *base=PaceMenuBarImage(s,@"unknown");
    OK(base.isTemplate && base.size.width>0 && base.size.height>0);
    NSMutableArray *masks=[NSMutableArray array];
    for(NSString *status in @[@"green",@"orange",@"red"]) {
        NSImage *image=PaceMenuBarImage(s,status);
        OK(image.isTemplate && image.size.width==base.size.width && image.size.height==base.size.height);
        NSData *bytes=Render(image); OK(bytes.length>0); [masks addObject:bytes];
    }
    OK([masks[0] isEqual:masks[1]] && [masks[1] isEqual:masks[2]] && [masks[0] isEqual:Render(base)]);
    // The title image itself does not depend on a light or dark appearance.
    __block NSData *light=nil,*dark=nil;
    [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{light=Render(PaceMenuBarImage(s,@"orange"));}];
    [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{dark=Render(PaceMenuBarImage(s,@"orange"));}];
    OK([light isEqual:dark]);
    OK(PaceMenuBarImage(@"~30/18.1%",@"unknown").isTemplate);
    OK(PaceMenuBarImage(@"—/—%",@"unknown").isTemplate);
    puts("PASS: native template, identical light/dark masks, numeric-only identical status masks, stale and missing values"); return 0;
}}
