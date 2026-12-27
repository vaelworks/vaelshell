# VaelShell (`vsh`) for Visual Studio

Syntax highlighting for VaelShell (`.vsh`, `.vshm`) in Visual Studio 2022/2026 on Windows, via Visual Studio's native TextMate grammar support. This reuses the existing VS Code bundle (`editors/vscode/`) — no separate grammar is maintained here.

> This gives you highlighting only. Visual Studio's native TextMate support does not start `vsh lsp` (diagnostics/completions/hover/symbols); for those, use VS Code or another editor in [`editors/`](../). Build and put `vsh` on your `PATH` anyway if you want it available from the VS Developer Command Prompt:
>
> ```powershell
> blood build vaelshell.cli.main -o .\vsh.exe
> ```

## Install

Copy `editors/vscode/` into `%USERPROFILE%\.vs\Extensions\vaelshell\`, then restart Visual Studio. Any one of the following, run from the repo root:

### PowerShell

```powershell
$dest = "$env:USERPROFILE\.vs\Extensions\vaelshell"
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item -Recurse -Force .\editors\vscode\* $dest
```

### cmd

```bat
mkdir %USERPROFILE%\.vs\Extensions\vaelshell 2>nul
xcopy /E /Y /I editors\vscode\* %USERPROFILE%\.vs\Extensions\vaelshell\
```

### vsh

From inside `vsh` (REPL or a script), the copy is a one-liner once `std/fs` is imported (`cp-all` recursively copies a directory tree):

```vsh
import std/fs
cp-all("editors/vscode", "$host.HOME/.vs/Extensions/vaelshell")
```

## Verify

Restart Visual Studio 2022/2026 and open any `.vsh` or `.vshm` file (or a file whose first line is `#!/usr/bin/env vsh`). Highlighting comes from `editors/vscode/package.json`, which declares the `vaelshell` language (`.vsh`/`.vshm` extensions, `firstLine: "^#!.*\\bvsh\\b"`) and its grammar at `syntaxes/vaelshell.tmLanguage.json` (`scopeName: "source.vsh"`).

To update later, re-run the copy above (it overwrites), then restart Visual Studio. To remove, delete `%USERPROFILE%\.vs\Extensions\vaelshell\` and restart.
