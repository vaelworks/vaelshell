# VaelShell (`vsh`) for TTT

Syntax highlighting and LSP support for VaelShell (`.vsh`, `.vash`, `.vshm`) in [TTT](https://github.com/eugenioenko/ttt) (`eugenioenko/ttt`).

## Contents

- `vaelshell.tmLanguage.json` — a synced copy of [`../vscode/syntaxes/vaelshell.tmLanguage.json`](../vscode/syntaxes/vaelshell.tmLanguage.json) (`scopeName: "source.vsh"`). Keep the two in sync when the language changes: `cp ../vscode/syntaxes/vaelshell.tmLanguage.json vaelshell.tmLanguage.json`.

## Prerequisites

Build and install `vsh` so it is available on your `PATH`:

```sh
blood build vaelshell.cli.main -o ./vsh
install -m755 ./vsh ~/.local/bin/vsh
```

## Register the TextMate grammar in TTT

Point TTT at the grammar file for the `vaelshell` language / `source.vsh` scope, with `.vsh`, `.vash`, and `.vshm` file extensions (the grammar already declares `fileTypes: ["vsh", "vash", "vshm"]` and `firstLineMatch: "^#!.*\\bvsh\\b"`). Depending on your TTT configuration, either:

1. copy/symlink the grammar into TTT's grammars directory:

   ```sh
   cp editors/ttt/vaelshell.tmLanguage.json ~/.config/ttt/grammars/
   # or symlink during development:
   ln -s "$PWD/editors/ttt/vaelshell.tmLanguage.json" ~/.config/ttt/grammars/vaelshell.tmLanguage.json
   ```

2. or reference it directly by path in TTT's language/grammar registration, e.g.:

   ```json
   {
     "language": "vaelshell",
     "scopeName": "source.vsh",
     "grammar": "editors/ttt/vaelshell.tmLanguage.json",
     "extensions": ["vsh", "vash", "vshm"]
   }
   ```

Restart TTT and open a `.vsh`, `.vash`, or `.vshm` file to verify highlighting.

## Register the `vsh` LSP server in TTT

Register a language server named `vaelshell-lsp` that runs `vsh lsp` for the `vaelshell` language:

```json
{
  "languageServers": {
    "vaelshell-lsp": {
      "command": "vsh",
      "args": ["lsp"],
      "languages": ["vaelshell"]
    }
  }
}
```

(Adapt the exact key names to your TTT version's settings schema if they differ; the server binary and arguments are always `vsh` + `lsp`.) Once registered, TTT provides `vsh lsp` diagnostics, completion, hover, and document symbols for `.vsh`/`.vash`/`.vshm` files.
