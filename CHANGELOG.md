# Changelog

All notable changes to VaelShell (`vsh`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.0.0-alpha.0] - 2027-01-02

Initial alpha prerelease of VaelShell (`vsh`), a C/TypeScript-flavored shell
and scripting language built in [Blood](https://github.com/anomalyco/blood).
This is a preview release: APIs, the module system, and the standard library
may still change before `0.1.0`.

### Added

- **Core language & shell (`vsh`)**
  - `.vsh` / `.vash` / `.vshm` scripts and modules with path-based execution,
    `#!` shebang and UTF-8 BOM handling, and `vsh run` / `vsh <file>` /
    `vsh -c` / `vsh -` entry points.
  - Command-first shell ergonomics: pipelines, redirections, `&&` / `||`,
    backslash continuations, `export` / `unset`, CLI-style function flags
    (`@alias`, `@index`, `@help`, `@tab`, …), and structured values throughout
    (`typedef` records, spread/destructuring, `match`, closures, `try`/`result`).
  - `defer` (LIFO, runs on error unwind), `on-exit`, global collection
    pipelines, and multi-line blocks.
  - Reedline-inspired interactive REPL: profile/vshrc/logout startup bootstrap
    with trust-gated directory `.vshrc` overlays, multi-line buffering behind a
    `... ` prompt, persistent JSONL history, raw-mode bracketed paste, live
    syntax highlighting, inline history autosuggestions, an interactive Tab
    completion menu, word-wise editing, raw-mode Ctrl-R reverse history search,
    and UTF-8-correct cursor movement/editing.
  - Sandbox flags (also exposed as embedder `RunOptions`):
    `--readonly-fs`, `--allow-dir`, `--no-exec`, `--dry-run`,
    `--timeout`, `--no-unprotect`, and repeatable
    `--allow-module` / `--deny-module` module fencing.
  - Embedder hooks: `RunOptions` builders (including
    `allow_only_modules` / `deny_modules`), JSON machine-readable surfaces
    (`vsh check --json`, `vsh inspect --json`, `vsh test --json`,
    `--error-format=json`), and builtin schemas via `get-function` /
    `list-functions --as-records`.

- **Standard library & OS modules**
  - Format and data modules: `std/{json,yaml,toml,ini,csv,tsv,dotenv,semver,datetime,http,net,env,archive,checksum,process,schedule,desktop,paths,workers,binary}`,
    plus `std/{fs,regex,log,ansi,progress,help,assert,keychain}`.
  - Platform modules: `win/{registry,svc,hyperv,accounts,acl,cred,scheduler}`,
    `linux/*` (including `linux/systemd`, `linux/mounts`, `linux/libsecret`),
    and `darwin/*` (including `darwin/launchd`, `darwin/plists`,
    `darwin/keychain`).
  - Canonical `area-verb` command names across the standard library
    (e.g. `json-parse` / `json-emit` — `*-emit` is the canonical serializer
    name, with legacy `parse-*` / `*-stringify` spellings kept working as
    aliases in call, command, and pipeline forms), including the
    `winreg-*` registry commands (legacy `reg-*` aliases retained).
  - `std/engine` version validation on import:
    `import std/<mod>@<range>` checks the current engine SemVer
    (`$host.version.SEMVER`) against the requested range.
  - `checksum-file` / `checksum-verify` / `checksum-create` (every Blood
    digest from SHA-256 to BLAKE3) and `archive-list` / `archive-extract` /
    `archive-create` for zip/tar archives with strict pre-extraction
    path-traversal rejection.

- **Security & secrets**
  - Zeroizable `secret` values: `export secret NAME = "..."` and
    `export encrypted secret NAME = <base64-VSHP>` (already-encrypted
    envelopes validated against the VSHP header).
  - `with-secrets NAME... { ... }` / `with-secrets NAME... -- <command>`
    decrypts only for the block/command, with all shell and captured-child
    output redacted to `*******`; `secret-env-allow` grants named commands
    permanent access, and `--no-unprotect` disables script-level `unprotect`
    while allowlisted spawns still work.
  - `vsh protect` / `vsh unprotect`: AES-256-GCM `VSHP` envelopes (chunked
    AEAD for large payloads) keyed by `--key` or an automatic per-user master
    key from the OS keychain / `<state_dir>/protect.key` fallback (0600),
    plus `--encrypt-env` / `--decrypt-env`.
  - `# vaelenv:secret` / `# vaelenv:encrypted secret` dotenv directives
    honored by the `dotenv` builtin and `dotenv-parse`, with
    `dotenv-stringify` writing encrypted values back in directive form so
    `.env` files round-trip.
  - Secret clearing/scrubbing of shell and captured-child output, masked
    reads (`*******`), and encrypted variables withheld from child processes
    by default.
  - AWS-LC TLS across all 8 release targets (Linux/macOS/Windows, amd64/arm64,
    glibc/musl), including `http-download` with progress, redirect following
    that refuses HTTPS→HTTP downgrades, and `--checksum` verification.

- **Language Server (`vsh lsp`)**
  - LSP JSON-RPC 2.0 server with diagnostics, hover, document symbols,
    completion, Go to Definition, and Signature Help.
  - IntelliSense for `$env.*` (names only), `$host.*`, `$PATH` executables,
    imported modules, and function flags.
  - Host-app packs via `vsh-host.json`: glob matching, typed globals/fields,
    declarative virtual modules, and `workspaceFolders` support.

- **Packaging, installers & editor integrations**
  - `vsh pkg` (`add`, `install`, `list`, `update`, `remove`, `sync`) for
    `module.vshm` packages with typed `dep`/`deps` SemVer range resolution,
    and standalone Docopt completion packs under `modules/completions-*`
    (posix, git, docker, k8s, bat, zoxide).
  - Cross-platform installers `install.sh`, `install.ps1`, `install.vjs`,
    and `install.vsh` (all with offline `--self-test` / `--check`, HTTPS-only
    downloads verified against `SHA256SUMS.txt`, and no shell-profile
    modification).
  - 14 editor integrations under `editors/` (VS Code/Cursor/Windsurf/VSCodium,
    Fresh, TTT, Nano, Neovim, Vim, Zed, JetBrains TextMate Bundles, Visual
    Studio, Helix, Sublime/bat, Emacs, OpenIDEA), the standalone editor
    plugins, and the standalone Tree-sitter grammar
    (`vaelworks/tree-sitter-vaelshell`, pinned by Zed).
