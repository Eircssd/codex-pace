#import "PaceMenuBar.h"
#import <math.h>

NSImage *PaceMenuBarImage(NSString *text, NSString *status) {
    NSDictionary *attrs = @{NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightSemibold], NSForegroundColorAttributeName:NSColor.blackColor};
    NSSize textSize = [text sizeWithAttributes:attrs];
    NSSize size = NSMakeSize(ceil(textSize.width), ceil(textSize.height));
    NSImage *image = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [text drawAtPoint:NSMakePoint(0,(NSHeight(rect)-textSize.height)/2) withAttributes:attrs];
        return YES;
    }];
    // Native status items automatically choose readable foreground colors for
    // their own display and wallpaper, and dim on an inactive display.
    image.template = YES;
    return image;
}
