#import <Cocoa/Cocoa.h>
NS_ASSUME_NONNULL_BEGIN
// The image is a monochrome alpha mask, allowing macOS to own menu-bar tint.
// Intentionally identical for every status; status colors live in the details panel.
NSImage *PaceMenuBarImage(NSString *text, NSString *status);
NS_ASSUME_NONNULL_END
