# VaelShell (`vsh`) for classic Vim

Editor support for VaelShell (`.vsh`, `.vash`, `.vshm`) in classic Vim: filetype
detection, syntax highlighting, and comment/indent settings — in pure
Vimscript, with no Lua dependency, so it works in every Vim version
that has a syntax engine.

## Contents

- `ftdetect/vaelshell.vim` — maps `*.vsh`/`*.vash`/`*.vshm` and the
  `^#!.*\bvsh\b` shebang (e.g. `#!/usr/bin/env vsh`; written in
  Vimscript regex as `^#!.*\<vsh\>`, since `\b` means a literal
  backspace in Vim whereas `\<`/`\>` are its word boundaries) to the
  `vaelshell` filetype via
  `autocmd BufRead,BufNewFile … setfiletype vaelshell`.
- `syntax/vaelshell.vim` — verbatim copy of
  [`../neovim/syntax/vaelshell.vim`](../neovim/syntax/vaelshell.vim),
  covering all VaelShell keywords, types, attributes, reserved globals,
  `$vars`, heredocs, strings/interpolations, comments, numbers/durations,
  operators, and flags. Keep the two copies in sync:
  `cp ../neovim/syntax/vaelshell.vim syntax/vaelshell.vim`.
- `ftplugin/vaelshell.vim` — sets `commentstring=// %s`,
  `shiftwidth=2`, `tabstop=2`, `softtabstop=2`, and `expandtab`, with
  a matching `b:undo_ftplugin` so the settings are cleaned up when the
  buffer's filetype changes away from `vaelshell`.

## Install into `~/.vim`

Copy (or symlink) the three trees into your Vim runtime directory —
`~/.vim/` on Unix/macOS, `~/vimfiles/` on Windows:

```sh
mkdir -p ~/.vim/ftdetect ~/.vim/syntax ~/.vim/ftplugin
cp editors/vim/ftdetect/vaelshell.vim ~/.vim/ftdetect/
cp editors/vim/syntax/vaelshell.vim    ~/.vim/syntax/
cp editors/vim/ftplugin/vaelshell.vim  ~/.vim/ftplugin/
```

Or use the cross-platform installer from the repository root (also
installs every other editor — see [`../README.md`](../README.md)):

```sh
editors/install.sh vim
# Windows (Git Bash / PowerShell / vjs / vsh equivalents also work):
editors/install.sh --dry-run vim   # preview the exact paths first
```

Restart Vim and open a `.vsh`/`.vash`/`.vshm` file (or a script whose first
line is `#!/usr/bin/env vsh`) to verify highlighting. To uninstall,
delete the three `vaelshell.vim` files again, or run
`editors/install.sh --uninstall vim`.

## LSP (`vsh lsp`) — optional

Classic Vim has no built-in LSP client (unlike Neovim's
`vim.lsp.start`), so the ftplugin deliberately does not try to start
`vsh lsp`. With an LSP plugin installed, register the server yourself.

With [yegappan/lsp](https://github.com/yegappan/lsp) (in your
`~/.vimrc`, after the plugin loads):

```vim
if executable('vsh')
  call LspAddServer([#{
    \   name: 'vaelshell-lsp',
    \   filetype: 'vaelshell',
    \   path: 'vsh',
    \   args: ['lsp'],
    \ }])
endif
```

With [prabirshrestha/vim-lsp](https://github.com/prabirshrestha/vim-lsp):

```vim
if executable('vsh')
  augroup VaelShellLsp
    autocmd!
    autocmd User lsp_setup call lsp#register_server({
          \ 'name': 'vaelshell-lsp',
          \ 'filetype': 'vaelshell',
          \ 'path': 'vsh',
          \ 'args': ['lsp'],
          \ 'root_uri': { info -> lsp#utils#find_nearest_parent_file_directory(lsp#utils#get_buffer_path(), 'module.vshm') . '/' },
          \ })
  augroup END
endif
```

Either way the server spawned is `vsh lsp` (so `vsh` must be on your
`PATH`), providing diagnostics, completions, hover, and document
symbols for `.vsh`/`.vash`/`.vshm` files.

## A note on `vi`, `nvi`, and BusyBox `vi`

Strict POSIX `vi` — `nvi`, BusyBox `vi`, and similar minimal editors —
has **no syntax highlighting engine at all**: there is no
`syntax/`/`ftplugin/` mechanism to load, so these files cannot give
such editors highlighting, and there is nothing to install for them.
On systems where `vi` is a symlink to Vim (the common case on modern
Linux distributions and macOS), `vi` **is** Vim and the `~/.vim/`
install above works out of the box. For a full editor with
highlighting, use Vim (this directory), Neovim
([`../neovim/`](../neovim/)), or any other editor covered by
[`../README.md`](../README.md).
