// Test only (T-851): what VoiceOver gets from QZ on iOS, measured in the simulator without VoiceOver (report of the
// tester in PR 4645 of 07.12, build 2.22 (1766) = this commit). Loaded into the app by
// SIMCTL_CHILD_DYLD_INSERT_LIBRARIES (main.yml). Based on .github/t781_scroll.m of T-781 and t782_a11y_notify.m.
//
// Always, from the start (stderr, one line each, UTC time):
//   "A11YNOTIFY <t> <number> <name> arg=<nil | element <ptr> '<label>' y=<y> | '<text>'>" - every
//     UIAccessibilityPostNotification of the app (ScreenChanged sends VoiceOver to the first element of the screen)
//   "A11YHK <t> request share=<n> read=<n>" and "A11YHK <t> answer success=<0|1> error='<text>'" - the HealthKit
//     authorization request (the "Santé" sheet of the report) and its answer
//   "A11YVC <t> present <presented class> by <presenter class> window=<ptr>", "A11YVC <t> dismiss <class>",
//   "A11YVC <t> root window=<ptr> <old class> -> <new class>", "A11YVC <t> key window=<ptr>" - what could take a
//     sheet off the screen: a dismiss, a new root view controller, another key window
// On request: the walk (.github/ios_t851.py) writes one command into <app data>/tmp/t851_req.txt; once a second
// the library reads it, removes it, runs it on the main thread and ends with "A11YDONE <t> <command>":
//   scroll <up|down|next|previous> <label>  -> "A11YSCROLL <t> dir= label= found= y= scroll=<YES|NO|->" and 2 s later
//                                              "A11YSCROLL <t> after ... y=<y>"
//   activate <label>                       -> "A11YACT <t> label= found= y= h= activate=<YES|NO|->" (the double tap of
//                                              VoiceOver: NO - VoiceOver taps the middle of the frame instead)
//   dump <tag>                              -> "A11YELEM <t> <tag> <i> <ptr> y=<y> h=<h> traits=<hex> label='<label>'"
//                                              for each element of the tree in its order, "A11YDUMP <t> <tag> n=<n>
//                                              screen_h=<h> below=<n> above=<n>", "A11YXFORM <t> <tag> window=<ptr>
//                                              root=<class> sublayer_ty=<ty>" (the shift of the view by the keyboard),
//                                              and "A11YVIEW <t> <tag> <depth> <class> <ptr> y=<y> h=<h> ae=<0|1>
//                                              n=<accessibility elements>" for the views (WKWebView: is it in the tree?)
//   responder <tag>                         -> "A11YRESP <t> <tag> <class | none> ae=<0|1> traits=<hex> textinput=<0|1>"
//   resign <tag>                            -> resignFirstResponder of the first responder (the keyboard down without
//                                              idb ui key, which turns the simulator to the hardware keyboard)
//   mark <tag>                              -> only the A11YDONE line: a boundary in the notification lines
// A label ending with "*" - the labels starting with the rest ("Nickname: <text>").
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <sys/time.h>
#include <time.h>

static void t851_log(NSString *tag, NSString *text)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    struct tm t;
    gmtime_r(&tv.tv_sec, &t);
    fprintf(stderr, "%s %02d:%02d:%02d.%03d %s\n", [tag UTF8String], t.tm_hour, t.tm_min, t.tm_sec,
            (int)(tv.tv_usec / 1000), [text UTF8String]);
    fflush(stderr);
}

static NSString *t851_one_line(NSString *s)
{
    if (s == nil)
        return @"";
    return [[s stringByReplacingOccurrencesOfString:@"\n" withString:@" | "]
        stringByReplacingOccurrencesOfString:@"'" withString:@"`"];
}

// ---------- notifications ----------

static void t851_post(UIAccessibilityNotifications n, id arg)
{
    const char *name = "other";
    if (n == UIAccessibilityScreenChangedNotification)
        name = "ScreenChanged";
    else if (n == UIAccessibilityLayoutChangedNotification)
        name = "LayoutChanged";
    else if (n == UIAccessibilityAnnouncementNotification)
        name = "Announcement";
    else if (n == UIAccessibilityPageScrolledNotification)
        name = "PageScrolled";
    NSString *what;
    if (arg == nil)
        what = @"nil";
    else if ([arg isKindOfClass:[NSString class]])
        what = [NSString stringWithFormat:@"'%@'", t851_one_line(arg)];
    else if ([arg respondsToSelector:@selector(accessibilityLabel)])
        what = [NSString stringWithFormat:@"element %p '%@' y=%.1f", arg, t851_one_line([arg accessibilityLabel]),
                                          [arg respondsToSelector:@selector(accessibilityFrame)]
                                              ? [arg accessibilityFrame].origin.y
                                              : 0];
    else
        what = [NSString stringWithFormat:@"%@ %p", NSStringFromClass([arg class]), arg];
    t851_log(@"A11YNOTIFY", [NSString stringWithFormat:@"%u %s arg=%@", (unsigned)n, name, what]);
    // the interposing library itself is not interposed: this is the call of UIKit
    UIAccessibilityPostNotification(n, arg);
}

__attribute__((used)) static struct {
    const void *replacement;
    const void *replacee;
} t851_interpose[] __attribute__((section("__DATA,__interpose"))) = {
    {(const void *)(unsigned long)&t851_post, (const void *)(unsigned long)&UIAccessibilityPostNotification},
};

// ---------- HealthKit and view controllers ----------

static IMP t851_orig_hk, t851_orig_present, t851_orig_dismiss, t851_orig_root, t851_orig_key;

static void t851_hk(id self, SEL _cmd, NSSet *share, NSSet *read, void (^completion)(BOOL, NSError *))
{
    t851_log(@"A11YHK", [NSString stringWithFormat:@"request share=%lu read=%lu", (unsigned long)share.count,
                                                    (unsigned long)read.count]);
    void (^wrapped)(BOOL, NSError *) = ^(BOOL success, NSError *error) {
        t851_log(@"A11YHK", [NSString stringWithFormat:@"answer success=%d error='%@'", success ? 1 : 0,
                                                        t851_one_line(error.localizedDescription)]);
        if (completion)
            completion(success, error);
    };
    ((void (*)(id, SEL, NSSet *, NSSet *, id))t851_orig_hk)(self, _cmd, share, read, wrapped);
}

static void t851_present(UIViewController *self, SEL _cmd, UIViewController *vc, BOOL animated, void (^done)(void))
{
    t851_log(@"A11YVC", [NSString stringWithFormat:@"present %@ by %@ window=%p", NSStringFromClass([vc class]),
                                                    NSStringFromClass([self class]), self.viewIfLoaded.window]);
    ((void (*)(id, SEL, id, BOOL, id))t851_orig_present)(self, _cmd, vc, animated, done);
}

static void t851_dismiss(UIViewController *self, SEL _cmd, BOOL animated, void (^done)(void))
{
    t851_log(@"A11YVC", [NSString stringWithFormat:@"dismiss %@ (presented %@)", NSStringFromClass([self class]),
                                                    NSStringFromClass([self.presentedViewController class])]);
    ((void (*)(id, SEL, BOOL, id))t851_orig_dismiss)(self, _cmd, animated, done);
}

static void t851_root(UIWindow *self, SEL _cmd, UIViewController *vc)
{
    t851_log(@"A11YVC", [NSString stringWithFormat:@"root window=%p %@ -> %@", self,
                                                    NSStringFromClass([self.rootViewController class]),
                                                    NSStringFromClass([vc class])]);
    ((void (*)(id, SEL, id))t851_orig_root)(self, _cmd, vc);
}

static void t851_key(UIWindow *self, SEL _cmd)
{
    t851_log(@"A11YVC", [NSString stringWithFormat:@"key window=%p root=%@", self,
                                                    NSStringFromClass([self.rootViewController class])]);
    ((void (*)(id, SEL))t851_orig_key)(self, _cmd);
}

static void t851_swizzle(Class c, NSString *sel, IMP imp, IMP *orig)
{
    Method m = c ? class_getInstanceMethod(c, NSSelectorFromString(sel)) : NULL;
    if (m == NULL) {
        t851_log(@"A11YVC", [NSString stringWithFormat:@"!! no method %@ of %@", sel, c ? NSStringFromClass(c) : @"-"]);
        return;
    }
    *orig = method_setImplementation(m, imp);
}

// ---------- the tree ----------

static BOOL t851_match(NSString *text, NSString *label)
{
    if (text == nil)
        return NO;
    if ([label hasSuffix:@"*"])
        return [text hasPrefix:[label substringToIndex:label.length - 1]];
    return [text isEqualToString:label];
}

// the elements under node in the order VoiceOver reads them (accessibilityElements, or the count and index of the
// container), the subviews after them - as .github/t781_scroll.m
static void t851_collect(id node, NSMutableArray *out, int depth)
{
    if (node == nil || depth > 80)
        return;
    if ([node isAccessibilityElement] && [out indexOfObjectIdenticalTo:node] == NSNotFound)
        [out addObject:node];
    NSArray *children = nil;
    if ([node respondsToSelector:@selector(accessibilityElements)])
        children = [node accessibilityElements];
    if (children.count > 0) {
        for (id child in children)
            t851_collect(child, out, depth + 1);
    } else {
        NSInteger n = [node accessibilityElementCount];
        if (n != NSNotFound && n > 0 && n < 100000) {
            for (NSInteger i = 0; i < n; ++i)
                t851_collect([node accessibilityElementAtIndex:i], out, depth + 1);
        }
    }
    if ([node isKindOfClass:[UIView class]]) {
        for (UIView *sub in [(UIView *)node subviews])
            t851_collect(sub, out, depth + 1);
    }
}

static NSArray *t851_windows(void)
{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].windows;
#pragma clang diagnostic pop
}

static NSMutableArray *t851_all(void)
{
    NSMutableArray *all = [NSMutableArray array];
    for (UIWindow *w in t851_windows())
        t851_collect(w, all, 0);
    return all;
}

static NSMutableArray *t851_find(NSString *label)
{
    NSMutableArray *found = [NSMutableArray array];
    for (id e in t851_all())
        if (t851_match([e accessibilityLabel], label))
            [found addObject:e];
    return found;
}

static int t851_view_lines;

static void t851_views(NSString *tag, UIView *v, int depth)
{
    if (v == nil || depth > 14 || t851_view_lines > 400)
        return;
    NSString *cls = NSStringFromClass([v class]);
    // the keyboard windows have hundreds of views: only their top
    BOOL keyboard = [cls rangeOfString:@"Keyboard"].location != NSNotFound
                    || [cls rangeOfString:@"Remote"].location != NSNotFound;
    NSInteger n = [v accessibilityElementCount];
    t851_view_lines++;
    t851_log(@"A11YVIEW", [NSString stringWithFormat:@"%@ %d %@ %p y=%.1f h=%.1f ae=%d hidden=%d n=%ld", tag, depth,
                                                      cls, v, [v convertRect:v.bounds toView:nil].origin.y,
                                                      v.bounds.size.height, [v isAccessibilityElement] ? 1 : 0,
                                                      v.accessibilityElementsHidden ? 1 : 0,
                                                      (long)(n == NSNotFound ? -1 : n)]);
    if (keyboard)
        return;
    for (UIView *sub in v.subviews)
        t851_views(tag, sub, depth + 1);
}

static void t851_dump(NSString *tag)
{
    CGFloat h = [UIScreen mainScreen].bounds.size.height;
    NSArray *all = t851_all();
    int below = 0, above = 0, i = 0;
    for (id e in all) {
        CGRect fr = [e accessibilityFrame];
        if (fr.origin.y >= h)
            below++;
        if (fr.origin.y + fr.size.height <= 0)
            above++;
        t851_log(@"A11YELEM", [NSString stringWithFormat:@"%@ %d %p y=%.1f h=%.1f traits=0x%llx label='%@'", tag, i++,
                                                          e, fr.origin.y, fr.size.height,
                                                          (unsigned long long)[e accessibilityTraits],
                                                          t851_one_line([e accessibilityLabel])]);
    }
    t851_log(@"A11YDUMP", [NSString stringWithFormat:@"%@ n=%lu screen_h=%.0f below=%d above=%d", tag,
                                                      (unsigned long)all.count, h, below, above]);
    t851_view_lines = 0;
    for (UIWindow *w in t851_windows()) {
        UIView *root = w.rootViewController.viewIfLoaded;
        t851_log(@"A11YXFORM", [NSString stringWithFormat:@"%@ window=%p key=%d root=%@ sublayer_ty=%.1f", tag, w,
                                                           w.isKeyWindow ? 1 : 0,
                                                           NSStringFromClass([w.rootViewController class]),
                                                           root ? root.layer.sublayerTransform.m42 : 0]);
        t851_views(tag, w, 0);
    }
}

// ---------- the first responder ----------

static __weak id t851_first;

@interface UIResponder (T851)
- (void)t851_iAmFirst:(id)sender;
@end

@implementation UIResponder (T851)
- (void)t851_iAmFirst:(id)sender
{
    t851_first = self;
}
@end

static void t851_responder(NSString *tag)
{
    t851_first = nil;
    [[UIApplication sharedApplication] sendAction:@selector(t851_iAmFirst:) to:nil from:nil forEvent:nil];
    id r = t851_first;
    if (r == nil) {
        t851_log(@"A11YRESP", [NSString stringWithFormat:@"%@ none", tag]);
        return;
    }
    t851_log(@"A11YRESP", [NSString stringWithFormat:@"%@ %@ ae=%d traits=0x%llx textinput=%d", tag,
                                                      NSStringFromClass([r class]), [r isAccessibilityElement] ? 1 : 0,
                                                      (unsigned long long)[r accessibilityTraits],
                                                      [r conformsToProtocol:@protocol(UITextInput)] ? 1 : 0]);
}

// ---------- requests ----------

static BOOL t851_direction(NSString *name, UIAccessibilityScrollDirection *direction)
{
    NSDictionary *map = @{
        @"up" : @(UIAccessibilityScrollDirectionUp),
        @"down" : @(UIAccessibilityScrollDirectionDown),
        @"next" : @(UIAccessibilityScrollDirectionNext),
        @"previous" : @(UIAccessibilityScrollDirectionPrevious),
    };
    NSNumber *n = map[name];
    if (n == nil)
        return NO;
    *direction = (UIAccessibilityScrollDirection)n.integerValue;
    return YES;
}

static void t851_run(NSString *request)
{
    NSRange space = [request rangeOfString:@" "];
    NSString *cmd = space.location == NSNotFound ? request : [request substringToIndex:space.location];
    NSString *rest = space.location == NSNotFound ? @"" : [request substringFromIndex:space.location + 1];
    if ([cmd isEqualToString:@"scroll"]) {
        NSRange sp = [rest rangeOfString:@" "];
        NSString *dir = sp.location == NSNotFound ? rest : [rest substringToIndex:sp.location];
        NSString *label = sp.location == NSNotFound ? @"" : [rest substringFromIndex:sp.location + 1];
        UIAccessibilityScrollDirection direction;
        NSMutableArray *found = t851_find(label);
        NSString *result = @"-";
        CGFloat y = 0;
        if (found.count > 0 && t851_direction(dir, &direction)) {
            y = [found[0] accessibilityFrame].origin.y;
            result = [found[0] accessibilityScroll:direction] ? @"YES" : @"NO";
        }
        t851_log(@"A11YSCROLL", [NSString stringWithFormat:@"dir=%@ label='%@' found=%lu y=%.1f scroll=%@", dir, label,
                                                            (unsigned long)found.count, y, result]);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            NSMutableArray *again = t851_find(label);
            NSString *after = again.count > 0
                                  ? [NSString stringWithFormat:@"%.1f", [again[0] accessibilityFrame].origin.y]
                                  : @"-";
            t851_log(@"A11YSCROLL", [NSString stringWithFormat:@"after dir=%@ label='%@' y=%@", dir, label, after]);
            t851_log(@"A11YDONE", request);
        });
        return;
    }
    if ([cmd isEqualToString:@"activate"]) {
        NSMutableArray *found = t851_find(rest);
        NSString *result = @"-";
        CGRect fr = CGRectZero;
        if (found.count > 0) {
            fr = [found[0] accessibilityFrame];
            result = [found[0] accessibilityActivate] ? @"YES" : @"NO";
        }
        t851_log(@"A11YACT", [NSString stringWithFormat:@"label='%@' found=%lu y=%.1f h=%.1f activate=%@", rest,
                                                         (unsigned long)found.count, fr.origin.y, fr.size.height,
                                                         result]);
    } else if ([cmd isEqualToString:@"dump"]) {
        t851_dump(rest);
    } else if ([cmd isEqualToString:@"responder"]) {
        t851_responder(rest);
    } else if ([cmd isEqualToString:@"resign"]) {
        [[UIApplication sharedApplication] sendAction:@selector(resignFirstResponder) to:nil from:nil forEvent:nil];
    } else if (![cmd isEqualToString:@"mark"]) {
        t851_log(@"A11YDONE", [NSString stringWithFormat:@"!! unknown command '%@'", cmd]);
    }
    t851_log(@"A11YDONE", request);
}

static void t851_poll(void)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"t851_req.txt"];
    NSString *request = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (request != nil) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        t851_run([request stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ t851_poll(); });
}

__attribute__((constructor)) static void t851_loaded(void)
{
    // the classes of all images are registered before the initializers run: HealthKit of the app is there
    t851_swizzle(objc_getClass("HKHealthStore"), @"requestAuthorizationToShareTypes:readTypes:completion:",
                 (IMP)t851_hk, &t851_orig_hk);
    t851_swizzle([UIViewController class], @"presentViewController:animated:completion:", (IMP)t851_present,
                 &t851_orig_present);
    t851_swizzle([UIViewController class], @"dismissViewControllerAnimated:completion:", (IMP)t851_dismiss,
                 &t851_orig_dismiss);
    t851_swizzle([UIWindow class], @"setRootViewController:", (IMP)t851_root, &t851_orig_root);
    t851_swizzle([UIWindow class], @"makeKeyWindow", (IMP)t851_key, &t851_orig_key);
    t851_log(@"A11YDONE", [NSString stringWithFormat:@"loaded, requests in %@", NSTemporaryDirectory()]);
    dispatch_async(dispatch_get_main_queue(), ^{ t851_poll(); });
}
