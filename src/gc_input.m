// Controllers through Apple's GameController framework, for the standalone (non-Steam) client.
//
// Drop-in replacement for steam_input.c: same functions (steam_input.h), same 28-byte engine state (pads.h). macOS reads
// the controller with its own drivers (Xbox, DualShock 4, DualSense, Switch Pro, MFi); this module turns the
// extended-gamepad profile into the engine state. No Steam needed. Rumble is not sent (si_rumble does nothing).
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#include <os/lock.h>
#include <stdatomic.h>
#include <string.h>

#import "log.h"
#include "steam_input.h"

enum { T_GENERIC = 4, T_XBOX = 3, T_PS4 = 5, T_SWITCH_PRO = 10, T_PS5 = 13 };

static os_unfair_lock gc_lock = OS_UNFAIR_LOCK_INIT;
static GCController *pads[SI_MAX];  // guarded by gc_lock; a controller keeps its slot (and pointer) while connected
static uint16_t prev_bits[SI_MAX];  // game thread only
static _Atomic uint64_t presses;
static _Atomic int started;         // 0 not started, 1 observers installed

static int type_of(GCController *c) {
    NSString *cat = c.productCategory ?: @"", *name = c.vendorName ?: @"";
    NSString *both = [[NSString stringWithFormat:@"%@ %@", cat, name] lowercaseString];
    if ([both containsString:@"dualsense"]) return T_PS5;
    if ([both containsString:@"dualshock"]) return T_PS4;
    if ([both containsString:@"xbox"]) return T_XBOX;
    if ([both containsString:@"switch"]) return T_SWITCH_PRO;
    return T_GENERIC;
}

static void add_pad(GCController *c) {
    if (!c.extendedGamepad) return;  // only full gamepads
    os_unfair_lock_lock(&gc_lock);
    int free_slot = -1;
    bool known = false;
    for (int i = 0; i < SI_MAX; i++) {
        if (pads[i] == c) known = true;
        else if (!pads[i] && free_slot < 0) free_slot = i;
    }
    if (!known && free_slot >= 0) pads[free_slot] = c;
    os_unfair_lock_unlock(&gc_lock);
}

static void remove_pad(GCController *c) {
    os_unfair_lock_lock(&gc_lock);
    for (int i = 0; i < SI_MAX; i++) if (pads[i] == c) pads[i] = nil;
    os_unfair_lock_unlock(&gc_lock);
}

static void start(void) {
    int expected = 0;
    if (!atomic_compare_exchange_strong(&started, &expected, 1)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:GCControllerDidConnectNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) { add_pad(n.object); }];
        [nc addObserverForName:GCControllerDidDisconnectNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) { remove_pad(n.object); }];
        for (GCController *c in GCController.controllers) add_pad(c);
        pg_log("gamecontroller: started (%lu controller%s at start)", (unsigned long)GCController.controllers.count,
               GCController.controllers.count == 1 ? "" : "s");
    });
}

static float clamp1(float v) { return v > 1 ? 1 : v < -1 ? -1 : v; }

int si_poll(si_pad_t *out, int max) {
    start();
    GCController *snap[SI_MAX];
    os_unfair_lock_lock(&gc_lock);
    for (int i = 0; i < SI_MAX; i++) snap[i] = pads[i];
    os_unfair_lock_unlock(&gc_lock);
    int n = 0;
    for (int i = 0; i < SI_MAX && n < max; i++) {
        GCController *c = snap[i];
        if (!c) { prev_bits[i] = 0; continue; }
        GCExtendedGamepad *g = c.extendedGamepad;
        if (!g) continue;
        si_pad_t *p = &out[n++];
        memset(p, 0, sizeof *p);
        p->handle = (uint64_t)(uintptr_t)(__bridge void *)c;
        p->steam_type = type_of(c);
        uint8_t b0 = 0, b1 = 0;
        if (g.dpad.up.pressed) b0 |= 0x01;
        if (g.dpad.down.pressed) b0 |= 0x02;
        if (g.dpad.left.pressed) b0 |= 0x04;
        if (g.dpad.right.pressed) b0 |= 0x08;
        if (g.buttonMenu.pressed) b0 |= 0x10;
        if (g.buttonOptions.pressed) b0 |= 0x20;
        if (g.leftThumbstickButton.pressed) b0 |= 0x40;
        if (g.rightThumbstickButton.pressed) b0 |= 0x80;
        if (g.leftShoulder.pressed) b1 |= 0x01;
        if (g.rightShoulder.pressed) b1 |= 0x02;
        if (g.buttonA.pressed) b1 |= 0x04;
        if (g.buttonB.pressed) b1 |= 0x08;
        if (g.buttonX.pressed) b1 |= 0x10;
        if (g.buttonY.pressed) b1 |= 0x20;
        const float lt = clamp1(g.leftTrigger.value), rt = clamp1(g.rightTrigger.value);
        if (lt >= 30.0f / 255) b1 |= 0x40;
        if (rt >= 30.0f / 255) b1 |= 0x80;
        p->state[0] = b0;
        p->state[1] = b1;
        const float f[6] = {clamp1(g.leftThumbstick.xAxis.value), clamp1(g.leftThumbstick.yAxis.value),
                            clamp1(g.rightThumbstick.xAxis.value), clamp1(g.rightThumbstick.yAxis.value), lt, rt};
        memcpy(p->state + 4, f, sizeof f);
        const uint16_t bits = (uint16_t)(b0 | b1 << 8), down = bits & (uint16_t)~prev_bits[i];
        if (down) atomic_fetch_add(&presses, (uint64_t)__builtin_popcount(down));
        prev_bits[i] = bits;
    }
    return n;
}

const char *si_type_name(int t) {
    switch (t) {
    case T_XBOX: return "Xbox";
    case T_PS4: return "DualShock 4";
    case T_PS5: return "DualSense";
    case T_SWITCH_PRO: return "Switch Pro Controller";
    default: return "generic gamepad";
    }
}
bool si_type_playstation(int t) { return t == T_PS4 || t == T_PS5; }
bool si_type_has_light(int t) { return t == T_PS4 || t == T_PS5; }

void si_set_light(uint64_t handle, uint8_t r, uint8_t g, uint8_t b) {
    GCController *c = nil;
    os_unfair_lock_lock(&gc_lock);
    for (int i = 0; i < SI_MAX; i++) if ((uint64_t)(uintptr_t)(__bridge void *)pads[i] == handle) c = pads[i];
    os_unfair_lock_unlock(&gc_lock);
    if (c.light) c.light.color = [[GCColor alloc] initWithRed:r / 255.0f green:g / 255.0f blue:b / 255.0f];
}

void si_rumble(uint64_t handle, uint16_t left, uint16_t right) {  // not sent in the standalone build
    (void)handle; (void)left; (void)right;
}

uint64_t si_presses(void) { return atomic_load(&presses); }
