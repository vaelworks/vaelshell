#pragma once
/* Minimal CoreFoundation declarations for cross-compiling the Blood
 * darwin keychain shim on Linux hosts (zig ships no macOS SDK headers).
 * Covers only the symbols eng/build-target.sh needs at link time; see
 * eng/darwin-sdk/lib/libCoreFoundation.tbd. If MACOS_SDK_DIR is set,
 * build-target.sh uses the real SDK instead of these stubs. */
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
typedef long CFIndex;
typedef unsigned long CFOptionFlags;
typedef unsigned int CFStringEncoding;
typedef const void *CFTypeRef;
typedef const void *CFStringRef;
typedef const void *CFDataRef;
typedef const void *CFDictionaryRef;
typedef void *CFMutableDictionaryRef;
typedef const void *CFArrayRef;
typedef const void *CFAllocatorRef;
typedef unsigned long CFTypeID;
typedef struct { CFIndex location; CFIndex length; } CFRange;
static inline CFRange CFRangeMake(CFIndex l, CFIndex n){ CFRange r; r.location=l; r.length=n; return r; }
extern CFAllocatorRef kCFAllocatorDefault;
extern CFTypeRef kCFBooleanTrue;
extern const void *kCFTypeDictionaryKeyCallBacks;
extern const void *kCFTypeDictionaryValueCallBacks;
#define kCFStringEncodingUTF8 ((CFStringEncoding)0x08000100u)
#define kCFNotFound ((CFIndex)-1)
typedef struct CFAllocatorContext {
  CFIndex version; void *info;
  const void *(*retain)(const void *);
  void (*release)(const void *);
  CFStringRef (*copyDescription)(const void *);
  void *(*allocate)(CFIndex, CFOptionFlags, void *);
  void *(*reallocate)(void *, CFIndex, CFOptionFlags, void *);
  void (*deallocate)(void *, void *);
  CFIndex (*preferredSize)(CFIndex, CFOptionFlags, void *);
} CFAllocatorContext;
CFAllocatorRef CFAllocatorCreate(CFAllocatorRef a, CFAllocatorContext *c);
void CFRelease(CFTypeRef);
CFTypeID CFGetTypeID(CFTypeRef);
CFTypeID CFStringGetTypeID(void);
CFTypeID CFDataGetTypeID(void);
CFTypeID CFDictionaryGetTypeID(void);
CFTypeID CFArrayGetTypeID(void);
CFStringRef CFStringCreateWithBytes(CFAllocatorRef, const uint8_t *, CFIndex, CFStringEncoding, int);
CFIndex CFStringGetLength(CFStringRef);
CFIndex CFStringGetMaximumSizeForEncoding(CFIndex, CFStringEncoding);
int CFStringGetBytes(CFStringRef, CFRange, CFStringEncoding, uint8_t, int, uint8_t *, CFIndex, CFIndex *);
CFDataRef CFDataCreateWithBytesNoCopy(CFAllocatorRef, const uint8_t *, CFIndex, CFAllocatorRef);
const uint8_t *CFDataGetBytePtr(CFDataRef);
CFIndex CFDataGetLength(CFDataRef);
CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef, CFIndex, const void *, const void *);
void CFDictionarySetValue(CFMutableDictionaryRef, const void *, const void *);
const void *CFDictionaryGetValue(CFDictionaryRef, const void *);
CFIndex CFArrayGetCount(CFArrayRef);
const void *CFArrayGetValueAtIndex(CFArrayRef, CFIndex);
/* Real CFSTR() yields a constant CFString; a cast of the C string would
 * be misinterpreted by CoreFoundation at runtime. Build a real CFString
 * instead (the shim's CFSTR uses are probe-only; the small leak is fine). */
static inline CFStringRef __vsheng_cfstr(const char *s) {
  return CFStringCreateWithBytes((CFAllocatorRef)0, (const uint8_t *)s,
                                 (CFIndex)strlen(s), kCFStringEncodingUTF8, 0);
}
#define CFSTR(s) __vsheng_cfstr(s)
