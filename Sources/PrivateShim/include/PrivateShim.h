// PrivateShim.h — the ONLY place HiDPI Lite touches private Apple APIs.
//
// Everything here is undocumented and may change in a future macOS release.
// If HiDPI Lite breaks after a macOS update, start looking here.
//
// Sources:
//  - CGVirtualDisplay* class declarations: adapted from sammcj/force-hidpi
//    (MIT, Copyright (c) 2026 Sam McLeod; see THIRD_PARTY_LICENSE-force-hidpi.txt),
//    which in turn follows the reverse-engineered headers used by DisplayLink,
//    Chromium (ui/display/mac/test/virtual_display_mac_util.mm) and others.
//  - SLSSetDisplayColorSpace: SkyLight private function, resolved at runtime
//    with dlsym so a missing symbol degrades gracefully instead of crashing.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// One resolution a virtual display offers. width/height are in POINTS; when the
/// display has hiDPI=1 macOS also offers it at 2x pixels (the "Retina" variant).
@interface CGVirtualDisplayMode : NSObject
@property (readonly, nonatomic) unsigned int width;
@property (readonly, nonatomic) unsigned int height;
@property (readonly, nonatomic) double refreshRate;
- (instancetype)initWithWidth:(unsigned int)w height:(unsigned int)h refreshRate:(double)hz;
@end

/// Identity and limits of a virtual display (what macOS thinks the "monitor" is).
@interface CGVirtualDisplayDescriptor : NSObject
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int serialNumber;
@property (retain, nonatomic) NSString *name;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int maxPixelsWide;   // largest backing store allowed
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGPoint redPrimary;
@property (nonatomic) CGPoint greenPrimary;
@property (nonatomic) CGPoint bluePrimary;
@property (nonatomic) CGPoint whitePoint;
@property (retain, nonatomic, nullable) dispatch_queue_t queue;
@property (copy, nonatomic, nullable) void (^terminationHandler)(id, id);
@end

/// The list of modes a virtual display offers, and whether Retina (2x) variants exist.
@interface CGVirtualDisplaySettings : NSObject
@property (retain, nonatomic) NSArray<CGVirtualDisplayMode *> *modes;
@property (nonatomic) unsigned int hiDPI;
@end

/// A software-only display. It exists exactly as long as this object is alive
/// (and the process that created it is running).
@interface CGVirtualDisplay : NSObject
@property (readonly, nonatomic) unsigned int displayID;
- (nullable instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)desc;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

/// Copies the colour profile of one display onto another (used so the virtual
/// display renders with the Acer's own colour profile). Returns 0 on success,
/// -1 if the private function is unavailable on this macOS version.
int32_t HDLSetDisplayColorSpace(CGDirectDisplayID display, CGColorSpaceRef space);

NS_ASSUME_NONNULL_END
