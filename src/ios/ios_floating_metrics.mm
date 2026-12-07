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

// A colour named as QML names it ("#rrggbb", "red"); the fallback when the name is empty or unknown.
static UIColor *QZColor(NSString *name, UIColor *fallback) {
    const QColor color(QString::fromUtf8(name.UTF8String));
    return color.isValid() ? [UIColor colorWithRed:color.redF() green:color.greenF() blue:color.blueF() alpha:color.alphaF()] : fallback;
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
// Modern look: background, surface, outline, text, muted, accent; empty in the classic look
@property(nonatomic, copy) NSArray<NSString *> *style;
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
    // TEMP-LOG: T-853 test branch only - the simulator has no PiP: draw without the layer too, the frames go to PNG
    // if (!self.layer) return;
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
    // The palette is part of the frame: a change of theme or accent redraws it even with the same values
    NSArray<NSString *> *style = self.style.count == 6 ? self.style : nil;
    NSString *signature = [NSString stringWithFormat:@"%@/%lu/%lu/%@/%@", shown, (unsigned long)page, (unsigned long)pages, self.emptyLabel ?: @"", style ?: @[]];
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
    // Modern look: the dark palette of the theme - the window lies over the video of another app, as the Android
    // floating window does; the metrics on cards like the home page tiles (Home.qml modernCard)
    UIColor *background = style ? QZColor(style[0], UIColor.blackColor) : [UIColor colorWithWhite:0.06 alpha:1];
    UIColor *labelColor = style ? QZColor(style[4], UIColor.lightGrayColor) : UIColor.lightGrayColor;
    UIColor *textColor = style ? QZColor(style[3], UIColor.whiteColor) : UIColor.whiteColor;
    [background setFill]; UIRectFill(CGRectMake(0, 0, 480, 270));
    // Fit the selected metrics into the full 16:9 source frame. AVKit
    // scales this frame to the actual PiP window; its minimum size is OS-owned.
    const CGFloat frameWidth = 480.0;
    const CGFloat frameHeight = 270.0;
    const CGFloat topPadding = 8.0;
    const CGFloat bottomPadding = 8.0;
    const CGFloat footerHeight = pages > 1 ? 22.0 : 0.0;
    const CGFloat cellWidth = frameWidth / columns;
    const CGFloat cellHeight = (frameHeight - topPadding - bottomPadding - footerHeight) / rows;
    // Modern look: the text 12 in from both cell edges, inside the card and clear of the zone bar
    const CGFloat horizontalPadding = style ? 12.0 : 3.0;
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
    // Cards: 2 apart from the cell edge (4 between two), a 1 px stroke of the text at 0.06; the zone bar 4 wide at
    // 5-9 from the cell edge, 3 before the text, as on the home tile. The corner (16 there) and the bar height
    // (all but 18 at each end there) are scaled down for the cells of the 480x270 frame, down to about 75 px high.
    const CGFloat cardGap = 2.0, cardCorner = 12.0, zoneBar = 4.0, zoneBarX = 3.0;
    for (NSUInteger i = 0; i < shown.count; ++i) {
        const CGFloat cellX = (i % columns) * cellWidth;
        const CGFloat cellY = topPadding + (i / columns) * cellHeight;
        CGFloat x = cellX + horizontalPadding;
        CGFloat y = cellY + verticalPadding;
        // Qt parses the same named and hexadecimal colors used by QML.
        // The PiP always has a dark background, like the original dark QZ tiles.
        UIColor *valueColor = QZColor(shown[i][2], textColor);
        if (style) {
            // A zone colour as on a modern home tile: its bar and the value; "white" (no zone) - the text colour
            const bool zoned = QZColor(shown[i][2], nil) && ![shown[i][2] isEqualToString:@"white"];
            if (!zoned) valueColor = textColor;
            const CGRect card = CGRectInset(CGRectMake(cellX, cellY, cellWidth, cellHeight), cardGap, cardGap);
            UIBezierPath *cardPath = [UIBezierPath bezierPathWithRoundedRect:card cornerRadius:cardCorner];
            [QZColor(style[1], background) setFill]; [cardPath fill];
            [[textColor colorWithAlphaComponent:0.06] setStroke]; cardPath.lineWidth = 1; [cardPath stroke];
            if (zoned) {
                const CGFloat barHeight = card.size.height * 0.6;
                [valueColor setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(card.origin.x + zoneBarX, card.origin.y + (card.size.height - barHeight) / 2, zoneBar, barHeight)
                                            cornerRadius:zoneBar / 2] fill];
            }
        }
        QZDrawFittedText(shown[i][0], CGRectMake(x, y, textWidth, labelHeight), labelFont, labelColor);
        QZDrawFittedText(shown[i][1], CGRectMake(x, y + labelHeight + gap, textWidth, valueHeight), valueFont, valueColor);
    }
    // Keep the empty state and page indicator at their original nominal size.
    UIFont *smallFont = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    if (shown.count == 0) QZDrawFittedText(self.emptyLabel ?: @"", CGRectMake(10, 110, 460, 30), smallFont, labelColor);
    if (pages > 1 && style) {
        // Modern look: a dot per page in the footer, the current one in the accent colour
        const CGFloat dot = 7.0, step = 14.0, firstX = 240.0 - (pages - 1) * step / 2.0;
        const CGFloat dotY = frameHeight - bottomPadding - footerHeight / 2.0;
        for (NSUInteger k = 0; k < pages; ++k) {
            [(k == page ? QZColor(style[5], textColor) : QZColor(style[2], labelColor)) setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(firstX + k * step - dot / 2, dotY - dot / 2, dot, dot)] fill];
        }
    } else if (pages > 1) {
        QZDrawFittedText([NSString stringWithFormat:@"%lu / %lu", (unsigned long)page + 1, (unsigned long)pages], CGRectMake(10, 250, 460, 17), smallFont, UIColor.lightGrayColor);
    }
    UIGraphicsPopContext();
    // TEMP-LOG: T-853 test branch only - the 10th and 20th drawn frame and the first frame of each page (2+ pages)
    // as PNG in Library/Caches of the container: t853-head-f10.png, t853-head-f20.png, t853-head-p0.png, ...
    {
        static int t853Frames = 0;
        static NSMutableSet<NSNumber *> *t853Pages = nil;
        if (!t853Pages) t853Pages = [NSMutableSet new];
        ++t853Frames;
        NSString *name = nil;
        if (pages > 1 && ![t853Pages containsObject:@(page)]) { [t853Pages addObject:@(page)]; name = [NSString stringWithFormat:@"t853-head-p%lu.png", (unsigned long)page]; }
        else if (pages == 1 && (t853Frames == 10 || t853Frames == 20)) name = [NSString stringWithFormat:@"t853-head-f%d.png", t853Frames];
        if (name) {
            CGImageRef t853Image = CGBitmapContextCreateImage(ctx);
            if (t853Image) {
                NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
                NSString *path = [dir stringByAppendingPathComponent:name];
                BOOL ok = [UIImagePNGRepresentation([UIImage imageWithCGImage:t853Image]) writeToFile:path atomically:YES];
                NSLog(@"TEMP-LOG T-853 head frame %@ saved %d metrics %lu columns %lu rows %lu pages %lu style %lu", name, ok,
                      (unsigned long)all.count, (unsigned long)columns, (unsigned long)rows, (unsigned long)pages, (unsigned long)style.count);
                CGImageRelease(t853Image);
            }
        }
    }
    CGContextRelease(ctx);
    // TEMP-LOG: T-853 test branch only - no layer (the simulator): the frame is not enqueued
    if (!self.layer) { CVPixelBufferUnlockBaseAddress(pixel, 0); CVPixelBufferRelease(pixel); return; }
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
void iosFloatingMetrics::update(const QList<iosFloatingMetrics::Metric> &metrics, const QString &emptyLabel, const iosFloatingMetrics::Style &style) {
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
        NSArray<NSString *> *palette = nil;
        if (!style.surface.isEmpty()) {
            NSMutableArray<NSString *> *colors = [NSMutableArray arrayWithCapacity:6];
            for (const QString &color : {style.background, style.surface, style.outline, style.text, style.muted, style.accent})
                [colors addObject:[NSString stringWithUTF8String:color.toUtf8().constData()]];
            palette = colors;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ QZFloatingMetrics *pip = [QZFloatingMetrics shared]; pip.metrics = items; pip.emptyLabel = emptyText; pip.style = palette; [pip render]; });
    }
}
#endif
