# VaelShell (`vsh`)

A C/TypeScript-flavored shell and scripting language built in [Blood](https://github.com/anomalyco/blood).

VaelShell (`vsh`) combines command-first shell ergonomics (pipelines, redirections, `&&`/`||`, backslash continuations, `export`/`unset`, CLI-style function flags) with strict, readable scripting (gradual type hints, `typedef` records, spread/destructuring, `match`, closures, `try`/`result`, JSON/YAML/TOML, and zeroizable `secret` values).

See [docs/spec.md](docs/spec.md) for the full language specification.

## Quick taste

```vsh
import std/json
import std/log
import std/datetime

export GREETING := "hello"
let rec = '{"name":"ted","my prop":"spaced","count":7}' | parse-json

fn greet(
  @index(0)
  @alias("n")
  name: string = "world",
  @alias("u")
  loud: bool = false
) string {
  $loud ? "HELLO $name!" : "$GREETING $name"
}

greet --name "vael" -u
let nums = [1, 5, 12, 20] | where { |n| $n > 10 } | join ","

var tok: secret = secret("my-token")
println "$tok"              // *******
println "$(unprotect $tok)" // my-token
clear-all $tok
```

## Workspace layout

- **`pkg/posix` (`vaelshell.posix`)**: Standalone, `std`-only portable POSIX utilities (`echo`, `cat`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `ls`, `stat`, `head`, `tail`, `wc`, `grep`, `basename`, `dirname`, `which`). Reusable independently by any Blood app (e.g. `vaeljs`).
- **`pkg/engine` (`vaelshell.engine`)**: Embeddable VaelShell lexer, parser, static checker, interpreter, formats (JSON/YAML/TOML/INI/CSV/TSV/SemVer), and `module.vshm` / `vsh pkg` loader.
- **`pkg/repl` (`vaelshell.repl`)**: Reusable interactive REPL built on `vaelshell.engine`.
- **`cmd/vsh` (`vaelshell.cli`)**: Thin `vsh` CLI executable (`vsh` REPL, `vsh -c`, `vsh run`, `vsh check`, `vsh pkg`).

## Build & test

```sh
blood check
blood test
blood build vaelshell.cli.main -o ./vsh
./vsh -c 'println "$host.OS $host.version.SEMVER"'
```

## Milestones

- **Milestone 1 (current):** `.vsh` script runner, static checker (`vsh check`), interpreter, builtins, JSON/YAML/TOML, `neotales.exec`/`env`/`dotenv`.
- **Milestone 2:** Interactive REPL, history, completion, job control.
- **Milestone 3:** Git / `github.com`-first package manager (`vsh.toml`, `vsh.lock`) and auto-generated `--help` docs.

## License

MIT — see [LICENSE.md](LICENSE.md).
