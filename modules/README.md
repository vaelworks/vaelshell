# VaelShell completion packs (`modules/`)

Standalone [VaelShell](../README.md) modules that register rich tab
completion for external commands. Each pack carries a Docopt help text
(`Usage:` patterns + an `Options:` section) which the built-in
`register-docopt-completer` parses into subcommands, flags (with
descriptions), and `<placeholder>` slots, plus optional dynamic resolvers
that query the live tool (branches, containers, namespaces, themes, …).

| Pack | Directory | Commands completed |
| --- | --- | --- |
| POSIX | `completions-posix/` | `ls`, `cp`, `mv`, `rm`, `mkdir`, `chmod`, `chown`, `grep`, `find`, `tar`, `curl`, `ssh`, `ln`, `sort`, `head`, `tail`, `du`, `df` |
| Git | `completions-git/` | `git` (nested `remote add`, `worktree add`; dynamic `<branch>`/`<remote>`/`<tag>`/`<ref>`) |
| Docker | `completions-docker/` | `docker` (nested `container ls`, `compose up`, …; dynamic `<container>`/`<image>`/`<network>`/`<volume>`) |
| Kubernetes | `completions-k8s/` | `kubectl` (`<resource>` choices; dynamic `<namespace>`/`<pod>`/`<context>`) |
| bat | `completions-bat/` | `bat` (dynamic `<theme>`/`<language>`) |
| zoxide | `completions-zoxide/` | `zoxide`, `z`, `zi` (dynamic `<dir>` from `zoxide query -l`) |

Every pack is `{module.vshm, <name>.vsh}` and exports one function,
`register-<name>-completions()`, which registers the completers. Importing a
pack also calls that function once, so completions are live immediately;
calling it again later (e.g. after `cd`) simply re-registers.

## Use a pack from your `vshrc`

Clone this repository somewhere stable, point `VSH_MODULES_DIR` at its
`modules/` directory, and import the packs you want in
`~/.config/vsh/vshrc.vsh` (Linux/macOS) or `%APPDATA%\vsh\vshrc.vsh`
(Windows):

```vsh
export VSH_MODULES_DIR := "/path/to/vaelshell/modules"

import completions-git
import completions-docker
import completions-bat

// Optional explicit call (import already auto-registers):
register-git-completions
```

Or skip the module system and `source` a pack file directly:

```vsh
source "/path/to/vaelshell/modules/completions-git/git.vsh"
```

## Install a pack with `vsh pkg add`

Packs are ordinary `module.vshm` packages inside this repo, so they can be
installed from GitHub with subpath selection:

```sh
vsh pkg add gh:vaelworks/vaelshell@v0.1.0 --path modules/completions-git --name completions-git
vsh pkg add gh:vaelworks/vaelshell@v0.1.0 --path modules/completions-k8s --name completions-k8s
vsh pkg list
```

Then `import completions-git` in your `vshrc` exactly as above.
`vsh pkg update completions-git` / `vsh pkg remove completions-git` manage
the installed copy.

## Try it

```sh
./vsh complete 'git ch'            # checkout, cherry-pick
./vsh complete 'docker container ' # exec, inspect, logs, ls, rm, start, stop
./vsh complete 'kubectl get '      # resource kinds
./vsh complete 'bat --th'          # --theme (description from the Docopt spec)
./vsh complete 'ls -'              # every ls flag, long and short
```

In the interactive REPL the same completions appear in the Tab menu, with
flag descriptions, subcommand highlighting, dynamic values (git branches,
bat themes, …), and filesystem fallback for `<file>`/`<path>` slots.
Dynamic resolvers fail soft: outside a git repository, with no docker
daemon, or without `kubectl`/`bat`/`zoxide` installed, they simply return
no candidates.

## Write your own pack (15 lines)

```vsh
let mytool_docopt_text = <<DOC
Usage:
  mytool build [options] <target>
  mytool deploy <env>
Options:
  -v, --verbose    verbose output
  --dry-run        print actions instead of running them
DOC
export fn register-mytool-completions() bool {
  register-docopt-completer "mytool" $mytool_docopt_text --resolvers {
    "<target>": { |ctx| ["app", "lib", "docs"] },
    "env": { |ctx| ["dev", "stage", "prod"] },
  }
}
register-mytool-completions
```

Pair it with a manifest and it drops into any `VSH_MODULES_DIR` on your
module path:

```vsh
// module.vshm
export module {
  name: "completions-mytool",
  version: "0.1.0",
  files: ["mytool.vsh"],
  functions: ["register-mytool-completions"],
  vars: []
}
```

Validate new packs with `./vsh check <pack>.vsh` and
`./vsh check module.vshm`, then exercise the result with
`./vsh complete 'mytool b'` or `complete-line` in a script. Resolvers
receive a `{ line, words, command, prefix, current, arg_index, index,
param, cursor }` context record and may return strings or
`{ text, description?, kind? }` records.
