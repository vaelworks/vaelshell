" VaelShell filetype detection for classic Vim (pure Vimscript, no Lua).
" Maps *.vsh / *.vash / *.vshm, and files whose shebang names vsh
" (e.g. #!/usr/bin/env vsh), to the `vaelshell` filetype.

augroup VaelShellFtdetect
  autocmd!
  autocmd BufNewFile,BufRead *.vsh,*.vash,*.vshm setfiletype vaelshell
  " Shebang (^#!.*\bvsh\b in other regex engines; in Vimscript the word
  " boundary is \<...\>, since \b is a literal backspace there).
  autocmd BufNewFile,BufRead * if getline(1) =~ '^#!.*\<vsh\>' | setfiletype vaelshell | endif
augroup END
