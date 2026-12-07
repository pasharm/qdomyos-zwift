#ifndef IO_UNDER_QT
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <UIKit/UIKit.h>
#include <QDebug>
#include <QColor>
#include "ios/ios_floating_metrics.h"

// Draw the complete text on one line, scaling it to fit rather than truncating it.
static void QZDrawFittedText(NSString *text, CGRect rect, UIFont *font, UIColor *color) {
    if (!text.length || rect.size.width <= 0 || rect.size.height <= 0) return;
    NSString *singleLine = [[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    NSDictionary *attributes = @{NSFontAttributeName:font, NSForegroundColorAttributeName:color};
    CGSize size = [singleLine sizeWithAttributes:attributes];
    if (size.width <= 0 || size.height <= 0) return;
    CGFloat scale = MIN(1.0, MIN(rect.size.width / size.width, rect.size.height / size.height));
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, rect.origin.x + (rect.size.width - size.width * scale) / 2,
                          rect.origin.y + (rect.size.height - size.height * scale) / 2);
    CGContextScaleCTM(ctx, scale, scale);
    [singleLine drawAtPoint:CGPointZero withAttributes:attributes];
    CGContextRestoreGState(ctx);
}

// TEMP-LOG: T-853 test branch only - the variants of the modern look drawn off screen, from the same metrics and
// with the same grid and font sizes as render(): 0 - as render() (the author), 1 (A) - the theme palette,
// 2 (B) - cards like the home page tiles of the modern look, 3 (C) - B with the page as accent dots.
static UIColor *T853Hex(unsigned rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}
struct T853Palette { const char *name; unsigned bg, surface, surfaceHigh, outline, text, muted, accent; };
static const T853Palette t853Palettes[] = {
    // main.qml themes (dark) and accents.violet - what ui.floatingThemeFragment() gives the Android window
    {"graphite", 0x111318, 0x1B1E24, 0x23272E, 0x3B414B, 0xE4E6EB, 0xA2A8B3, 0xB69DF8},
    {"oled", 0x000000, 0x101215, 0x181B1F, 0x30353C, 0xE6E7EA, 0x9CA2AC, 0xB69DF8},
    {"midnight", 0x0B1220, 0x131C2D, 0x1B2639, 0x35445F, 0xE3E9F4, 0x99A6BE, 0xB69DF8},
};
static void T853Draw(CGContextRef ctx, NSArray<NSArray<NSString *> *> *all, NSString *emptyLabel, int variant, const T853Palette &p) {
    const NSUInteger metricsPerPage = 12;
    const NSUInteger tileCount = MIN(all.count, metricsPerPage);
    const NSUInteger columns = tileCount <= 1 ? 1 : tileCount <= 4 ? 2 : tileCount <= 6 ? 3 : 4;
    const NSUInteger rows = MAX((NSUInteger)1, (tileCount + columns - 1) / columns);
    NSUInteger pages = MAX((NSUInteger)1, (all.count + metricsPerPage - 1) / metricsPerPage);
    NSUInteger page = 0;
    NSArray<NSArray<NSString *> *> *shown = [all subarrayWithRange:NSMakeRange(0, MIN(metricsPerPage, all.count))];
    CGContextTranslateCTM(ctx, 0, 270); CGContextScaleCTM(ctx, 1, -1);
    UIGraphicsPushContext(ctx);
    const bool modern = variant > 0, cards = variant >= 2, dots = variant == 3;
    UIColor *back = !modern ? [UIColor colorWithWhite:0.06 alpha:1] : cards ? T853Hex(p.bg) : T853Hex(p.surface);
    UIColor *label = modern ? T853Hex(p.muted) : UIColor.lightGrayColor;
    UIColor *text = modern ? T853Hex(p.text) : UIColor.whiteColor;
    [back setFill]; UIRectFill(CGRectMake(0, 0, 480, 270));
    const CGFloat frameWidth = 480.0, frameHeight = 270.0, topPadding = 8.0, bottomPadding = 8.0;
    const CGFloat footerHeight = pages > 1 ? 22.0 : 0.0;
    const CGFloat cellWidth = frameWidth / columns;
    const CGFloat cellHeight = (frameHeight - topPadding - bottomPadding - footerHeight) / rows;
    const CGFloat horizontalPadding = 3.0;
    const CGFloat textWidth = cellWidth - 2 * horizontalPadding;
    const CGFloat labelHeight = cellHeight * 0.29, valueHeight = cellHeight * 0.60, gap = cellHeight * 0.03;
    const CGFloat verticalPadding = (cellHeight - labelHeight - valueHeight - gap) / 2.0;
    const CGFloat labelSize = MIN(labelHeight * 0.75, textWidth * 0.30);
    const CGFloat valueSize = MIN(valueHeight * 0.70, textWidth * 0.55);
    UIFont *labelFont = [UIFont systemFontOfSize:labelSize weight:UIFontWeightMedium];
    UIFont *valueFont = [UIFont monospacedDigitSystemFontOfSize:valueSize weight:UIFontWeightBold];
    // cards: 2 px apart (4 between two), corner 12, a 1 px stroke of the text at 0.06 (Home.qml modernCard),
    // the zone bar 4 wide, 6 from the left edge, the text inset by 10 on the left so it clears the bar
    const CGFloat cardGap = 2.0, corner = 12.0, bar = 4.0, barX = 6.0, inset = cards ? 10.0 : 0.0;
    for (NSUInteger i = 0; i < shown.count; ++i) {
        CGFloat cx = (i % columns) * cellWidth, cy = topPadding + (i / columns) * cellHeight;
        const QColor q(QString::fromUtf8(shown[i][2].UTF8String));
        const bool zoned = q.isValid() && shown[i][2].length && ![shown[i][2] isEqualToString:@"white"];
        UIColor *zone = q.isValid() ? [UIColor colorWithRed:q.redF() green:q.greenF() blue:q.blueF() alpha:q.alphaF()] : text;
        if (cards) {
            CGRect card = CGRectInset(CGRectMake(cx, cy, cellWidth, cellHeight), cardGap, cardGap);
            UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:card cornerRadius:corner];
            [T853Hex(p.surface) setFill]; [path fill];
            [[T853Hex(p.text) colorWithAlphaComponent:0.06] setStroke]; path.lineWidth = 1; [path stroke];
            if (zoned) {
                CGFloat h = card.size.height * 0.6;
                [zone setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(card.origin.x + barX, card.origin.y + (card.size.height - h) / 2, bar, h) cornerRadius:bar / 2] fill];
            }
        }
        CGFloat x = cx + horizontalPadding + inset, w = textWidth - inset - (cards ? cardGap * 2 : 0);
        CGFloat y = cy + verticalPadding;
        QZDrawFittedText(shown[i][0], CGRectMake(x, y, w, labelHeight), labelFont, label);
        UIColor *valueColor = !modern ? (q.isValid() ? zone : UIColor.whiteColor) : (zoned ? zone : text);
        QZDrawFittedText(shown[i][1], CGRectMake(x, y + labelHeight + gap, w, valueHeight), valueFont, valueColor);
    }
    UIFont *smallFont = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    if (shown.count == 0) QZDrawFittedText(emptyLabel ?: @"", CGRectMake(10, 110, 460, 30), smallFont, label);
    if (pages > 1) {
        if (dots) {
            const CGFloat d = 7.0, step = 14.0, x0 = 240.0 - (pages - 1) * step / 2.0;
            for (NSUInteger k = 0; k < pages; ++k) {
                [(k == page ? T853Hex(p.accent) : T853Hex(p.outline)) setFill];
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x0 + k * step - d / 2, 270 - 8 - 11 - d / 2, d, d)] fill];
            }
        } else {
            QZDrawFittedText([NSString stringWithFormat:@"%lu / %lu", (unsigned long)page + 1, (unsigned long)pages], CGRectMake(10, 250, 460, 17), smallFont, label);
        }
    }
    UIGraphicsPopContext();
}
static void T853SaveVariants(NSArray<NSArray<NSString *> *> *all, NSString *emptyLabel, NSString *moment) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    for (int v = 0; v <= 3; ++v) {
        for (const T853Palette &p : t853Palettes) {
            if (v == 0 && &p != &t853Palettes[0]) continue;
            CGContextRef ctx = CGBitmapContextCreate(NULL, 480, 270, 8, 0, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
            if (!ctx) continue;
            T853Draw(ctx, all, emptyLabel, v, p);
            CGImageRef image = CGBitmapContextCreateImage(ctx);
            NSString *name = [NSString stringWithFormat:@"t853-var-%@-%c-%s.png", moment, "0ABC"[v], v == 0 ? "author" : p.name];
            BOOL ok = [UIImagePNGRepresentation([UIImage imageWithCGImage:image]) writeToFile:[dir stringByAppendingPathComponent:name] atomically:YES];
            NSLog(@"TEMP-LOG T-853 variant %@ saved %d metrics %lu", name, ok, (unsigned long)all.count);
            CGImageRelease(image); CGContextRelease(ctx);
        }
    }
    CGColorSpaceRelease(space);
    NSLog(@"TEMP-LOG T-853 variants %@ metrics: %@", moment, all);
}

// All AVKit and UIKit operations are performed on the main queue.
API_AVAILABLE(ios(15.0))
@interface QZFloatingMetrics : NSObject <AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate>
@property(nonatomic, strong) AVSampleBufferDisplayLayer *layer;
@property(nonatomic, strong) AVPictureInPictureController *controller;
@property(nonatomic, strong) UIView *preview;
@property(nonatomic, copy) NSArray<NSArray<NSString *> *> *metrics;
@property(nonatomic, copy) NSString *lastFrame;
@property(nonatomic, copy) NSString *emptyLabel;
@property(nonatomic) BOOL pending;
@property(nonatomic) BOOL observing;
+ (instancetype)shared;
- (void)start;
- (void)render;
- (void)scheduleForegroundStart:(NSUInteger)attempt controller:(AVPictureInPictureController *)controller;
- (void)finish;
@end

@implementation QZFloatingMetrics
+ (instancetype)shared {
    static QZFloatingMetrics *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [QZFloatingMetrics new]; });
    return instance;
}
- (void)start {
    qDebug() << "Floating metrics: native start, controller exists" << (self.controller != nil)
             << "supported" << [AVPictureInPictureController isPictureInPictureSupported]
             << "application state" << (int)UIApplication.sharedApplication.applicationState;
    if (self.controller || ![AVPictureInPictureController isPictureInPictureSupported]) return;
    UIWindow *window = nil;
    for (UIWindow *candidate in UIApplication.sharedApplication.windows) {
        if (candidate.isKeyWindow) { window = candidate; break; }
    }
    if (!window) { qWarning() << "Floating metrics: no key window, count" << (int)UIApplication.sharedApplication.windows.count; return; }
    qDebug() << "Floating metrics: key window found" << window.bounds.size.width << window.bounds.size.height;
    NSError *error = nil;
    AVAudioSession *audio = AVAudioSession.sharedInstance;
    if (![audio setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&error] ||
        ![audio setActive:YES error:&error]) {
        qWarning() << "Floating metrics: audio session failed" << error.localizedDescription.UTF8String;
        return;
    }
    qDebug() << "Floating metrics: audio session activated; metric count" << (int)self.metrics.count;
    self.preview = [[UIView alloc] initWithFrame:CGRectMake(8, window.bounds.size.height - 100, 160, 90)];
    self.preview.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleRightMargin;
    self.preview.userInteractionEnabled = NO;
    [window addSubview:self.preview];
    self.layer = [AVSampleBufferDisplayLayer new];
    self.layer.frame = self.preview.bounds;
    self.layer.videoGravity = AVLayerVideoGravityResizeAspect;
    [self.preview.layer addSublayer:self.layer];
    AVPictureInPictureControllerContentSource *source = [[AVPictureInPictureControllerContentSource alloc]
        initWithSampleBufferDisplayLayer:self.layer playbackDelegate:self];
    self.controller = [[AVPictureInPictureController alloc] initWithContentSource:source];
    if (!self.controller) { qWarning() << "Floating metrics: controller creation failed"; [self finish]; return; }
    self.controller.delegate = self;
    self.controller.requiresLinearPlayback = YES;
    self.pending = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    // On iPad the toolbar starts PiP explicitly. Keep AVKit from also starting it during an app switch.
    self.controller.canStartPictureInPictureAutomaticallyFromInline = !self.pending;
    [self render];
    [self.controller addObserver:self forKeyPath:@"pictureInPicturePossible" options:NSKeyValueObservingOptionNew context:NULL];
    self.observing = YES;
    qDebug() << "Floating metrics: controller ready" << (__bridge const void *)self.controller
             << "PiP possible" << self.controller.isPictureInPicturePossible << "layer status" << (int)self.layer.status;
    if (self.pending) {
        qDebug() << "Floating metrics: iPad foreground start scheduled";
        [self scheduleForegroundStart:0 controller:self.controller];
    } else {
        qDebug() << "Floating metrics: iPhone armed for automatic start when leaving QZ";
    }
}
- (void)scheduleForegroundStart:(NSUInteger)attempt controller:(AVPictureInPictureController *)controller {
    if (attempt >= 8) {
        if (self.controller == controller && self.pending) {
            self.pending = NO;
            controller.canStartPictureInPictureAutomaticallyFromInline = YES;
            qWarning() << "Floating metrics: foreground PiP unavailable after 8 attempts; armed automatic background start"
                       << (__bridge const void *)controller;
        }
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.controller != controller || !self.pending || controller.isPictureInPictureActive) return;
        qDebug() << "Floating metrics: foreground start check" << (int)attempt + 1
                 << "possible" << controller.isPictureInPicturePossible << "layer status" << (int)self.layer.status
                 << "ready" << self.layer.readyForMoreMediaData;
        if (controller.isPictureInPicturePossible) {
            self.pending = NO;
            qDebug() << "Floating metrics: requesting foreground PiP" << (__bridge const void *)controller;
            [controller startPictureInPicture];
        } else {
            [self scheduleForegroundStart:attempt + 1 controller:controller];
        }
    });
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    Q_UNUSED(change); Q_UNUSED(context);
    if (object == self.controller && [keyPath isEqualToString:@"pictureInPicturePossible"])
        qDebug() << "Floating metrics: PiP possible changed" << self.controller.isPictureInPicturePossible << "pending" << self.pending;
}
- (void)render {
    if (!self.layer) return;
    NSArray<NSArray<NSString *> *> *all = self.metrics ?: @[];
    // Keep pagination independent of the adaptive grid. Use the same layout
    // on every page so that the last (possibly partial) page does not jump.
    const NSUInteger metricsPerPage = 12;
    const NSUInteger tileCount = MIN(all.count, metricsPerPage);
    const NSUInteger columns = tileCount <= 1 ? 1 : tileCount <= 4 ? 2 : tileCount <= 6 ? 3 : 4;
    const NSUInteger rows = MAX((NSUInteger)1, (tileCount + columns - 1) / columns);
    NSUInteger pages = MAX((NSUInteger)1, (all.count + metricsPerPage - 1) / metricsPerPage);
    NSUInteger page = ((NSUInteger)(NSDate.date.timeIntervalSince1970 / 6)) % pages;
    NSUInteger offset = MIN(page * metricsPerPage, all.count);
    NSRange range = NSMakeRange(offset, MIN(metricsPerPage, all.count - offset));
    NSArray<NSArray<NSString *> *> *shown = [all subarrayWithRange:range];
    NSString *signature = [NSString stringWithFormat:@"%@/%lu/%lu/%@", shown, (unsigned long)page, (unsigned long)pages, self.emptyLabel ?: @""];
    if ([signature isEqualToString:self.lastFrame] && self.layer.status != AVQueuedSampleBufferRenderingStatusFailed) return;
    CVPixelBufferRef pixel = NULL;
    NSDictionary *attrs = @{(id)kCVPixelBufferCGImageCompatibilityKey:@YES, (id)kCVPixelBufferCGBitmapContextCompatibilityKey:@YES, (id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    CVReturn pixelStatus = CVPixelBufferCreate(kCFAllocatorDefault, 480, 270, kCVPixelFormatType_32BGRA, (__bridge CFDictionaryRef)attrs, &pixel);
    if (pixelStatus != kCVReturnSuccess || !pixel) { qWarning() << "Floating metrics: pixel buffer creation failed" << pixelStatus; return; }
    CVPixelBufferLockBaseAddress(pixel, 0);
    CGColorSpaceRef color = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pixel), 480, 270, 8, CVPixelBufferGetBytesPerRow(pixel), color, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(color);
    if (!ctx) { qWarning() << "Floating metrics: bitmap context creation failed"; CVPixelBufferUnlockBaseAddress(pixel, 0); CVPixelBufferRelease(pixel); return; }
    CGContextTranslateCTM(ctx, 0, 270); CGContextScaleCTM(ctx, 1, -1);
    UIGraphicsPushContext(ctx);
    [[UIColor colorWithWhite:0.06 alpha:1] setFill]; UIRectFill(CGRectMake(0, 0, 480, 270));
    // Fit the selected metrics into the full 16:9 source frame. AVKit
    // scales this frame to the actual PiP window; its minimum size is OS-owned.
    const CGFloat frameWidth = 480.0;
    const CGFloat frameHeight = 270.0;
    const CGFloat topPadding = 8.0;
    const CGFloat bottomPadding = 8.0;
    const CGFloat footerHeight = pages > 1 ? 22.0 : 0.0;
    const CGFloat cellWidth = frameWidth / columns;
    const CGFloat cellHeight = (frameHeight - topPadding - bottomPadding - footerHeight) / rows;
    const CGFloat horizontalPadding = 3.0;
    const CGFloat textWidth = cellWidth - 2 * horizontalPadding;
    const CGFloat labelHeight = cellHeight * 0.29;
    const CGFloat valueHeight = cellHeight * 0.60;
    const CGFloat gap = cellHeight * 0.03;
    const CGFloat verticalPadding = (cellHeight - labelHeight - valueHeight - gap) / 2.0;

    // Base sizes depend only on the layout, not the current metric values.
    // The existing single-line fitting helper still shrinks unusually long text.
    const CGFloat labelSize = MIN(labelHeight * 0.75, textWidth * 0.30);
    const CGFloat valueSize = MIN(valueHeight * 0.70, textWidth * 0.55);
    UIFont *labelFont = [UIFont systemFontOfSize:labelSize weight:UIFontWeightMedium];
    UIFont *valueFont = [UIFont monospacedDigitSystemFontOfSize:valueSize weight:UIFontWeightBold];
    for (NSUInteger i = 0; i < shown.count; ++i) {
        CGFloat x = (i % columns) * cellWidth + horizontalPadding;
        CGFloat y = topPadding + (i / columns) * cellHeight + verticalPadding;
        QZDrawFittedText(shown[i][0], CGRectMake(x, y, textWidth, labelHeight), labelFont, UIColor.lightGrayColor);
        // Qt parses the same named and hexadecimal colors used by QML.
        // The PiP always has a dark background, like the original dark QZ tiles.
        const QColor color(QString::fromUtf8(shown[i][2].UTF8String));
        UIColor *valueColor = color.isValid()
            ? [UIColor colorWithRed:color.redF() green:color.greenF() blue:color.blueF() alpha:color.alphaF()]
            : UIColor.whiteColor;
        QZDrawFittedText(shown[i][1], CGRectMake(x, y + labelHeight + gap, textWidth, valueHeight), valueFont, valueColor);
    }
    // Keep the empty state and page indicator at their original nominal size.
    UIFont *smallFont = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    if (shown.count == 0) QZDrawFittedText(self.emptyLabel ?: @"", CGRectMake(10, 110, 460, 30), smallFont, UIColor.lightGrayColor);
    if (pages > 1) QZDrawFittedText([NSString stringWithFormat:@"%lu / %lu", (unsigned long)page + 1, (unsigned long)pages], CGRectMake(10, 250, 460, 17), smallFont, UIColor.lightGrayColor);
    UIGraphicsPopContext();
    // TEMP-LOG: T-853 test branch only - the first 8 drawn frames as PNG in Library/Caches of the container
    {
        static int t853Saved = 0;
        if (t853Saved < 8) {
            CGImageRef t853Image = CGBitmapContextCreateImage(ctx);
            if (t853Image) {
                NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
                NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"t853-pip-%02d.png", t853Saved]];
                BOOL ok = [UIImagePNGRepresentation([UIImage imageWithCGImage:t853Image]) writeToFile:path atomically:YES];
                NSLog(@"TEMP-LOG T-853 pip frame %d saved %d metrics %lu columns %lu rows %lu pages %lu %@", t853Saved, ok,
                      (unsigned long)all.count, (unsigned long)columns, (unsigned long)rows, (unsigned long)pages, path);
                CGImageRelease(t853Image);
                ++t853Saved;
            }
        }
    }
    CGContextRelease(ctx);
    CVPixelBufferUnlockBaseAddress(pixel, 0);
    CMVideoFormatDescriptionRef format = NULL; CMSampleBufferRef sample = NULL;
    OSStatus formatStatus = CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault, pixel, &format);
    if (formatStatus == noErr) {
        CMSampleTimingInfo timing = {kCMTimeInvalid, CMClockGetTime(CMClockGetHostTimeClock()), kCMTimeInvalid};
        OSStatus sampleStatus = CMSampleBufferCreateReadyWithImageBuffer(kCFAllocatorDefault, pixel, format, &timing, &sample);
        if (sampleStatus == noErr) {
            CFArrayRef attachments = CMSampleBufferGetSampleAttachmentsArray(sample, true);
            if (attachments && CFArrayGetCount(attachments)) CFDictionarySetValue((CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments, 0), kCMSampleAttachmentKey_DisplayImmediately, kCFBooleanTrue);
            if (self.layer.status == AVQueuedSampleBufferRenderingStatusFailed) [self.layer flush];
            if (self.layer.readyForMoreMediaData) {
                BOOL firstFrame = self.lastFrame == nil;
                [self.layer enqueueSampleBuffer:sample]; self.lastFrame = signature;
                if (firstFrame) qDebug() << "Floating metrics: first IOSurface frame enqueued, layer status" << (int)self.layer.status;
            } else if (!self.lastFrame) qWarning() << "Floating metrics: layer not ready for first frame";
            CFRelease(sample);
        } else qWarning() << "Floating metrics: sample buffer creation failed" << sampleStatus;
        CFRelease(format);
    }
    else qWarning() << "Floating metrics: format description creation failed" << formatStatus;
    CVPixelBufferRelease(pixel);
}
- (void)finish {
    qDebug() << "Floating metrics: cleanup" << (__bridge const void *)self.controller;
    self.pending = NO;
    self.controller.canStartPictureInPictureAutomaticallyFromInline = NO;
    if (self.observing) { [self.controller removeObserver:self forKeyPath:@"pictureInPicturePossible"]; self.observing = NO; }
    [self.preview removeFromSuperview]; self.preview = nil; self.layer = nil; self.controller = nil; self.lastFrame = nil;
}
- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController *)controller {
    qDebug() << "Floating metrics: PiP will start" << (__bridge const void *)controller;
}
- (void)pictureInPictureControllerWillStopPictureInPicture:(AVPictureInPictureController *)controller {
    qDebug() << "Floating metrics: PiP will stop" << (__bridge const void *)controller;
}
- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)controller {
    qDebug() << "Floating metrics: PiP started" << (__bridge const void *)controller
             << "current" << (self.controller == controller);
    if (self.controller != controller) return;
    self.pending = NO;
    self.preview.alpha = 0.01;
}
- (void)pictureInPictureController:(AVPictureInPictureController *)controller restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))completion { Q_UNUSED(controller); completion(YES); }
- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)controller {
    qDebug() << "Floating metrics: PiP stopped" << (__bridge const void *)controller
             << "current" << (self.controller == controller) << "active" << controller.isPictureInPictureActive;
    if (self.controller == controller) [self finish];
}
- (void)pictureInPictureController:(AVPictureInPictureController *)controller failedToStartPictureInPictureWithError:(NSError *)error {
    qWarning() << "Floating metrics: PiP start failed" << (__bridge const void *)controller
               << "current" << (self.controller == controller) << error.localizedDescription.UTF8String;
    if (self.controller == controller) [self finish];
}
- (void)pictureInPictureController:(AVPictureInPictureController *)controller setPlaying:(BOOL)playing { Q_UNUSED(controller); Q_UNUSED(playing); }
- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)controller { Q_UNUSED(controller); return CMTimeRangeMake(kCMTimeZero, kCMTimePositiveInfinity); }
- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)controller { Q_UNUSED(controller); return NO; }
- (void)pictureInPictureController:(AVPictureInPictureController *)controller didTransitionToRenderSize:(CMVideoDimensions)size { Q_UNUSED(controller); Q_UNUSED(size); }
- (void)pictureInPictureController:(AVPictureInPictureController *)controller skipByInterval:(CMTime)interval completionHandler:(void (^)(void))completion { Q_UNUSED(controller); Q_UNUSED(interval); completion(); }
@end

bool iosFloatingMetrics::supported() {
    if (@available(iOS 15.0, *)) return [AVPictureInPictureController isPictureInPictureSupported];
    return false;
}
void iosFloatingMetrics::start() { if (@available(iOS 15.0, *)) dispatch_async(dispatch_get_main_queue(), ^{ [[QZFloatingMetrics shared] start]; }); }
void iosFloatingMetrics::stop() { if (@available(iOS 15.0, *)) dispatch_async(dispatch_get_main_queue(), ^{ QZFloatingMetrics *pip = [QZFloatingMetrics shared]; if (pip.controller.isPictureInPictureActive) [pip.controller stopPictureInPicture]; else [pip finish]; }); }
bool iosFloatingMetrics::running() { if (@available(iOS 15.0, *)) return [QZFloatingMetrics shared].controller != nil; return false; }
void iosFloatingMetrics::update(const QList<iosFloatingMetrics::Metric> &metrics, const QString &emptyLabel) {
    if (@available(iOS 15.0, *)) {
        NSMutableArray *items = [NSMutableArray arrayWithCapacity:metrics.size()];
        // Include the color in the frame signature as well as the display data:
        // a zone/color change must refresh even when the formatted value is unchanged.
        for (const auto &metric : metrics) {
            [items addObject:@[[NSString stringWithUTF8String:metric.name.toUtf8().constData()],
                               [NSString stringWithUTF8String:metric.value.toUtf8().constData()],
                               [NSString stringWithUTF8String:metric.valueFontColor.toUtf8().constData()]]];
        }
        NSString *emptyText = [NSString stringWithUTF8String:emptyLabel.toUtf8().constData()];
        dispatch_async(dispatch_get_main_queue(), ^{
            [QZFloatingMetrics shared].metrics = items; [QZFloatingMetrics shared].emptyLabel = emptyText; [[QZFloatingMetrics shared] render];
            // TEMP-LOG: T-853 - the variants at the 10th and the 60th update with metrics, the PiP running or not
            static int t853Updates = 0;
            if (items.count) {
                ++t853Updates;
                if (t853Updates == 10) T853SaveVariants(items, emptyText, @"a");
                if (t853Updates == 60) T853SaveVariants(items, emptyText, @"b");
            }
        });
    }
}
#endif
