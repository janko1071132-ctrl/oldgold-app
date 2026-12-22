// What macOS 12 has and macOS 11 lacks, for the apps that OldGold unlocks. AppUnlocker puts it next to a program
// that needs it, and MachOPatcher points the missing symbols here. macOS 12 and newer use their own versions.
#include <CoreText/CoreText.h>
#include <CoreVideo/CoreVideo.h>
#include <Security/Security.h>
#include <mach/mach.h>
#pragma clang diagnostic ignored "-Wavailability"
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

const mach_port_t kIOMainPortDefault = MACH_PORT_NULL;

CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) {
    CFIndex count = SecTrustGetCertificateCount(trust);
    if (count == 0) return NULL;
    CFMutableArrayRef chain = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0; i < count; i++) CFArrayAppendValue(chain, SecTrustGetCertificateAtIndex(trust, i));
    return chain;
}

CFTypeRef CVBufferCopyAttachment(CVBufferRef buffer, CFStringRef key, CVAttachmentMode *mode) {
    CFTypeRef value = CVBufferGetAttachment(buffer, key, mode);
    return value ? CFRetain(value) : NULL;
}
Boolean CVBufferHasAttachment(CVBufferRef buffer, CFStringRef key) { return CVBufferGetAttachment(buffer, key, NULL) != NULL; }
Boolean CVIsCompressedPixelFormatAvailable(OSType format) { return false; }
CFArrayRef CTFontCopyVariationAxesInternal(CTFontRef font) { return CTFontCopyVariationAxes(font); }

// Names of options. macOS 11 does not know them, but reading them must not crash.
const CFStringRef kCVImageBufferAmbientViewingEnvironmentKey = CFSTR("AmbientViewingEnvironment");
const CFStringRef kVTEncodeFrameOptionKey_BaseFrameQP = CFSTR("BaseFrameQP");
const CFStringRef kVTProfileLevel_HEVC_Main42210_AutoLevel = CFSTR("HEVC_Main42210_AutoLevel");
const CFStringRef ASAuthorizationPublicKeyCredentialAttestationKindNone = CFSTR("none");
const CFStringRef ASAuthorizationPublicKeyCredentialUserVerificationPreferenceDiscouraged = CFSTR("discouraged");
const CFStringRef ASAuthorizationPublicKeyCredentialUserVerificationPreferencePreferred = CFSTR("preferred");
const CFStringRef ASAuthorizationPublicKeyCredentialUserVerificationPreferenceRequired = CFSTR("required");
