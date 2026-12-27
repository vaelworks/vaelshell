#pragma once
/* Minimal Security.framework declarations for cross-compiling the Blood
 * darwin keychain shim on Linux hosts; see lib/libSecurity.tbd. */
#include <CoreFoundation/CoreFoundation.h>
typedef int32_t OSStatus;
#define errSecSuccess 0
#define errSecParam (-50)
#define errSecAllocate (-4)
#define errSecItemNotFound (-25300)
#define errSecDuplicateItem (-25299)
#define errSecAuthFailed (-25293)
#define errSecUserCanceled (-12817)
#define errSecInteractionNotAllowed (-25291)
#define errSecUnimplemented (-4)
extern CFStringRef kSecClass;
extern CFStringRef kSecClassGenericPassword;
extern CFStringRef kSecClassInternetPassword;
extern CFStringRef kSecAttrService;
extern CFStringRef kSecAttrServer;
extern CFStringRef kSecAttrAccount;
extern CFStringRef kSecAttrLabel;
extern CFStringRef kSecAttrAccessGroup;
extern CFStringRef kSecValueData;
extern CFStringRef kSecMatchLimit;
extern CFStringRef kSecMatchLimitOne;
extern CFStringRef kSecMatchLimitAll;
extern CFStringRef kSecReturnData;
extern CFStringRef kSecReturnAttributes;
extern CFStringRef kSecUseDataProtectionKeychain;
OSStatus SecItemCopyMatching(CFDictionaryRef, CFTypeRef *);
OSStatus SecItemAdd(CFDictionaryRef, CFTypeRef *);
OSStatus SecItemUpdate(CFDictionaryRef, CFDictionaryRef);
OSStatus SecItemDelete(CFDictionaryRef);
