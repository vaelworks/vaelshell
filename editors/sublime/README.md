# VaelShell (`vsh`) for Sublime Text (and `bat`/`delta`)

Syntax highlighting and LSP support for VaelShell (`.vsh`, `.vshm`) in [Sublime Text](https://www.sublimetext.com), reusing the Sublime syntax grammar (copied verbatim from [`editors/fresh/grammars/vaelshell.sublime-syntax`](../fresh/grammars/vaelshell.sublime-syntax)) and the `vsh lsp` server. The same grammar file also drives highlighting in `bat` (and tools using bat's asset cache, such as `delta`).

## Contents

- `vaelshell.sublime-syntax` — Sublime-syntax grammar (`file_extensions: [vsh, vshm]`, `scope: source.vsh`) covering shebangs, comments, heredocs, strings & interpolations, attributes, keywords, types, reserved globals/`$vars`, numbers/durations, flags, and pipes/redirects. Keep it in sync with the Fresh copy: `cp ../fresh/grammars/vaelshell.sublime-syntax vaelshell.sublime-syntax`.

## Prerequisites

Build and install `vsh` so it is available on your `PATH`:

```sh
blood build vaelshell.cli.main -o ./vsh
install -m755 ./vsh ~/.local/bin/vsh
```

## Sublime Text: install the syntax

1. **Preferences → Browse Packages…** to open your `Packages/` folder, then open (or create) the `User/` folder inside it.
2. Copy `vaelshell.sublime-syntax` into `Packages/User/`:

   ```sh
   cp editors/sublime/vaelshell.sublime-syntax \
     ~/.config/sublime-text/Packages/User/    # Linux; macOS/Windows: the Packages/User folder opened above
   ```

3. Restart Sublime Text (or just reopen the file), then open any `.vsh`/`.vshm` file — or use **Preferences → Settings – Syntax Specific** / the `VaelShell` entry in the syntax selector (bottom-right status bar) to confirm it is picked up. Files with a `#!/usr/bin/env vsh` first line are matched by the grammar's shebang context as well.

## Sublime Text: LSP (`vsh lsp`)

Install the **LSP** package from Package Control (**Preferences → Package Control → Install Package → LSP**), then add the server via **Preferences → Package Settings → LSP → Settings** (`LSP.sublime-settings`):

```json
{
    "clients": {
        "vaelshell-lsp": {
            "command": ["vsh", "lsp"],
            "selector": "source.vsh",
            "enabled": true
        }
    }
}
```

(If your LSP version uses the older `languages`/`initialization_options` shape, adapt the keys — the server is always `vsh` + `lsp`, scoped to `source.vsh`.) Once enabled, `vsh lsp` provides diagnostics, completions, hover, and document symbols for `.vsh`/`.vshm` files.

## `bat` & `delta`

`bat` loads custom syntaxes from its config dir; the rebuilt cache is also what `delta` consults for syntax highlighting when it uses bat's assets:

```sh
mkdir -p "$(bat --config-dir)/syntaxes"
cp editors/sublime/vaelshell.sublime-syntax "$(bat --config-dir)/syntaxes/"
bat cache --build
```

Then verify with `bat --language=VaelShell demo.vsh` (or `bat demo.vsh` — the grammar's `file_extensions` already cover `vsh`/`vshm`), and page diffs containing `.vsh` files through `delta` as usual, e.g. `git diff | delta`.
