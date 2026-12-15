#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#include <stdio.h>

void send_spotify_command(bool next)
{
    NSArray<NSRunningApplication *> *apps =
        [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.spotify.client"];
    NSRunningApplication *spotify = apps.firstObject;
    if (spotify == nil || spotify.terminated) {
        fprintf(stderr, "Spotify is closed. Ignoring wheel tilt.\n");
        return;
    }

    pid_t pid = spotify.processIdentifier;
    AEAddressDesc target = {typeNull, NULL};
    AppleEvent event = {typeNull, NULL};
    AppleEvent reply = {typeNull, NULL};
    AEEventID command = next ? 'Next' : 'Prev';
    OSStatus status = AECreateDesc(typeKernelProcessID, &pid, sizeof(pid), &target);
    if (status == noErr) {
        status = AEDeterminePermissionToAutomateTarget(&target, 'spfy', command, true);
    }
    if (status == noErr) {
        status = AECreateAppleEvent('spfy', command, &target, kAutoGenerateReturnID,
                                    kAnyTransactionID, &event);
    }
    if (status == noErr) {
        status = AESendMessage(&event, &reply, kAEWaitReply | kAENeverInteract, 120);
    }
    if (status == noErr) {
        SInt32 spotify_error;
        if (AEGetParamPtr(&reply, keyErrorNumber, typeSInt32, NULL, &spotify_error,
                          sizeof(spotify_error), NULL) == noErr) {
            status = spotify_error;
        }
    }

    const char *action = next ? "next track" : "previous track";
    if (status == noErr) {
        fprintf(stdout, "Spotify: %s\n", action);
    } else {
        fprintf(stderr, "Spotify: %s failed (Apple Events error %d)\n", action, (int)status);
    }
    AEDisposeDesc(&reply);
    AEDisposeDesc(&event);
    AEDisposeDesc(&target);
    fflush(stdout);
}
