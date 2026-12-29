" VaelShell ftplugin for classic Vim (pure Vimscript, no Lua).
" Sets // comments and 2-space indentation for VaelShell buffers.
" LSP is intentionally not started here: classic Vim has no built-in LSP
" client, so wire up `vsh lsp` with a plugin such as yegappan/lsp or
" prabirshrestha/vim-lsp instead (see README.md in this directory).

if exists("b:did_ftplugin")
  finish
endif
let b:did_ftplugin = 1

setlocal commentstring=//\ %s
setlocal shiftwidth=2
setlocal tabstop=2
setlocal softtabstop=2
setlocal expandtab

let s:vaelshell_undo_ftplugin = "setlocal commentstring< shiftwidth< tabstop< softtabstop< expandtab<"
if exists("b:undo_ftplugin")
  let b:undo_ftplugin .= " | " . s:vaelshell_undo_ftplugin
else
  let b:undo_ftplugin = s:vaelshell_undo_ftplugin
endif
unlet s:vaelshell_undo_ftplugin
