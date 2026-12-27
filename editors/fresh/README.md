# VaelShell (`vsh`) for Fresh

Syntax highlighting and LSP support for VaelShell (`.vsh`, `.vshm`) in [Fresh](https://github.com/sinelaw/fresh) (`sinelaw/fresh`), using a Sublime Text syntax grammar and the `vsh lsp` language server.

## Contents

- `package.json` — Fresh language-pack manifest: registers the `vaelshell` grammar for `vsh`/`vshm` files, the `//` comment / indent language rules, and the `vsh lsp` language server (`autoStart: true`).
- `grammars/vaelshell.sublime-syntax` — Sublime-syntax grammar covering shebangs, comments, heredocs (`<<EOF`, `<<'EOF'`, `<<"EOF"`, `<<-EOF`), strings & interpolations, attributes, keywords, types, reserved globals/`$vars`, numbers/durations, flags, and pipes/redirects.

## Prerequisites

Build and install `vsh` so it is available on your `PATH`:

```sh
blood build vaelshell.cli.main -o ./vsh
# install ./vsh somewhere on PATH, e.g.:
install -m755 ./vsh ~/.local/bin/vsh
```

## Install

Copy (or symlink) this directory into Fresh's language-pack / packages directory, keeping `package.json` and `grammars/` together:

```sh
mkdir -p ~/.config/fresh/packages
cp -r editors/fresh ~/.config/fresh/packages/vaelshell-fresh
# or, during development:
ln -s "$PWD/editors/fresh" ~/.config/fresh/packages/vaelshell-fresh
```

Restart Fresh, then open any `.vsh` or `.vshm` file (or a file starting with `#!/usr/bin/env vsh`). The `vsh lsp` server is started automatically (diagnostics, completion, hover, document symbols).

If your Fresh build expects user languages/plugins elsewhere, point it at this directory: the manifest entry that matters is `fresh.grammar` → `grammars/vaelshell.sublime-syntax`, `fresh.language` for comment/indent rules, and `fresh.lsp` → `{ "command": "vsh", "args": ["lsp"], "autoStart": true }`.
