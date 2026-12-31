# VaelShell (`vsh`) for Emacs 29+

A `treesit`-based major mode for VaelShell (`.vsh`, `.vash`, `.vshm`) in Emacs 29+, with optional LSP via the built-in `eglot` client and the `vsh lsp` server. Highlighting comes from the standalone Tree-sitter grammar in [`editors/tree-sitter/`](../tree-sitter/) (`vaelworks/tree-sitter-vaelshell`); until that grammar is installed the mode falls back to a small regexp font-lock table.

## Contents

- `vaelshell-ts-mode.el` — the mode: registers the `vaelshell` Tree-sitter grammar source, defines `vaelshell-ts-mode` (`//` line comments and `/* ... */` block comments, Tree-sitter font-lock rules, regexp fallback), maps `\.v\(a?sh\|shm\)\'` files and `vsh` shebang scripts to it, and (optionally, only when `eglot` is loaded) registers `("vsh" "lsp")` in `eglot-server-programs`.

## Prerequisites

- Emacs 29.1 or newer (built with Tree-sitter support).
- Build and install `vsh` so it is available on your `PATH` (only needed for `eglot`):

  ```sh
  blood build vaelshell.cli.main -o ./vsh
  install -m755 ./vsh ~/.local/bin/vsh
  ```

## Install

Copy or symlink `vaelshell-ts-mode.el` onto your `load-path` and load it:

```sh
mkdir -p ~/.config/emacs/lisp
cp editors/emacs/vaelshell-ts-mode.el ~/.config/emacs/lisp/
# or, during development:
ln -s "$PWD/editors/emacs/vaelshell-ts-mode.el" ~/.config/emacs/lisp/vaelshell-ts-mode.el
```

```elisp
(add-to-list 'load-path "~/.config/emacs/lisp")
(require 'vaelshell-ts-mode)
```

Opening a `.vsh`, `.vash`, or `.vshm` file (or an extensionless file with `#!/usr/bin/env vsh` in its first line, via `interpreter-mode-alist`) now activates `vaelshell-ts-mode`.

## Install the Tree-sitter grammar

The mode registers this source in `treesit-language-source-alist` (pinned to the same rev as the Helix setup in [`../helix/`](../helix/languages.toml)):

```elisp
(vaelshell "https://github.com/vaelworks/tree-sitter-vaelshell"
           "3860f06c699d2eafa66b967ecfacea210a6c7c4a")
```

Install it with:

```text
M-x treesit-install-language-grammar RET vaelshell RET
```

Reopen the buffer (or `M-x treesit-major-mode-setup` in an existing one) to switch from the regexp fallback to Tree-sitter highlighting. A C compiler and Tree-sitter development headers must be available for the grammar build, as with any `treesit` grammar.

## LSP with eglot (optional)

Loading this file already teaches `eglot` how to start the server for the mode (`vaelshell-ts-mode` → `("vsh" "lsp")`) — but only once `eglot` itself is loaded, and it does not start the server on its own. To get diagnostics, completions, hover, and document symbols automatically, start `eglot` from the mode hook:

```elisp
(require 'eglot)
(add-hook 'vaelshell-ts-mode-hook #'eglot-ensure)
```

Equivalently, register the server by hand if you load `eglot` before this mode's `with-eval-after-load` can fire:

```elisp
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '(vaelshell-ts-mode . ("vsh" "lsp"))))
```
