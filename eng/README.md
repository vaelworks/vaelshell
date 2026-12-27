# eng — build & release tooling

- `build-target.sh` — cross-compile a Blood entry point (`vaelshell.cli.main`
  or `vaelshell.e2e.main`) for one of the 8 release slugs
  (`linux-{amd64,arm64}-{gnu,musl}`, `darwin-{amd64,arm64}`,
  `windows-{amd64,arm64}`) from a single Linux x86_64 host. It emits IR,
  compiles every `native-src:` C FFI file from `MANIFEST.txt` with the
  target toolchain (zig cc / clang + xwin / llvm-link for macOS), links
  everything, and verifies the output format (Mach-O/ELF/PE, glibc floor,
  static musl). See the script header for usage and env (`XWIN_DIR`,
  `GLIBC_FLOOR`, `MACOS_SDK_DIR`).
- `darwin-sdk/` — minimal Security/CoreFoundation stub headers and
  `.tbd` libraries used when cross-compiling macOS targets without a
  real SDK (see its README).
