# VaelShell (`vsh`) editor integrations

Editor support for VaelShell (`.vsh`, `.vash`, `.vshm`) across many editors:
syntax highlighting (TextMate / Sublime Syntax / Tree-sitter / Vim
syntax / Nano / Emacs), filetype detection, and LSP via `vsh lsp`
(diagnostics, completions, hover, document symbols) wherever the
editor supports language servers.

## Install everything with one command

Four equivalent installers live here — pick whichever runtime you
already have. All four share the same flags, never touch shell
profiles (`.bashrc`, `.zshrc`, `.profile`, …), install from this
checkout's `editors/` tree into XDG / OS-native config paths, fail
cleanly (telling you to run `git submodule update --init
--recursive`) when a required submodule is empty, and support the
same `--list` / `--dry-run` / `--uninstall` / `--force` semantics:

```sh
# Bash (macOS/Linux, Git Bash on Windows) — Bash 3.2+
editors/install.sh vscode vim nano fresh neovim

# PowerShell 5.1+ / pwsh 7+ (Windows PowerShell or PowerShell 7)
.\editors\install.ps1 vscode vim nano fresh neovim

# VaelJS (vjs 0.0.0-alpha.28+) — see the permissions note below
vjs editors/install.vjs vscode vim nano fresh neovim

# VaelShell itself — works from any cwd via $SCRIPT_DIR
./vsh --clean editors/install.vsh vscode vim nano fresh neovim
```

### Or install remotely — no checkout needed (piped one-liners)

All four installers also work when fetched/piped remotely: when run from
stdin (`curl … | bash -s -- …`, `irm … | iex`) or as a standalone download
with no sibling `editors/` sources beside the script, they shallow-clone
this repository — `git clone --depth 1 --branch <ref>
--recurse-submodules --shallow-submodules` — into a temp directory, install
from the clone's `editors/` tree, and remove the temp directory on exit
(Bash `trap … EXIT`, PowerShell `finally`, VaelJS `finally`, VaelShell
`defer`). Requires `git` on `PATH` and network access. `--list`, `--help`,
and `--uninstall` never clone (they need no sources, so they work offline
even when piped). The cloned branch/tag is pinned with `VSH_REF`
(default `dev`; set it to a release tag to pin an exact version):

```sh
# Bash (Linux / macOS) — targets are passed after `bash -s --`
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- vscode neovim vim
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --all
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --dry-run vscode
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | bash -s -- --uninstall vscode
# Pin a branch/tag (VSH_REF must be on the bash side of the pipe, or exported first):
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.sh | VSH_REF=dev bash -s -- vscode
```

```powershell
# PowerShell (Windows / cross-platform) — `irm | iex` cannot take positional
# arguments, so pass targets via $env:VSH_EDITORS (comma/space separated;
# flags such as --dry-run/--force work there too):
$env:VSH_EDITORS = 'vscode,visual-studio'
irm https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.ps1 | iex
# Pin a branch/tag in the same session:
$env:VSH_REF = 'dev'
# Or download & run, which accepts flags directly:
irm https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.ps1 -OutFile install-editors.ps1
.\install-editors.ps1 vscode visual-studio --dry-run
```

```sh
# VaelJS (vjs) — direct zero-curl one-liner: --allow-remote lets vjs fetch
# and run the script from the https:// URL, and --allow-all grants the
# fs/env/sys/run access it needs (the run grant drives the `git clone`
# bootstrap; see vael.jsonc):
vjs --allow-remote --allow-all https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vjs vscode neovim vim
VSH_REF=dev vjs --allow-remote --allow-all https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vjs vscode   # pin a branch/tag
# Fallback (download first, then run the local copy):
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vjs -o /tmp/vsh-install.vjs
vjs --allow-all /tmp/vsh-install.vjs vscode neovim

# VaelShell (vsh):
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh -o /tmp/vsh-install.vsh
vsh --clean /tmp/vsh-install.vsh vscode neovim
VSH_REF=dev vsh --clean /tmp/vsh-install.vsh vscode       # pin a branch/tag
# Or piped straight into `vsh -` / `vsh -s` (stdin script execution; args after `--` are the script's):
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh - vscode neovim vim
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh -s -- --dry-run vscode
```

Shared flags (all four scripts):

| Flag | Meaning |
| --- | --- |
| `--list` | List all supported editor targets |
| `--help`, `-h` | Show usage |
| `<editor>...` | One or more editor names (see the table below) |
| `--all` | Install all applicable editors (`visual-studio` is included only on Windows) |
| `--dry-run`, `-n` | Log planned operations without modifying disk |
| `--uninstall` | Remove only the installed VaelShell files/directories |
| `--force` | Overwrite existing installed VaelShell files |

Without `--force`, an already-installed destination is skipped (not
overwritten) and reported. Uninstall removes only what the installer
put there — e.g. for Neovim/Vim it deletes the three
`vaelshell.*` files and leaves the rest of your config untouched; for
Nano it never edits `~/.nanorc` (it only prints the one-line
`include` reminder).

Runtime notes:

- **VaelJS:** `vjs` is deny-by-default (no fs/env/sys/run access without a
  grant), so [`vael.jsonc`](vael.jsonc) in this directory grants
  exactly the `fs`/`env`/`sys`/`run` access `install.vjs` needs for plain
  `vjs editors/install.vjs …` runs (manifest discovery walks up from
  the entry file; the `run` grant is only for the remote-bootstrap
  `git clone`). `vjs --allow-all editors/install.vjs …` is
  equivalent, and is required for a standalone download in `/tmp`
  (no manifest beside it) and for the direct
  `vjs --allow-remote --allow-all https://…/editors/install.vjs …`
  one-liner above. The script targets the
  `node:fs`/`node:path`/`node:os`/`node:process`/`node:child_process`
  surface of vjs 0.0.0-alpha.28.
- **VaelShell:** the `vsh` CLI consumes its own flags before the
  script sees its arguments — notably `--dry-run` (its filesystem
  sandbox flag, which also prevents writes) and `-h`/`--help` (the
  `vsh` help text). For this script's *own* planning output and help,
  separate them with `--`, e.g.
  `./vsh --clean editors/install.vsh -- --dry-run vscode vim nano`.
  A plain `--dry-run` still results in no disk modifications (the
  vsh sandbox turns the writes into logged no-ops).
- **PowerShell:** both `-DryRun`/`-List`/… and `--dry-run`/`--list`/…
  spellings are accepted (the script parses its arguments itself for
  consistent GNU-style flags).

## Editors

| Directory | Editor | Install target | Notes |
| --- | --- | --- | --- |
| [`vscode/`](vscode/) (submodule) | VS Code, Cursor, Windsurf, VSCodium (`visual-studio` TextMate fallback too) | `~/.vscode/extensions/vaelshell` (per-flavour `~/.cursor/…`, `~/.codeium/windsurf/…`, `~/.vscode-oss/…`; Windows `%USERPROFILE%\.vscode\extensions\vaelshell`) | Language + LSP extension and reusable TextMate grammar; bundle reused by JetBrains and Visual Studio |
| [`visual-studio/`](visual-studio/) (submodule) | Visual Studio 2022/2026 (Windows) | VSIX, or TextMate-only copy to `%USERPROFILE%\.vs\Extensions\vaelshell` | Full VSIX gives `vsh lsp`; the installer's copy is highlighting-only |
| [`neovim/`](neovim/) (submodule) | Neovim | `$XDG_CONFIG_HOME/nvim/{ftdetect,syntax,ftplugin}` (Windows `%LOCALAPPDATA%\nvim`) | ftdetect + syntax + ftplugin starting `vsh lsp` |
| [`vim/`](vim/) | Classic Vim | `~/.vim/{ftdetect,syntax,ftplugin}` (Windows `~/vimfiles`) | Pure Vimscript (no Lua): ftdetect, syntax, ftplugin; `vsh lsp` via an optional plugin (see its README). Strict POSIX `vi`/`nvi`/BusyBox `vi` has no syntax engine — where `vi` → Vim it works out of the box |
| [`nano/`](nano/) | GNU Nano | `~/.nano/vaelshell.nanorc` (+ you add the `include` line to `~/.nanorc`) | Syntax highlighting only |
| [`fresh/`](fresh/) (submodule) | Fresh (`sinelaw/fresh`) | `$XDG_CONFIG_HOME/fresh/packages/vaelshell-fresh` | Grammar, comment/indent rules, `vsh lsp` (`autoStart`) |
| [`ttt/`](ttt/) | TTT | `$XDG_CONFIG_HOME/ttt/grammars/vaelshell.tmLanguage.json` | Synced TextMate grammar copy |
| [`helix/`](helix/) + [`tree-sitter/`](tree-sitter/) (submodule) | Helix | `$XDG_CONFIG_HOME/helix/runtime/queries/vaelshell/highlights.scm` (+ merge `helix/languages.toml` yourself) | Tree-sitter grammar pinned to `vaelworks/tree-sitter-vaelshell` |
| [`sublime/`](sublime/) (submodule) | Sublime Text ([`vaelworks/sublime-vaelshell`](https://github.com/vaelworks/sublime-vaelshell)) | `Packages/User/vaelshell.sublime-syntax` (Linux `~/.config/sublime-text/…`, macOS `~/Library/Application Support/…`, Windows `%APPDATA%\Sublime Text\…`) | Standalone repo consumed as the `editors/sublime` submodule (like the other seven editor submodules); also drives `bat`/`delta` (next row) |
| [`sublime/`](sublime/) (same file) | `bat` / `delta` | `$XDG_CONFIG_HOME/bat/syntaxes/vaelshell.sublime-syntax`, then `bat cache --build` | Verbatim Sublime-syntax grammar |
| [`emacs/`](emacs/) | Emacs 29+ | `$XDG_CONFIG_HOME/emacs/lisp/vaelshell-ts-mode.el` (or `~/.emacs.d/lisp/`) | `treesit` mode + optional `eglot`/`vsh lsp` |
| [`zed/`](zed/) (submodule) | Zed | `$XDG_CONFIG_HOME/zed/extensions/work/vaelshell` (or *Install Dev Extension* → `editors/zed`) | Dev-extension manifest + language config |
| [`jetbrains/`](jetbrains/) (in-tree guide) | JetBrains IDEs | `$XDG_DATA_HOME/vaelshell/jetbrains-textmate-bundle` (Windows `%LOCALAPPDATA%\vaelshell\jetbrains-textmate-bundle`), then add that exact path under *Settings → Editor → TextMate Bundles* | Built-in TextMate Bundles pointed at the VS Code bundle; LSP via LSP4IJ |
| [`openidea/`](openidea/) (submodule) | OpenIDEA ([`vaelworks/openidea-vaelshell`](https://github.com/vaelworks/openidea-vaelshell)) | Linked locally via `openidea-plugin link` from this checkout (or packaged as a `.oiplugin` for [`l0ng-ai/openidea-plugins`](https://github.com/l0ng-ai/openidea-plugins)) — not installed by copying loose files | Language definition (`.vsh`/`.vash`/`.vshm` + `vsh` shebang), `vsh lsp` wiring, snippets, and file templates; standalone repo consumed as the `editors/openidea` submodule (one of eight editor submodules) |

Each linked directory's README has the full manual setup (settings,
LSP wiring, troubleshooting) for that editor.
