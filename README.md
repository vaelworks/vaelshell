# VaelShell (`vsh`)

A C/TypeScript-flavored shell and scripting language built in [Blood](https://github.com/anomalyco/blood).

VaelShell (`vsh`) combines command-first shell ergonomics (pipelines, redirections, `&&`/`||`, backslash continuations, `export`/`unset`, CLI-style function flags) with strict, readable scripting (gradual type hints, `typedef` records, spread/destructuring, `match`, closures, `try`/`result`, JSON/YAML/TOML, and zeroizable `secret` values).

See [docs/spec.md](docs/spec.md) for the full language specification.

## Install

Prebuilt binaries for Linux (glibc/musl), macOS, and Windows (amd64/arm64) are published with each GitHub Release and verified against `SHA256SUMS.txt` before installation:

```sh
# Bash (Linux / macOS / Git Bash)
curl -fsSL https://vaelshell.com/install.sh | bash -s --
# VaelShell (piped via stdin)
curl -fsSL https://vaelshell.com/install.vsh | vsh -
# VaelJS (vjs 0.0.0-alpha.28+)
vjs --allow-remote --allow-all https://vaelshell.com/install.vjs
```

```powershell
# PowerShell 5.1+ / pwsh 7+
irm https://vaelshell.com/install.ps1 | iex
```

The binary is installed into `VSH_INSTALL_DIR`, else `XDG_BIN_HOME`, else `~/.local/bin` (Linux/macOS) or `%LOCALAPPDATA%\Programs\bin` (Windows); shell profiles are never modified (a `PATH` hint is printed instead). Pin a release or preview the download with `--check` / `--self-test` (all offline):

```sh
VSH_VERSION=v0.0.0-alpha.0 curl -fsSL https://vaelshell.com/install.sh | bash -s -- --check
curl -fsSL https://vaelshell.com/install.sh | bash -s -- --self-test
$env:VSH_VERSION = 'v0.0.0-alpha.0'; irm https://vaelshell.com/install.ps1 | iex   # PowerShell
```

## Quick taste

```vsh
import std/json
import std/log
import std/datetime

export GREETING := "hello"
let rec = '{"name":"ted","my prop":"spaced","count":7}' | json-parse

fn greet(
  @index(0)
  @alias("n")
  name: string = "world",
  @alias("u")
  loud: bool = false
) string {
  $loud ? "HELLO $name!" : "$GREETING $name"
}

greet --name "vael" -u
let nums = [1, 5, 12, 20] | where { |n| $n > 10 } | join ","

var tok: secret = secret("my-token")
println "$tok"              // *******
println "$(unprotect $tok)" // my-token
clear-all $tok
```

Platform OS modules and the uniform keychain (`secret` masks output by default and avoids needless copies — it is not a cryptographic enclave; the OS keychain is the protection boundary):

```vsh
import linux/mounts
import std/keychain

println "$(mount-find "/").fstype"
keychain-set "git.example.com" "ted" "my-token" --label "work token"
let stored = keychain-get "git.example.com" "ted"   // secret, prints *******
```

P2 scripting & human UX (see [docs/spec.md](docs/spec.md)):

```vsh
import std/fs
import std/regex
let names = glob("/tmp/logs/**/*.txt") | map { |p| $p }   // recursive ** glob
let hits = regex-find-all("[0-9]+", "id=42; port=8080")    // linear-time Thompson NFA
let body = <<EOF
hello $name
EOF
defer { println "cleanup" }                               // LIFO, even on error unwind
on-exit { println "bye" }
let total = [1, 2, 3] | reduce 0 { |acc, x| $acc + $x }   // global collection pipelines
```

`std/fs` (`glob`, `list-dir`, `stat-file`, `mktemp`, `mkdir-all`, `rm-all`, `cp-all`, `mv-path`), `std/regex` (`regex-match`/`find`/`find-all`/`replace`/`split`), and thin `std/http` (native Blood `http.Client` over `tls.Tls` returning `{status, body, ok}`, plus native resumable `http-download` with progress, redirect following that refuses HTTPS→HTTP downgrades, and `--checksum` verification — never `curl`; AWS-LC crypto/TLS on all targets (including musl and windows-arm64)) are sandbox-aware. `std/checksum` (`checksum-file`, `checksum-verify`, `checksum-create`/`--output`, `checksum-verify-file`; every Blood 0.0.29 digest from SHA-256 to BLAKE3) and `std/archive` (`archive-list`/`archive-extract`/`archive-create` for `.zip`, `.tar`, `.tar.gz`/`.tgz`, `.tar.xz`/`.txz`, `.tar.zst`/`.tzst`, and `.tar.bz2`/`.tbz2`, with strict pre-extraction path-traversal rejection) use native Blood packages so they behave identically on every platform. `http-get --out <dest>` (alias `-o`) delegates straight to that same resumable download implementation (`--progress`/`--no-progress`, `--resume`, `--checksum`, `--algo`, `--max-redirects`). `std/process` inspects and controls host processes cross-platform — `process-list [--filter <glob>]` (reads `/proc` directly on Linux with zero subprocesses, so it works in minimal Alpine containers; `ps` on macOS, `tasklist` on Windows), `process-start` (detached/`--nohup` spawns that survive shell exit, `--wait`, `--cwd`, `--env`, `--stdout`/`--stderr`), `process-kill` (`--signal`, `--force` ⇒ SIGKILL/`taskkill /F`), and `process-exists` — and `std/net` provides structured network probes — canonical `net-ping` (alias `ping`) returning `{host, transmitted, received, loss_percent, min_ms, avg_ms, max_ms, ok, rtts}` parsed from the OS `ping`, `net-interfaces` (`{name, mac, up, loopback, ipv4, ipv6}` from `ip -j addr` on Linux, `ifconfig` on macOS, `ipconfig /all` on Windows), `net-dns-lookup [--type A|AAAA|MX|TXT|CNAME|NS|PTR]` / `net-dns-reverse` (`{host, type, records, ok}` / `{ip, hostnames, ok}`), and `net-port-open <host> <port>` (a native Blood `std.sys.Net` TCP connect — no subprocess, identical on every platform) — all validating hosts against option injection and honoring `--dry-run`/`--no-exec`. Format modules use canonical `area-verb` names (`json-parse`/`json-stringify`, `yaml-parse`, `toml-parse`, `csv-parse`, `dotenv-parse`, …) with the legacy `parse-*`/`emit-*`/`to-*` spellings kept working as aliases in call, command, and pipeline forms (and in `list-functions`/tab completion). Embedders can also fence the module system itself: `RunOptions.allowed_modules`/`denied_modules` (exact names or `std/*`-style globs; denied always wins, fail-closed, checked at every `import` before loading) plus `RunOptions.allow_only_modules`/`deny_modules` builders, exposed on the CLI as repeatable `--allow-module <pattern>` / `--deny-module <pattern>` flags. The global `start`/`open` builtins (no import needed, both call and command forms) mirror PowerShell's `Start-Process`: URLs and existing files/directories go to `xdg-open`/`open`/`cmd /c start`, other targets spawn detached (or with `--wait`), and `-e`/`--edit` opens the target in `$VISUAL`/`$EDITOR`/the OS editor. `std/env` manages environment variables with explicit scopes — `env-get`/`env-set`/`env-delete` (`env-unset`)/`env-list`/`env-backend` default to the in-memory `process` scope (visible to `$env.NAME` and later child processes, lost on exit, no disk side effects), while `--scope user|machine` persists per-user or machine-wide (root/Administrator) to the OS store: Linux `environment.d`/`/etc/environment`, Windows `HKCU`/`HKLM` registry + `WM_SETTINGCHANGE` broadcast, macOS LaunchAgent/LaunchDaemon plist + `launchctl setenv` — `env-backend` reports the exact target and when changes take effect before you write (see `docs/spec.md` §8.3). `std/schedule` is a unified cross-platform scheduler (`schedule-backend`/`schedule-list`/`schedule-create`/`schedule-remove`/`schedule-enable`/`schedule-disable`/`schedule-run`) accepting standard 5-field cron plus `@hourly`/`@daily`/`@weekly`/`@monthly`/`@reboot` and translating them to each OS's native scheduler — systemd `.timer`/`.service` units (or a tagged `crontab` entry with `--backend cron`, or automatically when `systemctl` is absent) on Linux, launchd `StartCalendarInterval` plists on macOS, and Task Scheduler tasks (via `neotales.win.scheduler`/`schtasks`) on Windows — with strict task-name validation and full sandbox awareness (`--dry-run`/`--readonly-fs`/`--allow-dir`/`--no-exec`; see `docs/spec.md` §8.4). `std/desktop` provisions fonts, app icons, OS menu items, desktop shortcuts, and file-extension associations cross-platform (`font-install`/`font-remove`/`font-list`, `icon-install`/`icon-remove`, `menu-install`/`menu-remove`, `shortcut-install` (alias `desktop-shortcut-install`)/`shortcut-remove`, `filetype-register`/`filetype-remove`) — Freedesktop `.desktop`/hicolor/shared-mime-info files plus best-effort `fc-cache`/`gtk-update-icon-cache`/`update-desktop-database` on Linux, launcher `.app` bundles with `Info.plist` on macOS, and registry fonts/classes plus PowerShell `WScript.Shell` `.lnk` shortcuts on Windows — with strict name/id traversal validation and full sandbox awareness (`--readonly-fs`/`--allow-dir`/`--dry-run`/`--no-exec`; see `docs/spec.md` §8). The top-level `win/svc` module wraps the Windows Service Control Manager via `neotales.win.service` (`win-svc-list`/`win-svc-status`/`win-svc-install`/`win-svc-remove`/`win-svc-start`/`win-svc-stop`/`win-svc-restart`, honoring `--dry-run` and `--no-exec`), and `win/hyperv` manages Hyper-V VMs and snapshots over WMI (`root\virtualization\v2`) through clean, safely-quoted PowerShell `Get-CimInstance`/`Invoke-CimMethod` JSON scripts (`hyperv-list`/`hyperv-get`/`hyperv-new`/`hyperv-start`/`hyperv-stop`/`hyperv-restart`/`hyperv-remove`, `hyperv-snapshot-list`/`hyperv-snapshot-create`/`hyperv-snapshot-remove`, with strict VM/snapshot name validation, `--dry-run`/`--no-exec` awareness, and a clean platform error off Windows). Text errors print source carets and "Did you mean?" suggestions; the REPL gains Ctrl-R reverse history search and UTF-8-correct cursor editing.

Selective imports can span multiple lines and rename symbols with `as` (trailing comma optional; the module path may be quoted or bare, with an optional `@version`). For user modules only the requested exports are bound — under their alias names; for `std/*`/OS modules each alias is verified against the module's exports and then resolves in call, command, and pipeline forms alike:

```vsh
import {
  datetime-new as dt,
  datetime-add-month as add-month,
  datetime-now as now,
} from "std/datetime"
let later = dt(2026, 1, 31) | add-month 1
```

The remaining verb-first stdlib modules have been normalized to canonical `area-verb` names, with the legacy spellings kept working as aliases in call, command, and pipeline forms (and listed after the canonical names in `list-functions`/help): `std/datetime` — `datetime-new`, `datetime-now` (current UTC datetime; optional timezone offset), `datetime-add-year`/`-month`/`-day`/`-hour`/`-minute`/`-second`, `datetime-to-utc`, `datetime-from-utc` (aliases: `new-datetime`, `add-*`, `to-utc`, `from-utc`); `std/semver` — `semver-parse`, `semver-stringify`, `semver-bump`, `semver-satisfies` (aliases: `parse-semver`, `emit-semver`, `bump-semver`); `std/paths` — `path-add`, `path-remove`, `path-has`, `path-resolve`, `path-is-absolute`, `path-join`, `path-pop` (aliases: `add-path`, …, `pop-path`); `std/workers` — `work-add`, `work-start`, `work-wait`, `work-cancel`, `work-remove`, `work-info`, `work-queue` (aliases: `add-work`, …, `get-work-info`, `queue-work`); and `std/binary` — `base64-encode`, `base64-decode`, `hex-encode`, `hex-decode`, `bytes-from`, `bytes-to-str`, `bytes-slice`, `bytes-concat`, `sha256` (aliases: `encode-base64`, …, `concat-bytes`).

`protect` / `unprotect` encrypt values into self-contained AES-256-GCM envelopes (60-byte authenticated `VSHP` header; chunked AEAD for large payloads), keyed by `--key` (PBKDF2/HKDF-SHA256) or an automatic per-user master key from the OS keychain / `<state_dir>/protect.key` fallback (0600). `std/binary` adds base64/hex/SHA-256/byte utilities. See `docs/spec.md` §8.2 for the envelope format:

```vsh
import std/binary
let enc = protect("my-token", --key "correct horse", --iterations 1000)  // "vshp1:<base64>"
let tok = unprotect($enc, --key "correct horse")                            // "my-token"
let blob = protect(bytes-from("raw"), --key "k", --chunk-size 64)            // binary envelope
let raw = unprotect($blob, --key "k")                                         // binary "raw"
```

The same engine is available from the command line as `vsh protect` / `vsh unprotect` (positional value, stdin by default, `--input-file`/`-i`, `--input-env`/`-e`, `--out-file`/`-o`, `--prefix` for the `vsh:enc:v1:` form, `--binary` for raw VSHP bytes, `--raw` to keep the stdin trailing newline, and `--key`/`--key-env` for a custom base64 key):

```sh
echo "my-token" | vsh protect | vsh unprotect        # prints my-token
MY_TOKEN=... vsh protect --input-env MY_TOKEN        # value from an OS environment variable
vsh protect --encrypt-env .env                       # encrypt every `# vaelenv:secret` entry in-place
vsh unprotect --decrypt-env .env                     # ...and back to `# vaelenv:secret` + plaintext
```

`--encrypt-env` rewrites `# vaelenv:secret` to `# vaelenv:encrypted secret` and encrypts the following assignment in place (or to `-o`), leaving plain entries, comments, and already-encrypted entries untouched (idempotent); the resulting file loads cleanly through `dotenv <file>` with `unprotect($env.MY)` recovering the plaintext. `--readonly-fs`, `--dry-run`, and `--no-unprotect` are honored.

Encrypted environment variables build on `protect`: `env-set-secret NAME VALUE` (`std/env`, also `export secret NAME = "value"`) stores `vsh:enc:v1:<base64-VSHP>` instead of plaintext. Already-encrypted envelopes load without re-encrypting via `export encrypted secret NAME = <base64-VSHP>` (raw base64, `vshp1:...`, or `vsh:enc:v1:...`; validated against the VSHP header, malformed values fail clearly) and via the `.env` comment directives `# vaelenv:secret` (encrypt the next plaintext assignment on load) and `# vaelenv:encrypted secret` (validate and store the next already-encrypted assignment) honored by both the `dotenv <file>` builtin and `dotenv-parse`; `dotenv-stringify` writes encrypted values back in the directive form so `.env` files round-trip. Reads mask to `*******` (`$env.NAME`, `env-get`, and `env-list`), child processes never receive encrypted variables by default, and `unprotect($env.NAME)` decrypts on demand. `with-secrets NAME... { ... }` / `with-secrets NAME... -- <command>` decrypts only for that block/command — authorized children get the plaintext while all shell and captured-child output is scrubbed to `*******` — and `secret-env-allow <cmd> <VAR>...` grants a named command (by basename) that access permanently. `--no-unprotect` disables script-level `unprotect` entirely while still letting allowlisted spawns work, so an agent can run `gh pr list` with its token without ever being able to read the token. This guards against accidental/agent leakage via `env`, `printenv`, `echo`, logs, and transcripts; it is not a kernel enclave (authorized children necessarily see the plaintext), so pair it with `--allow-dir`/`--readonly-fs` and OS-keychain master keys. See `docs/spec.md` §8.2:

## Workspace layout

- **`pkg/posix` (`vaelshell.posix`)**: Standalone, `std`-only portable POSIX utilities (`echo`, `cat`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `ls`, `stat`, `head`, `tail`, `wc`, `grep`, `basename`, `dirname`, `which`, `tee`, `env`, `sort`, `join`, `tr`, `rmdir`, `ln`, `printf`, `nohup`, `sleep`). Reusable independently by any Blood app (e.g. `vaeljs`).
- **`pkg/engine` (`vaelshell.engine`)**: Embeddable VaelShell lexer, parser, static checker, interpreter, formats (JSON/YAML/TOML/INI/CSV/TSV/SemVer), and `module.vshm` / `vsh pkg` loader.
- **`pkg/repl` (`vaelshell.repl`)**: Reusable interactive REPL built on `vaelshell.engine`.
- **`pkg/lsp` (`vaelshell.lsp`)**: Language Server Protocol (LSP) JSON-RPC 2.0 server (`vsh lsp`) providing diagnostics, completion, hover, and document symbols.
- **`cmd/vsh` (`vaelshell.cli`)**: Thin `vsh` CLI executable (`vsh` REPL, `vsh -c`, `vsh run`, `vsh check`, `vsh inspect`, `vsh complete`, `vsh test`, `vsh lsp`, `vsh pkg`, `vsh protect`, `vsh unprotect`).
- **`modules/`**: Standalone Docopt-based completion packs (`completions-posix`, `completions-git`, `completions-docker`, `completions-k8s`, `completions-bat`, `completions-zoxide`), each a `module.vshm` package exporting `register-<name>-completions()`. See [`modules/README.md`](modules/README.md).
- **`editors/`**: Editor integrations for VaelShell under `editors/` (all fourteen, plus the cross-platform installers below):
  - **`editors/vscode`** (git submodule → [`vaelworks/vaelshell-vscode-plugin`](https://github.com/vaelworks/vaelshell-vscode-plugin)): VS Code, Cursor, Windsurf, and VSCodium language & LSP extension and reusable TextMate grammar (`syntaxes/vaelshell.tmLanguage.json`), with setup guides for Neovim, Helix, and Zed. Also the bundle reused directly by JetBrains TextMate Bundles and Visual Studio (below). VS Code Marketplace publishing uses OIDC trusted publishing (`vsce publish --oidc`, no PAT); Open VSX publishing is disabled until namespace/initial-release setup is complete.
  - **`editors/fresh`** (git submodule → [`vaelworks/fresh-vaelshell`](https://github.com/vaelworks/fresh-vaelshell)): Fresh (`sinelaw/fresh`) language pack — `grammars/vaelshell.sublime-syntax` grammar, `fresh.language` comment/indent rules, and `vsh lsp` (`autoStart`) wiring.
  - **`editors/ttt`**: TTT (`eugenioenko/ttt`) — synced TextMate grammar copy (`vaelshell.tmLanguage.json`) with TextMate + `vsh lsp` registration instructions.
  - **`editors/nano`**: GNU Nano — `vaelshell.nanorc` syntax highlighting for `.vsh`/`.vash`/`.vshm`.
  - **`editors/neovim`** (git submodule → [`vaelworks/vaelshell.nvim`](https://github.com/vaelworks/vaelshell.nvim)): Neovim — `ftdetect`, full `syntax/vaelshell.vim`, and `ftplugin` starting `vsh lsp` via `vim.lsp.start`.
  - **`editors/vim`**: Classic Vim — pure-Vimscript (no Lua) `ftdetect` (`autocmd BufRead,BufNewFile *.vsh,*.vash,*.vshm setfiletype vaelshell` plus `^#!.*\bvsh\b` shebang detection), the same full `syntax/vaelshell.vim` as Neovim (verbatim copy — keep in sync), and an `ftplugin` setting `commentstring=// %s` with 2-space indent and a clean `b:undo_ftplugin`; `vsh lsp` is wired up optionally via yegappan/lsp or vim-lsp (snippets in its README, which also notes that strict POSIX `vi`/`nvi`/BusyBox `vi` has no syntax engine, while systems where `vi` → Vim work out of the box). Installs into `~/.vim/` (`~/vimfiles/` on Windows).
  - **`editors/zed`** (git submodule → [`vaelworks/zed-vaelshell`](https://github.com/vaelworks/zed-vaelshell)): Zed — dev-extension manifest (`extension.toml`) and language config (`languages/vaelshell/config.toml`) registering `vaelshell` + `vaelshell-lsp`.
  - **`editors/tree-sitter`** (git submodule → [`vaelworks/tree-sitter-vaelshell`](https://github.com/vaelworks/tree-sitter-vaelshell)): Standalone Tree-sitter grammar for VaelShell (`grammar.js`, committed generated `src/parser.c`, `queries/highlights.scm`, corpus tests) — pinned by `editors/zed` for Zed and reusable from Neovim (nvim-treesitter), Helix, and Emacs (`treesit`).
  - **`editors/jetbrains`**: JetBrains IDEs (IntelliJ IDEA, Rider, WebStorm, CLion, GoLand, RustRover, PyCharm) — built-in TextMate Bundles plugin pointed at `editors/vscode/` (reads its `package.json` + `syntaxes/vaelshell.tmLanguage.json` directly), plus LSP4IJ wired to `vsh lsp` for diagnostics, completions, hover, and document symbols.
  - **`editors/visual-studio`** (git submodule → [`vaelworks/vaelshell-vs-plugin`](https://github.com/vaelworks/vaelshell-vs-plugin)): Visual Studio 2022/2026 on Windows — C# VSIX extension (`ILanguageClient` spawning `vsh lsp`, or `%VSH_LSP_PATH%` when set) with the bundled TextMate grammar (`Grammars/vaelshell.tmLanguage.json` + `language-configuration.json`, registered via `vaelshell.pkgdef` under `TextMate\Repositories`); also documents the zero-build TextMate-only fallback of copying `editors/vscode/` into `%USERPROFILE%\.vs\Extensions\vaelshell\` (PowerShell, cmd, and `vsh` one-liners).
  - **`editors/helix`**: Helix — ready-to-merge `languages.toml` (`vaelshell` language, `vaelshell-lsp` server running `vsh lsp`, and the Tree-sitter grammar pinned to `vaelworks/tree-sitter-vaelshell` rev `3860f06c699d2eafa66b967ecfacea210a6c7c4a`), with `hx --grammar fetch && hx --grammar build` and `queries/highlights.scm` install steps.
  - **`editors/sublime`** (git submodule → [`vaelworks/sublime-vaelshell`](https://github.com/vaelworks/sublime-vaelshell)): Sublime Text — `vaelshell.sublime-syntax` (verbatim copy of `editors/fresh/grammars/vaelshell.sublime-syntax`) for `Packages/User/`, plus LSP-package config for `vsh lsp`; the same file also drives `bat`/`delta` highlighting via `$(bat --config-dir)/syntaxes/` + `bat cache --build`.
  - **`editors/emacs`**: Emacs 29+ — `vaelshell-ts-mode.el` built on built-in `treesit` + `eglot` (registers the `vaelshell` grammar source in `treesit-language-source-alist`, `//` comments, `auto-mode-alist` for `\.v\(a?sh\|shm\)\'`, `interpreter-mode-alist` for `vsh`, Tree-sitter font-lock with a regexp fallback, and an optional `eglot-server-programs` entry for `("vsh" "lsp")`).
  - **`editors/openidea`** (git submodule → [`vaelworks/openidea-vaelshell`](https://github.com/vaelworks/openidea-vaelshell)): OpenIDEA — `vaelshell` language definition (`.vsh`/`.vash`/`.vshm` + `vsh` shebang detection), `vsh lsp` wiring (diagnostics, completions, hover, document symbols), snippets, and file templates. OpenIDEA plugins are linked locally via `openidea-plugin link` from this checkout (or packaged as a `.oiplugin` for [`l0ng-ai/openidea-plugins`](https://github.com/l0ng-ai/openidea-plugins)) rather than installed by copying loose files.

  `editors/vscode` ([`vaelworks/vaelshell-vscode-plugin`](https://github.com/vaelworks/vaelshell-vscode-plugin)), `editors/neovim` ([`vaelworks/vaelshell.nvim`](https://github.com/vaelworks/vaelshell.nvim)), `editors/zed` ([`vaelworks/zed-vaelshell`](https://github.com/vaelworks/zed-vaelshell)), `editors/fresh` ([`vaelworks/fresh-vaelshell`](https://github.com/vaelworks/fresh-vaelshell)), `editors/tree-sitter` ([`vaelworks/tree-sitter-vaelshell`](https://github.com/vaelworks/tree-sitter-vaelshell)), `editors/visual-studio` ([`vaelworks/vaelshell-vs-plugin`](https://github.com/vaelworks/vaelshell-vs-plugin)), `editors/sublime` ([`vaelworks/sublime-vaelshell`](https://github.com/vaelworks/sublime-vaelshell)), and `editors/openidea` ([`vaelworks/openidea-vaelshell`](https://github.com/vaelworks/openidea-vaelshell)) are git submodules backed by their eight standalone `vaelworks/*` repos above; the other `editors/*` integrations (including the classic-Vim, JetBrains, Helix, and Emacs configs) are lightweight in-tree configs reusing the existing TextMate, Sublime Syntax, and Tree-sitter grammars plus `vsh lsp`. Clone with `git clone --recursive` (or run `git submodule update --init` after a plain clone) to populate the submodules.

  Install any of the above from the checkout with the four equivalent cross-platform installers — `editors/install.sh` (Bash 3.2+), `editors/install.ps1` (PowerShell 5.1+/pwsh 7+), `editors/install.vjs` (VaelJS; see `editors/vael.jsonc` for its scoped fs/env/sys permissions, or pass `vjs --allow-all`), and `editors/install.vsh` (VaelShell, works from any cwd via `$SCRIPT_DIR`) — all sharing `--list`, `--help`/`-h`, `<editor>...`/`--all`, `--dry-run`/`-n`, `--uninstall`, and `--force`, never touching shell profiles, using XDG/OS-native paths per editor (e.g. `editors/install.sh vscode vim nano fresh neovim`, `vjs editors/install.vjs --all`, `./vsh --clean editors/install.vsh --uninstall vim`). See [`editors/README.md`](editors/README.md) for the full editor/install-target table and per-runtime notes, and each `editors/<editor>/README.md` for manual setup.

  Remote one-liners (no checkout needed): when an installer is piped/fetched or run standalone with no sibling `editors/` sources beside it, it shallow-clones this repo (`git clone --depth 1 --branch <ref> --recurse-submodules --shallow-submodules`, ref from `VSH_REF`, default `dev` — set it to a tag to pin a version) into a temp directory, installs from the clone, and removes the temp directory on exit; `--list`/`--help`/`--uninstall` never clone. Requires `git` on `PATH`:

  ```sh
  # Bash (Linux / macOS)
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- vscode neovim vim
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --all
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --dry-run vscode
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --uninstall vscode
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | VSH_REF=dev bash -s -- vscode   # pin branch/tag (env on the bash side of the pipe)

  # VaelJS (vjs) — direct zero-curl one-liner (no download, no checkout):
  vjs --allow-remote --allow-all https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vjs vscode neovim vim
  # Fallback (download first, then run the local copy):
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vjs -o /tmp/vsh-install.vjs && vjs --allow-all /tmp/vsh-install.vjs vscode neovim
  # VaelShell (vsh) — standalone download
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh -o /tmp/vsh-install.vsh && vsh --clean /tmp/vsh-install.vsh vscode neovim
  # VaelShell piped via stdin (`vsh -` / `vsh -s` run the script non-interactively, args become $args):
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh - vscode neovim vim
  curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh -s -- --dry-run vscode
  ```

  ```powershell
  # PowerShell (Windows / cross-platform) — irm | iex takes no positional args:
  $env:VSH_EDITORS = 'vscode,visual-studio'; irm https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.ps1 | iex
  # Or download & run with flags directly:
  irm https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.ps1 -OutFile install-editors.ps1; .\install-editors.ps1 vscode visual-studio --dry-run
  ```

  For `vjs`/`vsh`, pin with `VSH_REF=dev vjs --allow-remote --allow-all https://…/editors/install.vjs …` (or the `/tmp/vsh-install.vjs` fallback) / `VSH_REF=dev vsh --clean /tmp/vsh-install.vsh …`; for PowerShell use `$env:VSH_REF = 'dev'` in the same session before `irm … | iex`.

## Build & test

```sh
blood check
blood test
blood build vaelshell.cli.main -o ./vsh
./vsh -c 'println "$host.OS $host.version.SEMVER"'
```

## Release targets & Alpine Docker

One Linux x86_64 host cross-builds all 8 release targets via
`eng/build-target.sh` (Blood IR shards + every `native-src:` C FFI file
compiled with the target toolchain and linked alongside):

| Slug | Target | Notes |
|---|---|---|
| `linux-amd64-gnu` | `x86_64-linux-gnu.2.28` | glibc ≥ 2.28 floor verified |
| `linux-arm64-gnu` | `aarch64-linux-gnu.2.28` | glibc ≥ 2.28 floor verified |
| `linux-amd64-musl` | `x86_64-linux-musl` | fully static (`-static -s`), no `DT_NEEDED` |
| `linux-arm64-musl` | `aarch64-linux-musl` | fully static (`-static -s`), no `DT_NEEDED` |
| `darwin-amd64` | `x86_64-macos.14.0` | `llvm-link` merge + zig cc |
| `darwin-arm64` | `aarch64-macos.14.0` | `llvm-link` merge + zig cc |
| `windows-amd64` | `x86_64-pc-windows-msvc` | `lld-link` + xwin sysroot (`XWIN_DIR`) |
| `windows-arm64` | `aarch64-pc-windows-msvc` | `lld-link` + xwin sysroot (`XWIN_DIR`) |

```sh
./eng/build-target.sh linux-amd64-musl vaelshell.cli.main /tmp/vsh-musl
./eng/build-target.sh linux-amd64-musl vaelshell.e2e.main /tmp/vsh-e2e-musl
/tmp/vsh-e2e-musl /tmp/vsh-musl   # standalone E2E suite, no Blood needed
```

`cmd/vsh-e2e` (`vaelshell.e2e.main`) is a prebuilt test binary: pass the
packaged `vsh` path as its first argument (or `$VSH_BIN`), and it spawns
that binary across version/help, `-c` language features, `std/json|yaml|binary|regex|fs`,
`protect`/`unprotect`, `check`/`inspect`/`test`/`complete` JSON surfaces,
`--no-exec`/`--readonly-fs` sandboxing, and untrusted `.vshrc` handling —
exiting 0 iff all checks pass. Tagged releases build all 8 archives plus
`vsh-e2e` per target, run the E2E natively (GNU, macOS, Windows) and
inside `alpine:3.21` (musl), then publish `SHA256SUMS.txt` with the
GitHub Release (see `.github/workflows/release.yml`).

Alpine image (`alpine:3.21`, prebuilt static musl `vsh`, no compiler):

```sh
./eng/build-target.sh linux-amd64-musl vaelshell.cli.main /tmp/vsh-musl
cp /tmp/vsh-musl ./vsh
docker build -t vsh .
docker run --rm vsh --version
```

## Startup files & REPL

`vsh` follows the classic login-shell bootstrap scheme (full details in [docs/spec.md §10](docs/spec.md)):

- **Config/state dirs:** `$host.CONFIG_DIR` (`$VSH_CONFIG_DIR` → `$XDG_CONFIG_HOME/vsh` → Windows `%APPDATA%/vsh` → `~/.config/vsh`), `$host.STATE_DIR` (`$XDG_STATE_HOME/vsh` → Windows `%LOCALAPPDATA%/vsh` → `~/.local/state/vsh`), and `$host.HISTORY_FILE` (`$VSH_HISTORY_FILE` → `<state>/history`). `$XDG_CONFIG_HOME`/`$XDG_STATE_HOME` take precedence on all platforms, including Windows when set.
- **Login profile** (`--login`/`-l`): system `/etc/vsh/profile.vsh|profile.vash|profile`, then `<config>/profile.vsh`, `<config>/profile.vash`, `<config>/profile`, `~/.profile.vsh`, `~/.profile.vash`. Logout files (`logout.vsh`, `logout.vash`, `logout`, `~/.logout.vsh`, `~/.logout.vash`) run on clean login exit.
- **Interactive rc:** system `/etc/vsh/vshrc.vsh|vshrc.vash|vshrc.sh|vshrc`, then `<config>/vshrc.vsh`, `<config>/vshrc.vash`, `<config>/vshrc.sh`, `~/.vshrc` — or `--rc <file>` for a custom file.
- **Directory-scoped `.vshrc` (direnv-style):** every ancestor `.vshrc` from the filesystem root to the cwd loads outermost-first at startup (REPL, scripts, and `vsh -c`) and on every `cd`/`pushd`/`popd`; leaving a directory LIFO-unloads its layer, rolling back the env vars, variables, functions, and aliases it changed (restoring shadowed values). `~/.vshrc` itself is skipped as an overlay — it remains the global interactive rc only.
- **Trust for directory `.vshrc`:** project `.vshrc` files are untrusted by default and load only when their current SHA-256 is recorded in `<state>/trusted.json` (`vsh trust [path]`, `vsh trust list`, `vsh untrust [path]`), when `--allow-dir-rc` is passed, or when you answer the interactive `[t]rust/[o]nce/[v]iew/[d]eny` prompt — non-interactive runs (`vsh -c`, `vsh run`, `vsh complete`, CI) skip untrusted files with a stderr notice instead of blocking. System (`/etc/vsh/*`) and user config files always load. Any modification invalidates trust until re-trusted. `$IS_INTERACTIVE` mirrors `$host.IS_INTERACTIVE`; `--noninteractive`/`--non-interactive` forces it false and suppresses all prompts.
- **Flags:** `--no-rc`/`--norc`, `--no-profile`/`--noprofile`, and `--clean` (both) skip loading (including directory `.vshrc` files). Scripts (`vsh <file>`, `vsh -c`) stay clean of profile/global rc unless `--login` or `--rc` is passed explicitly, and directory `.vshrc` files load only when trusted (see above) unless `--no-rc`/`--no-profile`/`--clean` is used.
- **REPL upgrades:** startup files run once at REPL start, multi-line blocks (unclosed delimiters/quotes/trailing `\`) buffer behind a `... ` prompt, and every submitted command is appended to `$host.HISTORY_FILE` as a structured JSONL entry (`{"cmd","cwd","exit_code","duration_ms"}`; legacy plain-text history files still load, and `history --cwd` / `--ok` / `--as-records` filter the structured entries).
- **Interactive editing:** on a TTY the REPL edits lines in raw mode (terminal state saved/restored with `stty` around every command) with bracketed paste, live syntax highlighting, inline history autosuggestions (dim gray at end of line; Right-arrow/Ctrl-E accepts), an interactive Tab completion menu with descriptions, word-wise motion/editing (Ctrl-Left/Right, Alt-B/F, Ctrl-W/U/K), a right-aligned `$host.rprompt` and `$host.transient_prompt` rewrite on submit, Up/Down history navigation, Ctrl-R reverse incremental history search, UTF-8-codepoint cursor movement/backspace, and Ctrl-A/E/C/D editing; piped/captured stdin keeps the deterministic cooked-line loop.

## Completion

Parameters declare their own completion with `@tab(expr)` — a `{ |ctx| ... }` closure, a zero-arg `{ ... }` block, a list literal, or a function reference. Handlers receive a `{ line, words, command, prefix, arg_index, param, cursor }` record and return candidate strings or `{ text, description?, kind? }` records. External commands register handlers with `register-completer "git" { |ctx| [...] }` (removed by `unregister-completer`; `list-completers` lists registered targets); directory `.vshrc` completers unload on `cd` out. The `complete-line <line> [--cursor <n>]` builtin and the `vsh complete` CLI subcommand expose the same engine (command/alias/builtin/`$PATH` completion, `$variable`/`$env.KEY` completion, flag-name completion, and file-path fallback) to shells and scripts.

Commands with Docopt-style help text get completion straight from that text: `docopt-parse <text>` returns `{ commands, usages, options, subcommands }` (usage patterns with nested subcommand paths, `(a|b)` choices, flags and `<placeholder>`s; `Options:` entries with short/long forms, value placeholders, and descriptions), and `register-docopt-completer <cmd> <docopt-text> [--resolvers <record>]` registers a live completer from it — subcommands at command position, described flags after `-`, and dynamic resolver closures (keyed by `"<placeholder>"` or placeholder name, invoked with a `{ line, words, command, prefix, current, arg_index, index, param, cursor }` context) for option values and positional slots, with filesystem fallback for `<file>`/`<path>`/`<dir>`. Ready-made packs for POSIX utilities, `git`, `docker`, `kubectl`, `bat`, and `zoxide` (with live branch/container/namespace/theme/directory resolvers) live in [`modules/`](modules/README.md):

```vsh
fn deploy(
  @help("target environment")
  @alias("e")
  @tab({ |ctx| ["dev", "prod", "stage"] })
  env: string
) string { "deploying" }

register-completer "git" { |ctx| ["checkout", "cherry-pick", "commit", "status"] }
let cands = complete-line("git ch")   // checkout, cherry-pick, ...

// Or derive the completer from Docopt help text, with dynamic resolvers:
let git_doc = <<DOC
Usage:
  git checkout [-b <branch>] <ref>
  git commit -m <msg> [--amend]

Options:
  -m <msg>, --message=<msg>    commit message
  --amend                      amend the previous commit
DOC
register-docopt-completer "git" $git_doc --resolvers {
  "<branch>": { |ctx| ["feat/demo", "main"] },
}
let branches = complete-line("git checkout fe")   // feat/demo, ...
```

```sh
./vsh complete 'list-'            # list-functions, list-modules, ...
./vsh complete 'git ch' --json    # JSON candidate records
```

```sh
vsh                    # interactive REPL with vshrc + persistent history
vsh --login            # login shell (profile + logout)
vsh --clean            # no profile/rc/logout
printf 'fn f() {\n  1\n}\nf\n' | ./vsh --clean   # multi-line input works piped too
```

## AI-agent ergonomics: JSON diagnostics, inspection & sandboxing

Agents and tooling can drive `vsh` through structured, machine-readable surfaces instead of scraping human text (see [docs/spec.md §10](docs/spec.md)):

```sh
vsh check --json src/app.vsh          # {"ok":false,"file":"...","errors":[{"kind","line","col","message"}]} — all errors, exit 0/2
vsh inspect src/app.vsh --json        # declared functions/typedefs/imports; tokenize+parse ONLY, never executes the file
vsh test --json --clean tests/        # {"passed","failed","skipped","total","files":[{...,"results":[...]}]} — exit 0 iff no failures
vsh --no-exec -c 'ls' --error-format=json
# stderr: {"kind":"runtime","code":1,"line":0,"col":0,"message":"sandbox: external command execution is disabled","trace":[]}
```

- **`--error-format=json`** (also `--error-format json`): lex/parse/check/runtime failures print one JSON object (`kind`/`code`/`line`/`col`/`message`/`trace`) to stderr.
- **`vsh check --json`** collects every static error (`check_source_all`) instead of stopping at the first.
- **Sandbox flags** (also `RunOptions` fields `readonly_fs`, `allow_dirs`, `no_exec`, `dry_run`, `timeout_ms`, `allow_unprotect` (default `true`), `secret_env_allow`, all safe-defaulted off/empty): `--readonly-fs` blocks writes, output redirections, mutating commands (`mkdir`/`rm`/`cp`/`mv`/`touch`/`tee`/`ln`/`rmdir`), and `vsh pkg` mutations; `--allow-dir <dir>` (repeatable) confines reads/writes/`source` to allowed trees; `--no-exec` blocks external command spawning; `--no-unprotect` blocks script-level `unprotect(...)` (`sandbox: unprotect is disabled`) while `secret-env-allow`-listed spawns and `with-secrets -- <allowlisted-cmd>` still decrypt internally with redacted output; `--dry-run` logs `[dry-run] <cmd> <args>` to stderr without performing anything; `--timeout <duration>` (e.g. `500ms`, `5s`, `2m`) sets the default external-command timeout (also available in-script via `timeout(dur, { ... })`). `VSH_CLEAN=1` is equivalent to `--clean`.
- **Builtin schemas:** `get-function` / `list-functions --as-records` return real parameter metadata (`name`, `type`, `aliases`, `is_in`, `index`, `has_default`, `help`) for core builtins.
- **`std/assert` aliases:** `assert-ok` / `assert-true` / `assert-false` sit alongside `ok`/`fail`, so assertion-style checks are unambiguous next to result-constructing `ok(value)`/`fail(err)`.

## Milestones & TODO

- **Milestone 1 (done):** `.vsh`/`.vash` script runner, path-based script execution (`./path/to/script my-arg`) with cross-platform `#!` shebang & UTF-8 BOM support, static checker (`vsh check`), first-class `block` closures + built-in test runner (`test`, `run-tests`, `vsh test`) and `std/assert`, interpreter, global predicates (including `is-elevated` and `is-not-empty`), scope-aware introspection (`list-functions`, `get-function`, `list-modules`, `get-module`), `std/*` modules (`json`, `yaml`, `toml`, `ini`, `csv`, `semver` including `semver-satisfies` range matching, `ansi` including color capability detection, `progress` with live `\r` status lines / progress bars / spinners, `workers` with PowerShell-style background jobs and bounded `queue-work`, `help` with `@help` / `@example` attributes and `help` / `help-info`, `log`, `datetime`, `paths`, `winreg`, `assert`, plus the uniform `keychain` facade, `binary` (base64/hex/SHA-256/byte operations), and global `protect`/`unprotect` AES-256-GCM VSHP envelopes), top-level OS modules (`win/registry` alias of `std/winreg` (canonical `winreg-*` commands — `winreg-get "HKCU/Environment" --name "PATH"`; legacy `reg-*` aliases; `/` or `\` key-path separators), `win/acl`, `win/scheduler`, `win/accounts`, `win/creds`, `win/svc` (Windows services via `neotales.win.service`), `linux/systemd`, `linux/mounts` reading `/proc/mounts` directly, `linux/libsecret` via a Blood C FFI shim that `dlopen`s libsecret at runtime — zero subprocess, zero hard link dependency, `darwin/launchd`, `darwin/plists`, `darwin/keychain`), `std/*` engine version validation (`import std/<mod>@<range>`), `pkg/posix`, `module.vshm` typed `dep`/`deps` dependencies with SemVer range resolution + `vsh pkg` (`add`, `install`, `list`, `update`, `remove`, `sync`).
- **Milestone 2 (in progress):** Interactive REPL (`pkg/repl`) with profile/vshrc/logout startup bootstrap, multi-line buffering, persistent JSONL history, raw-mode bracketed paste / highlighting / history hints / completion menu / word navigation (`@tab`/`register-completer`/`complete-line`/`vsh complete`) and arrow-key history navigation; job control still TODO.
- **Milestone 3 (TODO):**
  - **Code signing & signed-only execution policy:** sign `.vsh`/`.vash` scripts and `module.vshm` modules, and support an execution policy that only allows signed scripts/modules to run or be imported.

## License

MIT — see [LICENSE.md](LICENSE.md).
