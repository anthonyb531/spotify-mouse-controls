#import <Foundation/Foundation.h>
#import <IOKit/hid/IOHIDLib.h>
#import <IOKit/hidsystem/IOHIDLib.h>
#include <stdio.h>
#include <time.h>

extern void send_spotify_command(bool next);

static dispatch_queue_t command_queue;
static NSMutableDictionary *profiles;
static NSMutableDictionary *last_pan;
static NSMutableSet *pressed;
static NSMutableDictionary *samples;
static NSMutableDictionary *sample_models;
static bool learning;
static bool dry_run;
static const unsigned long long default_gap = 625;

static bool is_pan(uint32_t page, uint32_t usage, bool relative)
{
    return relative && page == 0x0c && usage == 0x0238;
}

static NSString *model_key(IOHIDDeviceRef device)
{
    NSNumber *vendor = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDVendorIDKey));
    NSNumber *product = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDProductIDKey));
    NSString *transport = (__bridge NSString *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDTransportKey));
    NSString *name = (__bridge NSString *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDProductKey));
    if (vendor == nil || product == nil) {
        return nil;
    }
    return [NSString stringWithFormat:@"%@/%@/%@/%@", vendor, product, transport ?: @"", name ?: @""];
}

static NSDictionary *hp_profile(IOHIDDeviceRef device)
{
    static NSDictionary *profile;
    NSNumber *vendor = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDVendorIDKey));
    NSNumber *product = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDProductIDKey));
    if (vendor.unsignedIntValue != 0x03f0 || product.unsignedIntValue != 0x934a) {
        return nil;
    }
    if (profile == nil) {
        profile = @{@"right": @"pan/2/1", @"left": @"pan/2/-1", @"gapMs": @(default_gap)};
    }
    return profile;
}

static NSString *profile_file(void)
{
    return [NSHomeDirectory() stringByAppendingPathComponent:
        @"Library/Application Support/Spotify Mouse Controls/Profiles.plist"];
}

static void trigger(bool next)
{
    if (dry_run) {
        puts(next ? "Wheel: next track" : "Wheel: previous track");
        return;
    }
    dispatch_async(command_queue, ^{
        @autoreleasepool {
            send_spotify_command(next);
        }
    });
}

static void input(void *context, IOReturn result, void *sender, IOHIDValueRef value)
{
    if (result != kIOReturnSuccess || IOHIDValueGetLength(value) > (CFIndex)sizeof(CFIndex)) {
        return;
    }
    @autoreleasepool {
        IOHIDElementRef element = IOHIDValueGetElement(value);
        uint32_t page = IOHIDElementGetUsagePage(element);
        uint32_t usage = IOHIDElementGetUsage(element);
        uint32_t report = IOHIDElementGetReportID(element);
        bool relative = IOHIDElementIsRelative(element);
        bool pan = is_pan(page, usage, relative);
        if (!pan && (relative || page != 9 || usage < 4)) {
            return;
        }

        IOHIDDeviceRef device = IOHIDElementGetDevice(element);
        if (device == NULL ||
            IOHIDDeviceGetProperty(device, CFSTR(kIOHIDBuiltInKey)) == kCFBooleanTrue) {
            return;
        }
        CFIndex delta = IOHIDValueGetIntegerValue(value);
        if (pan && delta == 0) {
            return;
        }
        NSString *model = model_key(device);
        if (model == nil) {
            return;
        }

        uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000;
        NSString *signal = pan
            ? [NSString stringWithFormat:@"pan/%u/%d", report, delta > 0 ? 1 : -1]
            : [NSString stringWithFormat:@"button/%u/%u", report, usage];
        if (learning) {
            if (samples != nil && delta != 0) {
                NSString *sample_key = [NSString stringWithFormat:@"%p:%@", device, signal];
                if (samples[sample_key] == nil) {
                    samples[sample_key] = [NSMutableArray array];
                    sample_models[sample_key] = @[model, signal, [NSString stringWithFormat:@"%p", device]];
                }
                [samples[sample_key] addObject:@(now)];
            }
            return;
        }

        NSDictionary *profile = profiles[model];
        if (![profile isKindOfClass:NSDictionary.class] ||
            ![profile[@"gapMs"] isKindOfClass:NSNumber.class]) {
            profile = hp_profile(device);
        }
        bool next = [signal isEqualToString:profile[@"right"]];
        if (!next && ![signal isEqualToString:profile[@"left"]]) {
            return;
        }

        NSString *device_key = [NSString stringWithFormat:@"%p", device];
        if (pan) {
            NSArray *last = last_pan[device_key];
            last_pan[device_key] = @[signal, @(now)];
            if ([signal isEqualToString:last.firstObject] &&
                now - [last.lastObject unsignedLongLongValue] < [profile[@"gapMs"] unsignedLongLongValue]) {
                return;
            }
        } else {
            NSString *key = [NSString stringWithFormat:@"%@:%@", device_key, signal];
            if (delta == 0) {
                [pressed removeObject:key];
                return;
            }
            if ([pressed containsObject:key]) {
                return;
            }
            [pressed addObject:key];
        }
        trigger(next);
    }
}

static void removed(void *context, IOReturn result, void *sender, IOHIDDeviceRef device)
{
    @autoreleasepool {
        NSString *device_key = [NSString stringWithFormat:@"%p", device];
        [last_pan removeObjectForKey:device_key];
        NSString *prefix = [device_key stringByAppendingString:@":"];
        for (NSString *key in pressed.allObjects) {
            if ([key hasPrefix:prefix]) {
                [pressed removeObject:key];
            }
        }
    }
}

static NSArray *capture(const char *direction, unsigned long long *gap)
{
    printf("Press Return, then hold the wheel %s for four seconds. Use only that mouse.\n",
           direction);
    int ch;
    do {
        ch = getchar();
    } while (ch != '\n' && ch != EOF);
    if (ch == EOF) {
        return nil;
    }

    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
    samples = [NSMutableDictionary dictionary];
    sample_models = [NSMutableDictionary dictionary];
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 6, false);
    NSMutableArray *horizontal = [NSMutableArray array];
    for (NSString *key in samples) {
        if ([sample_models[key][1] hasPrefix:@"pan/"]) {
            [horizontal addObject:key];
        }
    }
    NSArray *candidates = horizontal.count ? horizontal : samples.allKeys;
    NSString *key = candidates.count == 1 ? candidates.firstObject : nil;
    if (key == nil) {
        fputs("Expected one tilt signal. Check that the wheel tilt is set to horizontal scroll or a mouse button.\n",
              stderr);
        return nil;
    }

    NSNumber *previous = nil;
    for (NSNumber *time in samples[key]) {
        unsigned long long interval = time.unsignedLongLongValue - previous.unsignedLongLongValue;
        if (previous != nil && interval + 125 > *gap) {
            *gap = MIN(interval + 125, 6000);
        }
        previous = time;
    }
    NSArray *selected = sample_models[key];
    samples = nil;
    sample_models = nil;
    return selected;
}

static int configure(void)
{
    unsigned long long gap = default_gap;
    NSArray *right = capture("RIGHT", &gap);
    if (right == nil) {
        return 1;
    }
    NSArray *left = capture("LEFT", &gap);
    if (left == nil || ![right[2] isEqual:left[2]] || [right[1] isEqual:left[1]]) {
        fputs("Expected different right and left signals from the same mouse. No profile saved.\n",
              stderr);
        return 1;
    }
    profiles[right[0]] = @{@"right": right[1], @"left": left[1], @"gapMs": @(gap)};
    NSString *path = profile_file();
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                                  withIntermediateDirectories:YES attributes:nil error:&error] ||
        ![profiles writeToURL:[NSURL fileURLWithPath:path] error:&error]) {
        fprintf(stderr, "Could not save the profile: %s\n", error.localizedDescription.UTF8String);
        return 1;
    }
    printf("Saved %s. Restart the helper to use this profile.\n", [right[0] UTF8String]);
    return 0;
}

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IOLBF, 0);
        learning = argc == 2 && strcmp(argv[1], "--learn") == 0;
        dry_run = argc == 2 && strcmp(argv[1], "--dry-run") == 0;
        if (argc != 1 && !learning && !dry_run) {
            fprintf(stderr, "Usage: %s [--learn | --dry-run]\n", argv[0]);
            return 2;
        }
        profiles = [[NSDictionary dictionaryWithContentsOfFile:profile_file()] mutableCopy]
            ?: [NSMutableDictionary dictionary];
        last_pan = [NSMutableDictionary dictionary];
        pressed = [NSMutableSet set];
        command_queue = dispatch_queue_create("com.anthonybaetens.spotify-mouse.commands",
                                               DISPATCH_QUEUE_SERIAL);

        IOHIDManagerRef manager = IOHIDManagerCreate(NULL, kIOHIDOptionsTypeNone);
        IOHIDManagerSetDeviceMatching(manager, (__bridge CFDictionaryRef)@{
            @kIOHIDDeviceUsagePageKey: @1,
            @kIOHIDDeviceUsageKey: @2,
        });
        IOHIDManagerSetInputValueMatchingMultiple(manager, (__bridge CFArrayRef)@[
            @{@kIOHIDElementUsagePageKey: @0x0c, @kIOHIDElementUsageKey: @0x0238},
            @{@kIOHIDElementUsagePageKey: @9},
        ]);
        IOHIDManagerRegisterInputValueCallback(manager, input, NULL);
        IOHIDManagerRegisterDeviceRemovalCallback(manager, removed, NULL);
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        IOReturn status = IOHIDManagerOpen(manager, kIOHIDOptionsTypeNone);
        if (status != kIOReturnSuccess) {
            fprintf(stderr, "Could not open mouse input (0x%08x). Check Input Monitoring.\n", status);
            if (IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted) {
                IOHIDRequestAccess(kIOHIDRequestTypeListenEvent);
            }
            CFRelease(manager);
            return 1;
        }
        if (learning) {
            int result = configure();
            CFRelease(manager);
            return result;
        }
        puts("Listening for configured mouse wheel tilts.");
        CFRunLoopRun();
        CFRelease(manager);
        return 0;
    }
}
