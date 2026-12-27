# VaelShell (`vsh`) for GNU Nano

Syntax highlighting for VaelShell (`.vsh`, `.vshm`) in GNU Nano.

## Contents

- `vaelshell.nanorc` — `syntax "vaelshell" "\.vshm?$"` rules with a `^#!.*\bvsh\b` header (shebang) match and `//` comments, covering keywords, types, attributes (`@help`, `@example`, `@alias`, `@index`, `@in`, `@desc`, `@tab`), reserved globals, `$vars`, numbers/durations, operators, flags, strings, heredoc openers, and comments.

## Install

Copy the syntax file and include it from your `~/.nanorc`:

```sh
mkdir -p ~/.nano
cp editors/nano/vaelshell.nanorc ~/.nano/vaelshell.nanorc
printf '%s\n' 'include "~/.nano/vaelshell.nanorc"' >> ~/.nanorc
```

(Or add the line `include "~/.nano/vaelshell.nanorc"` to `~/.nanorc` by hand, or symlink `editors/nano/vaelshell.nanorc` to `~/.nano/vaelshell.nanorc` during development.)

Then open any `.vsh`/`.vshm` file — or a file whose first line is `#!/usr/bin/env vsh` — with `nano`:

```sh
nano script.vsh
```
