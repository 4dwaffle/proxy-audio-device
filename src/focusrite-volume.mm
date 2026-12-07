#import <Foundation/Foundation.h>
#include <CoreAudio/CoreAudio.h>
#include <unistd.h>
#include <vector>
#include <stdexcept>
#include <cstdio>
#include <cmath>

static AudioObjectPropertyAddress address(UInt32 selector, UInt32 scope = kAudioObjectPropertyScopeGlobal, UInt32 element = 0) {
    return {selector, scope, element};
}
static void check(OSStatus status, const char *operation) {
    if (status) throw std::runtime_error(std::string(operation) + " failed: " + std::to_string(status));
}
template<class T> static T get(AudioObjectID device, UInt32 selector, UInt32 scope = kAudioObjectPropertyScopeGlobal, UInt32 element = 0) {
    auto p = address(selector, scope, element); T value{}; UInt32 size = sizeof(value);
    check(AudioObjectGetPropertyData(device, &p, 0, nullptr, &size, &value), "Read audio property");
    return value;
}
template<class T> static void set(AudioObjectID device, UInt32 selector, T value, UInt32 scope = kAudioObjectPropertyScopeGlobal, UInt32 element = 0) {
    auto p = address(selector, scope, element);
    check(AudioObjectSetPropertyData(device, &p, 0, nullptr, sizeof(value), &value), "Write audio property");
}
static NSString *stringProperty(AudioObjectID device, UInt32 selector) {
    return CFBridgingRelease(get<CFStringRef>(device, selector));
}
static AudioObjectID lookup(CFStringRef uid, UInt32 selector) {
    auto p = address(selector); AudioObjectID result = 0; UInt32 size = sizeof(result);
    check(AudioObjectGetPropertyData(kAudioObjectSystemObject, &p, sizeof(uid), &uid, &size, &result), "Find audio device");
    return result;
}
static std::vector<AudioObjectID> devices() {
    auto p = address(kAudioHardwarePropertyDevices); UInt32 size = 0;
    check(AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &p, 0, nullptr, &size), "List devices");
    std::vector<AudioObjectID> result(size / sizeof(AudioObjectID));
    check(AudioObjectGetPropertyData(kAudioObjectSystemObject, &p, 0, nullptr, &size, result.data()), "List devices");
    result.resize(size / sizeof(AudioObjectID)); return result;
}
static AudioObjectID scarlett() {
    std::vector<AudioObjectID> matches;
    for (auto id : devices()) {
        NSString *name = stringProperty(id, kAudioObjectPropertyName);
        NSString *uid = stringProperty(id, kAudioDevicePropertyDeviceUID);
        if ([name localizedCaseInsensitiveContainsString:@"Scarlett 4i4"] && ![uid isEqualToString:@"ProxyAudioDevice_UID"])
            matches.push_back(id);
    }
    if (matches.size() != 1) throw std::runtime_error("Connect exactly one Scarlett 4i4 before configuring.");
    return matches[0];
}
static AudioObjectID proxy() {
    auto id = lookup(CFSTR("ProxyAudioDevice_UID"), kAudioHardwarePropertyTranslateUIDToDevice);
    if (!id) throw std::runtime_error("Driver not loaded. Install it and restart CoreAudio first.");
    return id;
}
static AudioObjectID waitForProxy(unsigned attempts = 100) {
    for (unsigned i = 0; i < attempts; ++i) {
        try { return proxy(); } catch (const std::exception &) { usleep(100000); }
    }
    throw std::runtime_error("Driver did not finish applying its configuration. "
                             "Check `status` and try again.");
}
static bool waitForName(AudioObjectID id, NSString *expected, unsigned attempts = 50) {
    for (unsigned i = 0; i < attempts; ++i) {
        if ([stringProperty(id, kAudioObjectPropertyName) isEqualToString:expected]) return true;
        usleep(100000);
    }
    return false;
}
static void configure(AudioObjectID box, NSString *value) {
    set(box, kAudioObjectPropertyName, (__bridge CFStringRef)value);
}
static void volume(AudioObjectID id, Float32 value) {
    for (UInt32 channel : {1u, 2u}) set(id, kAudioDevicePropertyVolumeScalar, value, kAudioObjectPropertyScopeOutput, channel);
}
static void status() {
    auto current = get<AudioObjectID>(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice);
    for (auto id : devices()) {
        NSString *name = stringProperty(id, kAudioObjectPropertyName);
        NSString *uid = stringProperty(id, kAudioDevicePropertyDeviceUID);
        printf("%s %u: %s [%s]\n", id == current ? "*" : " ", id,
               name ? name.UTF8String : "(unknown)",
               uid ? uid.UTF8String : "(unknown)");
    }
}
int main(int argc, const char *argv[]) {
    @autoreleasepool { try {
        std::string command = argc > 1 ? argv[1] : "status";
        if (command == "status") { status(); return 0; }
        if (command == "configure") {
            auto target = scarlett();
            auto box = lookup(CFSTR("ProxyAudioBox_UID"), kAudioHardwarePropertyTranslateUIDToBox);
            if (!box) throw std::runtime_error("Proxy driver is not installed or loaded.");
            set(box, kAudioObjectPropertyIdentify, (SInt32)getpid());
            configure(box, [@"outputDevice=" stringByAppendingString:stringProperty(target, kAudioDevicePropertyDeviceUID)]);
            configure(box, @"deviceName=Scarlett 4i4 — System Volume");
            configure(box, @"outputDeviceBufferFrameSize=512");
            configure(box, @"outputDeviceActiveCondition=1");
            configure(box, @"outputDeviceHideWhenUnavailable=1");
            // Configuration changes are applied asynchronously on the driver's
            // audio queue; wait for the device to exist instead of assuming it
            // appeared by the time a fixed sleep ended.
            auto id = waitForProxy();
            waitForName(id, @"Scarlett 4i4 — System Volume");
            // The device name is set synchronously, while the output-device
            // switch is queued. Allow the queue to finish before selecting the
            // device as default.
            usleep(500000);
            volume(id, 0.5f);
            set(id, kAudioDevicePropertyMute, UInt32(0), kAudioObjectPropertyScopeOutput);
            set(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, id);
            puts("Enabled Scarlett system volume at 50%. Sound effects and input selection are unchanged.");
            status(); return 0;
        }
        if (command == "disable") {
            try {
                auto id = proxy();
                volume(id, 1.0f);
                set(id, kAudioDevicePropertyMute, UInt32(0), kAudioObjectPropertyScopeOutput);
            } catch (const std::exception &) {
                // The driver may already be gone; returning to the hardware
                // device is still useful.
            }
            set(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, scarlett());
            puts("Playback now goes directly to the Scarlett."); return 0;
        }
        if (command == "verify") {
            auto id = proxy();
            for (UInt32 channel : {1u, 2u}) {
                auto p = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, channel);
                Boolean writable = false;
                check(AudioObjectIsPropertySettable(id, &p, &writable), "Check volume control");
                if (!writable) throw std::runtime_error("Volume control is not writable.");
                printf("Channel %u volume: %.3f (writable)\n", channel, get<Float32>(id, p.mSelector, p.mScope, channel));
            }
            auto p = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput);
            Boolean writable = false;
            check(AudioObjectIsPropertySettable(id, &p, &writable), "Check mute control");
            if (!writable) throw std::runtime_error("Mute control is not writable.");
            printf("Mute: %u (writable)\n", get<UInt32>(id, p.mSelector, p.mScope));
            printf("Sample rate: %.0f Hz\n", get<Float64>(id, kAudioDevicePropertyNominalSampleRate));
            if (get<AudioObjectID>(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice) != id)
                throw std::runtime_error("Proxy is not the default output.");
            puts("Native volume and mute properties verified on the default output."); return 0;
        }
        fprintf(stderr, "Usage: %s [status|configure|verify|disable]\n", argv[0]); return 2;
    } catch (const std::exception &error) { fprintf(stderr, "%s\n", error.what()); return 1; } }
}
