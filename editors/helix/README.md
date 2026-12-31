# VaelShell (`vsh`) for Helix

Tree-sitter syntax highlighting and LSP support for VaelShell (`.vsh`, `.vash`, `.vshm`) in [Helix](https://helix-editor.com), reusing the standalone Tree-sitter grammar in [`editors/tree-sitter/`](../tree-sitter/) (`vaelworks/tree-sitter-vaelshell`) and the `vsh lsp` server.

## Contents

- `languages.toml` — ready-to-merge Helix config: the `vaelshell` language (`vsh`/`vash`/`vshm` file-types, `vsh` shebang, `//` comment-token), the `vaelshell-lsp` language server (`vsh lsp`), and the `vaelshell` grammar pinned to `vaelworks/tree-sitter-vaelshell` at rev `3860f06c699d2eafa66b967ecfacea210a6c7c4a`.

## Prerequisites

Build and install `vsh` so it is available on your `PATH`:

```sh
blood build vaelshell.cli.main -o ./vsh
install -m755 ./vsh ~/.local/bin/vsh
```

## Merge `languages.toml`

Append this directory's `languages.toml` to your Helix config (create the directory/file first if needed). If you already have a `vaelshell` language, `vaelshell-lsp` server, or `vaelshell` grammar entry, merge by hand instead of appending a duplicate:

```sh
mkdir -p ~/.config/helix
cat editors/helix/languages.toml >> ~/.config/helix/languages.toml
```

The merged entries are:

```toml
[language-server.vaelshell-lsp]
command = "vsh"
args = ["lsp"]

[[language]]
name = "vaelshell"
scope = "source.vsh"
file-types = ["vsh", "vash", "vshm"]
shebangs = ["vsh"]
comment-token = "//"
grammar = "vaelshell"
language-servers = ["vaelshell-lsp"]

[[grammar]]
name = "vaelshell"
source = { git = "https://github.com/vaelworks/tree-sitter-vaelshell", rev = "3860f06c699d2eafa66b967ecfacea210a6c7c4a" }
```

## Fetch and build the grammar

```sh
hx --grammar fetch && hx --grammar build
```

## Install the highlight queries

Helix does not ship VaelShell queries, so copy the grammar's shared queries into your Helix runtime:

```sh
mkdir -p ~/.config/helix/runtime/queries/vaelshell
cp editors/tree-sitter/queries/highlights.scm ~/.config/helix/runtime/queries/vaelshell/highlights.scm
```

Restart Helix and open a `.vsh`/`.vash`/`.vshm` file (or a `#!/usr/bin/env vsh` script) to verify highlighting; `vsh lsp` then provides diagnostics, completions, hover, and document symbols.

> To move to a newer grammar rev, bump `rev` in `[[grammar]]`, re-run `hx --grammar fetch && hx --grammar build`, and re-copy `highlights.scm` from the updated [`editors/tree-sitter/`](../tree-sitter/) submodule.
