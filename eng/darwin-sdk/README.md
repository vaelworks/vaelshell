# Minimal macOS SDK stubs for Linux cross-compilation

Zig's bundled libc ships `libSystem.tbd` but **no Security/CoreFoundation
headers or stub libraries**, while Blood's `neotales.darwin.keychain`
shim (`osx_keychain_macos.c`, emitted into the IR `native-src:` list)
includes `<Security/Security.h>` and `<CoreFoundation/CoreFoundation.h>`.

This directory vendors the smallest declarations that shim needs:

- `include/CoreFoundation/CoreFoundation.h`, `include/Security/Security.h`
  — compile-time declarations only. `CFSTR()` is defined via
  `CFStringCreateWithBytes` (a cast of the C string would be
  misinterpreted by real CoreFoundation at runtime).
- `lib/libSecurity.tbd`, `libCoreFoundation.tbd` — tapi v4 stub
  libraries whose `install-name`s point at the real system frameworks,
  so binaries cross-linked on Linux load the genuine frameworks on macOS.

`eng/build-target.sh` uses these stubs for `darwin-*` targets unless
`MACOS_SDK_DIR` points at a real SDK checkout, in which case it compiles
with `-isystem $MACOS_SDK_DIR/usr/include` and links with
`-F $MACOS_SDK_DIR/System/Library/Frameworks -framework ...`.
