# VaelShell (`vsh`) Editor & LSP Support

This directory contains the VaelShell TextMate grammar (`syntaxes/vaelshell.tmLanguage.json`), language configuration, and VS Code Language Server Protocol (LSP) client extension powered by `vsh lsp`.

## Prerequisites

Build and install `vsh` so it is available on your `PATH`:

```sh
blood build vaelshell.cli.main -o ./vsh
```

Verify the language server starts cleanly:

```sh
vsh --help
```

## VS Code / Cursor / Windsurf

### Local symlink (development)

```sh
cd editors/vscode
npm install
ln -s "$(pwd)" ~/.vscode/extensions/vaelshell
```

(For Cursor, symlink to `~/.cursor/extensions/vaelshell`; for Windsurf, symlink to `~/.windsurf/extensions/vaelshell`.)

### Package as `.vsix`

```sh
cd editors/vscode
npm install
npx @vscode/vsce package
code --install-extension vaelshell-0.1.0.vsix
```

### Settings

- `vaelshell.lsp.enable` (default: `true`): Enable or disable `vsh lsp`.
- `vaelshell.lsp.path` (default: `"vsh"`): Path to the `vsh` binary.
- `vaelshell.lsp.args` (default: `["lsp"]`): Arguments passed to `vsh`.

## Neovim

Using Neovim's built-in LSP client (`vim.lsp.start`):

```lua
vim.filetype.add({
  extension = {
    vsh = "vaelshell",
    vshm = "vaelshell",
  },
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "vaelshell",
  callback = function(args)
    vim.lsp.start({
      name = "vaelshell-lsp",
      cmd = { "vsh", "lsp" },
      root_dir = vim.fs.root(args.buf, { "module.vshm", ".git" }),
    })
  end,
})
```

## Helix

Add to `~/.config/helix/languages.toml`:

```toml
[language-server.vaelshell-lsp]
command = "vsh"
args = ["lsp"]

[[language]]
name = "vaelshell"
scope = "source.vsh"
file-types = ["vsh", "vshm"]
shebangs = ["vsh"]
comment-token = "//"
language-servers = ["vaelshell-lsp"]
```

## Zed

Configure a custom language server in your Zed `settings.json` pointing to `vsh lsp` for `.vsh` and `.vshm` files, or bundle `syntaxes/vaelshell.tmLanguage.json` in a Zed extension.

## Reusing the TextMate Grammar

`syntaxes/vaelshell.tmLanguage.json` (`scopeName: "source.vsh"`) is a standard JSON TextMate grammar and can be reused directly in Sublime Text, Shiki, TextMate, Bat, and other TextMate-compatible highlighters.
