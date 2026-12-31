# VaelShell (`vsh`) for JetBrains IDEs

Syntax highlighting and LSP support for VaelShell (`.vsh`, `.vash`, `.vshm`) in JetBrains IDEs — IntelliJ IDEA, Rider, WebStorm, CLion, GoLand, RustRover, and PyCharm. No JetBrains-specific grammar or server is needed: both pieces reuse what already ships in this repo.

- **Highlighting:** the built-in **TextMate Bundles** plugin, pointed at [`editors/vscode/`](../vscode/).
- **LSP:** the **LSP4IJ** plugin, pointed at `vsh lsp`.

## Prerequisites

Build and install `vsh` so it is available on your `PATH` (the LSP server is the `lsp` subcommand of the `vsh` binary):

```sh
blood build vaelshell.cli.main -o ./vsh
install -m755 ./vsh ~/.local/bin/vsh   # Windows: copy vsh.exe onto your PATH instead
vsh --help
```

## 1. TextMate grammar (built-in TextMate Bundles plugin)

The TextMate Bundles plugin ships with the IDEs. Enable it if needed (**Settings/Preferences → Plugins → Installed → TextMate Bundles**), then register the VS Code bundle from this repo:

1. **Settings/Preferences → Editor → TextMate Bundles**.
2. Click **`+`** / **Add…** and select the **`editors/vscode/`** directory (the folder containing `package.json` — not the `syntaxes/` folder and not the grammar file itself).
3. **Apply / OK**, then restart the IDE (or reopen the file).

That directory's `package.json` already declares everything JetBrains needs:

```json
{
  "contributes": {
    "languages": [
      { "id": "vaelshell", "extensions": [".vsh", ".vash", ".vshm"], "firstLine": "^#!.*\\bvsh\\b" }
    ],
    "grammars": [
      { "language": "vaelshell", "scopeName": "source.vsh", "path": "./syntaxes/vaelshell.tmLanguage.json" }
    ]
  }
}
```

So `.vsh`/`.vash`/`.vshm` files (and `#!/usr/bin/env vsh` scripts) are highlighted directly from `editors/vscode/syntaxes/vaelshell.tmLanguage.json`.

## 2. LSP (LSP4IJ plugin)

Install **LSP4IJ** (by Red Hat) from **Settings/Preferences → Plugins → Marketplace**, then register a generic (non-template) language server:

1. **Settings/Preferences → Languages & Frameworks → Language Servers → `+`** (new server; exact labels vary slightly between LSP4IJ versions).
2. Fill in:
   - **Name:** `vaelshell-lsp` (any label you like)
   - **Command:** `vsh lsp` — or the absolute path to your `vsh` binary plus the `lsp` argument (e.g. `/path/to/vsh lsp`, or `C:\path\to\vsh.exe lsp` on Windows) if `vsh` is not on the IDE's `PATH`
   - **Working directory:** `$ProjectFileDir$` (the project root; leave the IDE default)
3. **Mappings:** add the file extensions **`vsh`**, **`vash`**, and **`vshm`** (the mapping tab/section in the server dialog) so the server starts for `.vsh`/`.vash`/`.vshm` files.
4. **OK / Apply**, then open a `.vsh`/`.vash` file. Use the server restart action (**Settings → Languages & Frameworks → Language Servers**, or the LSP4IJ status-bar widget) if you change the command later.

`vsh lsp` provides **diagnostics, completions, hover, and document symbols** for `.vsh`/`.vash`/`.vshm` files — the same feature set (`completionProvider`, `hoverProvider`, published diagnostics, document symbols) exercised by the tests in `pkg/lsp/`.

> The steps above are identical in IntelliJ IDEA, Rider, WebStorm, CLion, GoLand, RustRover, and PyCharm; only the IDE name and some settings labels differ by version.
