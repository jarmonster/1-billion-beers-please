// Mac only. Loaded into the hidden copies of local co-op (scripts/local/shell.gd, DYLD_INSERT_LIBRARIES): they stay in the background, have no
// Dock icon, never take the focus or the mouse from the window everybody looks at, and are not put to sleep by macOS. The same trick as tasks/quiet/quiet.m.
// Build: tasks/local/hide.sh -> data/local/hide.dylib
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import <Carbon/Carbon.h>
static CGError q_assoc(boolean_t c) { return kCGErrorSuccess; }
static CGError q_warp(CGPoint p) { return kCGErrorSuccess; }
static CGError q_hide(CGDirectDisplayID d) { return kCGErrorSuccess; }
static OSStatus q_type(const ProcessSerialNumber *p, ProcessApplicationTransformState t) { return noErr; }
#define INTERPOSE(n, o) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a; const void *b; } i_##o = { (const void *)n, (const void *)o };
INTERPOSE(q_assoc, CGAssociateMouseAndMouseCursorPosition)
INTERPOSE(q_warp, CGWarpMouseCursorPosition)
INTERPOSE(q_hide, CGDisplayHideCursor)
static void put(Class c, SEL s, id block) { Method m = class_getInstanceMethod(c, s); if (m) class_replaceMethod(c, s, imp_implementationWithBlock(block), method_getTypeEncoding(m)); }
INTERPOSE(q_type, TransformProcessType)
static id awake;   // no App Nap: macOS slows down programs without a visible window (12 instead of 30 pictures a second)
__attribute__((constructor)) static void quiet(void) {
	awake = [[NSProcessInfo processInfo] beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep | NSActivityLatencyCritical reason:@"shows its picture in another window"];
	Class a = [NSApplication class], w = [NSWindow class];
	put(a, @selector(activateIgnoringOtherApps:), ^(id s, BOOL f) {});
	put(a, NSSelectorFromString(@"activate"), ^(id s) {});
	SEL pol = @selector(setActivationPolicy:);
	BOOL (*old)(id, SEL, NSInteger) = (void *)class_getMethodImplementation(a, pol);
	put(a, pol, ^BOOL(id s, NSInteger p) { return old(s, pol, NSApplicationActivationPolicyAccessory); });
	put([NSRunningApplication class], @selector(activateWithOptions:), ^BOOL(id s, NSUInteger o) { return YES; });
	void (^show)(NSWindow *) = ^(NSWindow *n) { n.alphaValue = 0.01; n.ignoresMouseEvents = YES; [n orderFrontRegardless]; };
	put(w, @selector(makeKeyAndOrderFront:), ^(NSWindow *n, id x) { show(n); });
	put(w, @selector(orderFront:), ^(NSWindow *n, id x) { show(n); });
	put(w, @selector(makeKeyWindow), ^(NSWindow *n) {});
	// Godot turns this off again on every frame (process_events): an invisible window that swallows the user's clicks
	void (*through)(id, SEL, BOOL) = (void *)class_getMethodImplementation(w, @selector(setIgnoresMouseEvents:));
	put(w, @selector(setIgnoresMouseEvents:), ^(NSWindow *n, BOOL f) { through(n, @selector(setIgnoresMouseEvents:), YES); });
}
