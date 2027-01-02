# VaelShell (`vsh`) Language Specification — Draft v0.1

VaelShell (`vsh`) is a C/TypeScript-flavored shell and scripting language built in **Blood**. It is string- and command-oriented like a shell, but strict, readable, and data-friendly like a modern scripting language.

It builds on the portable execution lessons of `neotales/blood/lib/exec_script` and `neotales/rs-exec` (`.vrun`), using `neotales.exec`, `neotales.os.env`, and `neotales.dotenv` directly rather than wrapping a POSIX shell.

---

## 1. Design Goals & Milestones

- **Command-first, data-native:** Invoking external tools, pipes, and redirections feels like a shell; variables, records, functions, and error handling feel like C/TypeScript.
- **Gradual strictness:** Optional type hints, definite assignment, strict `if`/`else if`/`else`, and structured `error`/`result` handling.
- **Portable without pretending to be Bash:** Builtins and external tools resolve predictably; POSIX fallback commands exist for Windows/minimal hosts without shadowing real tools on Unix.

### Roadmap
1. **Milestone 1 — Script Runner & Checker:** `.vsh`/`.vash` lexer, parser, static checker (`vsh check`), interpreter (`vsh run`, `vsh -c`), builtins, JSON/YAML/TOML, `neotales.exec`/`env`/`dotenv`. Script files use the `.vsh` or `.vash` extension (`.vash` avoids collisions with shader and V scripts); module manifests keep the `.vshm` extension.
2. **Milestone 2 — Interactive REPL:** Interactive prompt, history, completion (`@tab`, `register-completer`, `complete-line`, `vsh complete`, REPL Tab/history), job control, signals.
3. **Milestone 3 — Package Manager & Help Docs:** Git / `github.com`-first package manager (`vsh.toml`, `vsh.lock`) and auto-generated `--help` from function attributes/doc comments.

---

## 2. Lexical Structure

### Comments
- Shebang on line 1: `#!/usr/bin/env vsh`
- Line comments: `// ...` (and `# ...` at token boundaries for shell familiarity)
- Block comments: `/* ... */`

### Identifiers
- Variable and type identifiers: `[a-zA-Z_][a-zA-Z0-9_]*`
- Function and command names also allow hyphens (`kebab-case`, e.g. `my-func`, `git-status`). In arithmetic expressions, subtraction requires whitespace (`a - b`) to stay unambiguous with hyphenated names.

### Strings, Escaping & Interpolation
All three quote styles (`'...'`, `"..."`, and `` `...` ``) may span multiple lines:
- **Single-quoted strings (`'...'`)**: completely literal—**no** interpolation and **no** escape sequences (line breaks allowed).
- **Double-quoted strings (`"..."`)**: support interpolation and escape sequences: `\n`, `\r`, `\t`, `\a`, `\b`, `\f`, `\v`, `\e` (ANSI ESC `0x1B`), `\0`, `\\`, `\"`, `\$`, `` \` ``, `\xHH` (hex byte), and `\uHHHH` / `\u{...}` (Unicode scalar).
- **Backtick strings (`` `...` ``)**: act like double-quoted strings (multiline, interpolation, and escape sequences, without needing to escape `"`).

#### Heredocs
- `<<EOF` reads following lines as an (interpolated) multi-line string until a line consisting of the delimiter: usable as a value (`let body = <<EOF ... EOF`), as a command's stdin (`cat <<EOF ... EOF`, also visible to pipeline builtins and `@in` parameters as piped input), and in expressions.
- `<<'EOF'` and `<<"EOF"` are literal (no interpolation).
- `<<-EOF` strips leading tabs from each body line and from the closing delimiter line.
- The delimiter must be the last token on its header line; multiple heredocs on one command line are read in order. An unterminated heredoc is a lex error.

#### Interpolation Forms (inside `"..."` and `` `...` ``)
| Syntax | Meaning |
| --- | --- |
| `$var`, `$record.prop` | Variable or record field access (falls back to `env` if not local) |
| `${VAR}`, `${VAR:-def}`, `${VAR:=def}`, `${VAR:+alt}`, `${VAR:?msg}` | **Bash-style environment variable expansion only** (also `-`, `=`, `+`, `?` variants) |
| `$[record.prop]`, `$[record.'my prop']` | Bracketed record/property access (supports keys with spaces/special chars from JSON/YAML/TOML) |
| `$[record.prop:'fmt']` | Bracketed access with type-aware formatting (e.g. `'%d'`, `'%04d'`, `'%.2f'`, `'{0:yyyy/MM/dd}'`) |
| `$(expr)`, `$(cmd ...)`, `$({ let v = 4 + 7; v })` | General expression, command, function, or block substitution (also valid outside strings) |

### Statements, Semicolons, Returns & `exit`
- `;` terminates a statement on a single line (e.g. `{ let v = 4 + 7; v }`).
- `return` is optional—the last expression in a function or `{ ... }` block is returned implicitly; `return expr` can be used for explicit/early returns.
- `exit`, `exit code`, and `exit(code)` exit the script with the given status code.

- **Backslash `\` in commands:**
  - Trailing `\` + newline joins physical lines across long commands, pipelines (`|`), and chains (`&&`, `||`).
  - Inside unquoted command arguments, `\` escapes the next character (`my\ file.txt`, `\$literal`, `\|`).

```vsh
git log --oneline \
  | grep fix \
  && echo "found fixes" \
  || echo "none"
```

---

## 3. Types & Type Checking

### Type Checking Strategy (Static + Optional Runtime Validation)
`vsh` is gradually typed:
1. **Static / Load-Time Check (`vsh check`, and before running a script):**
   - Validates syntax, definite assignment (`let v: string` assigned before use), `const` immutability, explicit type annotations, and known function signatures before any external command executes.
2. **Runtime Type Validation (default ON, skippable):**
   - Enforces type annotations at dynamic boundaries (`any` -> typed parameter, `json.parse`, `env.*`, command output).
   - Can be disabled with `--no-runtime-types` (or `--fast`) for zero-overhead execution when a script is already verified by `vsh check`.

### Primitive Types
| Type | Description |
| --- | --- |
| `string` | UTF-8 string (primary shell/scripting type) |
| `long` | Signed 64-bit integer (`i64`) |
| `double` | 64-bit IEEE-754 float (`f64`) |
| `bool` | `true` or `false` |
| `binary` | Raw byte sequence |
| `secret` / `secret[string]` | Redacted secret string backed by a contiguous zeroizable byte buffer (`*******` on print/serialize; `$(unprotect $s)` reads value; `.clear()` zeroes bytes in place; `+=` appends in place without extra copies; pinned memory planned via FFI). Honest framing: a `secret` **masks output by default and avoids needless copies** (keychain FFI paths zeroize their temporary buffers), but it is **not a cryptographic enclave** — the plaintext lives in ordinary process memory while the value exists, so treat `unprotect`/`clear-all` discipline and OS keychain storage, not the `secret` type itself, as the protection boundary |
| `secret[byte]` | Redacted secret byte buffer (`*******` on print/serialize; `$(unprotect $s)` reads bytes; `.clear()` zeroes bytes in place) |
| `duration` | Time span (e.g. `250ms`, `5s`, `2m`) |
| `datetime` | Timestamp / calendar date-time |
| `semver` | Semantic version record `{ major, minor, patch, pre, build, prefix }` supporting `>`, `>=`, `<`, `<=`, `==`, `!=`, `parse-semver`, `emit-semver`, `bump-semver`, and `semver-satisfies` |

### Composite & Special Types
| Type | Description |
| --- | --- |
| `list[T]` (or `T[]`) | Ordered list; supports slicing `list[0:10]` and live mutable slices via `slice($list, offset [, length])` |
| `slice[T]` | Live mutable view into a `list`; setting `$s[0] = val` mutates the backing list |
| `range` | Integer range: half-open `0..10`, inclusive `0..=10` |
| `record` (alias `object`) | Insertion-ordered key/value object `{ key: value }` (data-only, no functions on it). Functions as an ordered map; use `record[V]` or `record[K, V]` for typed value hints. JSON/YAML/TOML/INI parse into `record`, `list`, and primitive values. |
| `block` | First-class deferred code block / anonymous closure (`{ ... }` or `{ \|x\| ... }`), invocable via `$action(...)` or `action(...)` |
| `T1 \| T2` | Union type hint (e.g. `string \| list[string]`, `T \| list[T]`) |
| `result[T, error]` | Success (`ok(T)`) or failure (`fail(error)`) value |
| `error` | Built-in record shape `{ message: string, code: long, trace: list[string] }` |
| `any` | Dynamic / untyped value |
| `void` | Return type of a function/block that returns no value (not assignable) |
| `T?` | Nullable type; accepts `T` or `null` |
| `undefined` | Returned/observed when a variable, field, or function does not exist |

### `void` vs `null` vs `undefined`
- **`void`**: No return value (type-level only).
- **`null`**: Explicit absence of a value (valid only for `T?` and JSON `null`).
- **`undefined`**: Missing binding, missing record property, or unknown function.

### Files as `list[string]` & Encodings
A file read in text mode via `read-file` is naturally represented as an array of lines (`list[string]`), supporting indexing, slicing (`file[0:10]`), and iteration (`for line in file { ... }`). Both `read-file` and `write-file` accept an optional `encoding` (`--encoding` / `encoding:`):
- `utf-8` (default), `utf-8-bom`, `utf-16le`, `utf-16be`, `latin1` (`iso-8859-1`), `ascii` (strict 7-bit), and `binary` (raw `binary` bytes).

### Records, `typedef`, Spread & Destructuring (No Inheritance)
`vsh` has **no classes or inheritance**. Use arbitrary records, structural `typedef` shapes, spread, and destructuring:

```vsh
typedef User {
  name: string
  age: long?     // '?' marks nullable (defaults to null)
}

let r0 = { name: "ted" }
let r1 = { age: 10 }
let r2: User = {
  ...r0,
  ...r1,
}

let { name, age } = r2
```

### Path Traversal (`$.`)
Records and lists support path traversal with dot + numeric index notation:

```vsh
let name = $.items.0.name
let first = $payload.users.0.email
```

---

## 4. Variables, Mutability & `env`

| Form | Mutability | Rules |
| --- | --- | --- |
| `x := expr` | Mutable | Shorthand: infers type, declares mutable variable, assigns `expr` |
| `var x = expr` / `var x: T = expr` | Mutable | Explicit mutable declaration |
| `var x: T` | Mutable | Must be assigned before use, unless `T` is nullable (`T?` defaults to `null`) |
| `let x = expr` / `let x: T = expr` | Immutable | Single assignment; cannot be reassigned |
| `let x: T` | Immutable | Must be assigned once before use, unless `T?` |
| `const X = expr` | Compile/parse-time constant | Must evaluate to a constant at parse/check time |

### Variable References (`$`)
Inside commands and double-quoted strings, variables use `$` (`$x`, `${x}`, `${env.HOME}`, `${r2.name}`) so barewords stay command names, flags, and paths.

### Reserved Globals (`env`, `host`, `globals`, `args`, `builtin`)
- **`env`**: Process environment map (`env.MYVAR`, `$env.MYVAR`).
- **`host`** (`const` global record, cannot be overwritten):
  - `$host.OS`, `$host.ARCH`, `$host.OS_FAMILY`, `$host.EXE_SUFFIX`, `$host.PATH_SEP`
  - `$host.NAME` — hostname / computer name
  - `$host.CONFIG_DIR`, `$host.STATE_DIR`, `$host.HISTORY_FILE` — resolved VaelShell config/state/history paths (read-only; see §10)
  - `$host.IS_LOGIN`, `$host.IS_INTERACTIVE` — whether this session is a login shell / interactive REPL (read-only)
  - `$host.version.SEMVER`, `$host.version.MAJOR`, `$host.version.MINOR`, `$host.version.PATCH`
  - `$host.prompt` — prompt format string (configurable via `$host.prompt = "$>"`)
  - `$host.rprompt` — right-aligned prompt string rendered on the prompt line in raw TTY mode (default `""`; configurable via `$host.rprompt = "..."`)
  - `$host.transient_prompt` — when non-empty in raw TTY mode, the submitted prompt line is rewritten with it before the command executes (default `""`; configurable via `$host.transient_prompt = "..."`)
- **`globals`**: Shared global record (`$globals.key = value` / `$globals.key`) readable and writable across functions and scopes. `$globals.args` and `$globals.host` are read-only and cannot be overwritten.
- **`args`**: Top-level script CLI arguments (same as `$globals.args`), and inside functions the raw arguments passed to that call.
- **`SCRIPT_FILE` / `SCRIPT_DIR`**: Automatic variables containing the full path and parent directory of the currently executing script, `source`d file, or `module.vshm` file (allowing reliable relative path resolution).
- **`builtin:<name>`**: Reserved builtin namespace (`builtin:cd /tmp`, `builtin:cd("/tmp")`, `builtin:pwd`). Bypasses aliases, user functions, and `PATH` tools. Declaring a function or variable named `builtin` is an error, and any `PATH` executable named `builtin` is ignored.
- **Auto-fallback:** Referencing `$MYVAR` (or `MYVAR`) resolves local `var`/`let`/`const` bindings first; if no local binding exists, it automatically falls back to the process environment (`env`), returning `string` or `undefined`. By convention, use `lowercase` for local variables and `UPPERCASE` for environment variables.
- **Explicit `env` global:** `env` remains a reserved, non-overwritable global (`env.MYVAR`, `$env.MYVAR`) for explicit access or when a local variable shadows an environment variable.
- **`export` (string-only):** `export MYVAR = "test"` or `export MYVAR := "test"` sets an environment variable. Only `string` values are allowed; exporting a non-string is a type error.
- **`unset`:** `unset MYVAR` removes `MYVAR` from the environment.
- **Per-command env overrides:** Quoted `"KEY=VALUE"` prefixes scope an override to a single child process:
  ```vsh
  export MYVAR = "test"
  export OTHER := "hello"
  echo "$MYVAR $env.OTHER"
  unset MYVAR

  "Myvalue=10" bash -c "echo $Myvalue"
  ```

---

## 5. Functions & Command Resolution

### Resolution Order
When a command/call statement executes `name ...`:
1. **Functions in scope** (user-defined `fn` and builtin functions).
2. **External executable on `PATH`** (or explicit path), launched directly via `neotales.exec`.
3. **Optional POSIX fallback builtins** (`echo`, `cat`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `ls`, `stat`, `head`, `tail`, `wc`, `grep`, `basename`, `dirname`, `which`, `tee`, `env`, `sort`, `join`, `tr`, `rmdir`, `ln`, `printf`, `nohup`, `sleep`) — **disabled by default on Unix, enabled by default on Windows**, and toggleable via CLI/runtime flag.
4. **Error** (`code: 127`, command not found).

### Function Declarations, Call Styles, Options & Attributes
Functions support **two call styles** that bind to the exact same parameter list, type checks, and default values:
- **Command style** (space-separated, at statement/pipeline level): positional args + `--option value` / `--option=value` + short/long `bool` flags (`-b`, `--beta`, `--no-beta`).
- **Expression style** (`name(...)`, no space before `(`): comma-separated positional and/or named (`option: value`) arguments.

Functions support `@help("...")` (or `@desc("...")`) and repeatable `@example("...")` attributes above `fn` (or `export fn`), and parameters support **default values** (`param: T = defaultExpr`), **generic type parameters** (`fn append<T>(...)`), **union type hints** (`string | list[string]`), **spread / rest parameters** (`...param: list[string]`), and **`@` attributes** (`@alias("a")`, `@index(0)`, `@in`, `@desc("...")`, `@help("...")`, repeatable `@example("...")`, `@tab(expr)` for parameter completion — see below), written either vertically or horizontally (no `[]` wrapper needed):

```vsh
fn collect(...items: list[string]) list[string] {
  $items
}
collect("one", "two")
```

```vsh
fn my-func(
  @index(0)
  @alias("a")
  alpha: string = "world",
  @alias("b")
  beta: bool = false
) any {
  if ($beta) {
    echo "beta enabled: $alpha"
  }
  $alpha
}

// Horizontal style also works cleanly:
fn greet(@index(0) @alias("n") name: string) string { "hi $name" }

// Command style:
my-func --alpha "hello" -b
my-func -a "hello"

// Expression style:
let x = my-func("hello", true)
let y = my-func(alpha: "hello")
let z = my-func()               // uses defaults
```

### Raw Arguments (`$args`)
Every function has access to the implicit `$args` list containing all raw arguments passed to the call. A function declared with an empty parameter list `fn my-func() { ... }` accepts arbitrary arguments without error, letting the function parse `$args` manually (or pass it to a future `parse-args` helper):

```vsh
fn my-raw-func() {
  for arg in $args {
    echo $arg
  }
}

my-raw-func --foo bar -x
```

### Piping into Functions (`@in`)
When a value is piped into a `vsh` function (`lhs | my-func ...`):
1. **Explicit `@in` attribute** (at most one parameter per function, enforced by `vsh check`): piped input always binds to that parameter—even if it is not the first parameter, or if it is a whole `record` rather than destructured fields.
2. **Default (no `@in`):**
   - **Non-record value** (`string`, `list`, `long`, command stdout, etc.): binds to the **first unbound parameter**.
   - **Record / object value** (`{ alpha: "hi", beta: true }`): binds fields to **matching parameter names**.
3. Explicit arguments on the call always take precedence over piped values.

```vsh
fn filter(
  @alias("p")
  pattern: string,
  @in
  input: string = ""
) list[string] {
  ...
}

// Explicit @in -> binds stdin to `input`, not `pattern`
cat log.txt | filter -p "ERROR"

// No @in, non-record -> binds to first parameter (alpha)
echo "hello" | my-func -b

// No @in, record -> binds matching parameter names (alpha, beta)
{ alpha: "hello", beta: true } | my-func
```

### Parameter Completion (`@tab(...)`, `register-completer`, `complete-line`)

Any parameter can carry an `@tab(expr)` attribute declaring how its values complete. `expr` may be:

- a closure `{ |ctx| ... }` (invoked with the completion context record, see below),
- a zero-arg block `{ ... }` (invoked with no arguments),
- a list literal `["dev", "prod"]` (used directly), or
- an identifier / function reference naming a function in scope (invoked like the closure form).

```vsh
fn deploy(
  @help("target environment")
  @alias("e")
  @tab({ |ctx| ["dev", "prod", "stage"] })
  env: string,
  @tab(["fast", "slow"])
  @index(1)
  mode: string = "fast"
) string {
  "$env/$mode"
}
```

The context record passed to handlers has fields `{ line, words, command, prefix, arg_index, param, cursor }` (`words` is the `list[string]` of words on the line up to the cursor, `prefix` the word fragment being completed, `param` the parameter name when completing a specific parameter, and `arg_index`/`cursor` are `long`s).
Handlers return a `list[string]` or a `list[record]` of `{ text, description?, kind? }` records; results are filtered to candidates whose `text` starts with the current prefix, then deduplicated and sorted.

Completion (via `complete-line`, `vsh complete`, or REPL Tab) resolves, in order:

1. **`$` prefixes** complete variable names in scope plus reserved globals (`$env`, `$host`, `$globals`, `$args`, `$PWD`, `$CWD`, `$LAST_EXIT_CODE`, `$SCRIPT_DIR`, `$SCRIPT_FILE`); a `$env.` prefix completes `$env.<KEY>` environment variable names.
2. **Command position** completes user functions (with their `@help` as description), aliases, global builtins, imported `std/*` builtins, and executable files on `$PATH`; a `./`, `../`, `/`, or `~/` prefix completes file/directory paths instead (directories end with `/`).
3. **Argument position** first uses a completer registered for the command (see below); then, for user functions: if the previous word is `--<name>` / `-<alias>` (or the word is `--<name>=<prefix>`), that parameter's `@tab` handler runs with `param` set to the parameter name; if the current word starts with `-`, `--<param>` and `-<alias>` flag names complete (with `@help`/`@desc` as description); otherwise the positional parameter for this argument position (respecting `@index` or declaration order) supplies its `@tab` handler. Anything unmatched falls back to file/directory path completion relative to the current directory.

External commands (and whole commands) can register a completer with the global builtins `register-completer <target> <block>` and `unregister-completer <target>` (both call styles work: `register-completer "git" { |ctx| ... }` and `register-completer("git", { |ctx| ... })`; unregister returns whether one was registered and also removes any Docopt completer for the target). `list-completers` returns the sorted names of all commands with a registered completer (plain or Docopt). Completers registered by a directory-scoped `.vshrc` are rolled back when that layer unloads on `cd` out (see §10).

#### Docopt completers (`docopt-parse`, `register-docopt-completer`)

Commands that ship Docopt-style help text can register completion from that text directly. `docopt-parse <text>` (call, command, and piped forms) parses the `Usage:` and `Options:` sections into a record `{ commands, usages, options, subcommands }`:

- `commands` — the unique command names heading the usage patterns.
- `usages` — one record per usage pattern: `{ text, command, subcommands, path, tokens, placeholders, positionals, flags, choices, literals }`. Multi-line patterns, `[...]` optional groups, `(a|b)` choice groups, flags (`-b`, `--format=<fmt>`), and `<placeholder>` positionals are all extracted; barewords in command position become the subcommand path (including nested paths such as `docker container ls`).
- `options` — one record per `Options:` entry (`-s`, `--long`, `-s, --long`, `-s <arg>, --long=<arg>`): `{ short, long, name, placeholder, description, takes_value, scope, text }`, preserving the `<arg>` value placeholder (`arg`/`value`/`value_name` aliases included) and the description text after two or more spaces. `Options:` blocks for a subcommand (`git checkout options:`) carry their scope in the `scope` field.
- `subcommands` — a record mapping each command path (`"git"`, `"git remote"`, `"docker container"`) to its immediate subcommand names.

`register-docopt-completer <cmd> <docopt-text> [--resolvers <record>] -> bool` parses the text and registers a live completer for `<cmd>` (kept in a dedicated `docopt_completers` table consulted by `complete_input` before plain completers; directory `.vshrc` layers roll it back like plain completers). Both call forms work: `register-docopt-completer("git", $doc, resolvers: { ... })` and `register-docopt-completer "git" $doc --resolvers { ... }`. When completing `<cmd> ...`:

1. At a subcommand position (`git <Tab>`, `docker container <Tab>`) it suggests the matching subcommands with kind `"subcommand"`.
2. When the current word starts with `-` it suggests short/long flags from the `Options:` section (plus usage-only flags) with their Docopt descriptions and kind `"option"`.
3. When the previous word is a value-taking option (`bat --theme <Tab>`, `kubectl -n <Tab>`, `--name=<Tab>`) or the current slot is a `<placeholder>` positional (`git checkout <Tab>`, `docker exec <Tab>`), it looks up `--resolvers` by `"<placeholder>"` first and by the bare placeholder/option name second; a found resolver is invoked with the context record `{ line, words, command, prefix, current, arg_index, index, param, cursor }` (`current`/`index` mirror `prefix`/`arg_index`) and its candidates are normalized like `@tab` handlers. With no resolver, `<file>`/`<path>`/`<dir>`-style placeholders fall back to filesystem path completion; other unresolvable placeholders yield no candidates instead of misleading paths.

```vsh
let git_doc = <<DOC
Usage:
  git checkout [-b <branch>] <ref>
  git commit -m <msg> [--amend]

Options:
  -m <msg>, --message=<msg>    commit message
  --amend                      amend the previous commit
DOC
let parsed = docopt-parse $git_doc
register-docopt-completer "git" $git_doc --resolvers {
  "<branch>": { |ctx| ["feat/demo", "main"] },
}
let cands = complete-line("git checkout fe")   // [{ text: "feat/demo", ... }]
```

Ready-made packs live under `modules/` at the repository root (`modules/completions-{posix,git,docker,k8s,bat,zoxide}`): standard `module.vshm` packages whose `register-<name>-completions()` functions register Docopt specs (with dynamic resolvers for git branches/remotes/tags, docker containers/images/networks/volumes, kubectl namespaces/pods/contexts and resource kinds, bat themes/languages, and zoxide directories). Import a pack with `import completions-git` (after pointing `VSH_MODULES_DIR` at `modules/`, or via `vsh pkg add gh:vaelworks/vaelshell@v0.1.0 --path modules/completions-git --name completions-git`); importing auto-registers. See `modules/README.md`.

`complete-line <line> [--cursor <n>]` returns the candidate records (`{ text, description, kind }`) for a command line without executing it. The same engine backs the `vsh complete` CLI subcommand and interactive REPL Tab completion (§10).

```vsh
register-completer "git" { |ctx| ["checkout", "cherry-pick", "commit", "status"] }
let cands = complete-line("git ch")        // [{ text: "checkout", ... }, { text: "cherry-pick", ... }]
let flags = complete-line("deploy --")     // [{ text: "--env", description: "target environment", kind: "parameter" }, ...]
unregister-completer "git"
```

---

## 6. Control Flow, Scopes & Error Handling

### `if` / `else if` / `else` (Strict)
Only `if`, `else if`, and `else` are valid (`elif`/`elseif` are rejected):

```vsh
if ($mode == "fast") {
  echo "fast"
} else if ($mode == "safe") {
  echo "safe"
} else {
  echo "other"
}
```

### `switch` (Flexible)
Carried over from `.vrun`: bare or parenthesized subject, comma-separated labels, `case label:` or `case label { ... }`, `default`, explicit `break` and `fallthrough`:

```vsh
switch ($kind) {
  case "source", "script":
    echo "code"
    break
  case "text" { echo "document" }
  default { echo "other" }
}
```

### Loops
```vsh
for x in $list {
  echo $x
}

for i, x in $list[0:10] {
  echo "$i: $x"
}

for n in 0..10 {
  echo $n
}

while ($count < 5) {
  $count = $count + 1
}
```
Supports `break` and `continue`.

### `match` Expressions & Ternary (`? :`)
```vsh
let label = match ($status) {
  200 => "ok"
  404, 410 => "missing"
  _ => "error"
}

let ok = $count > 0 ? true : false
```

### Scoped Blocks & Closures (`{ |x| ... }`)
- `{ ... }` introduces a lexical scope and returns its last expression.
- Block closures `{ |o| ... }` capture outer bindings and work directly with pipeline builtins like `contains` and `where`:
  ```vsh
  $list | contains { |o| $o == "tes" ? true : false }
  $nums | where { |n| $n > 10 }
  ```

### Collection Mutations & Builtins
- **Compound & index assignment:** `$list += val`, `$list += ["one", "two"]`, `$list -= val`, `$str += "more"`, `$list[0] = "value"`, `$map["key"] = "value"`.
- **Builtins (function, method, and pipeline forms):**
  - Collections & strings: `length`, `first [N]`, `append`, `prepend` (`--index N`), `slice($list, offset [, length])`, `format-table` (`--columns { "Header": "field" }` or `["field1", "field2"]`), `contains` (`-i`/`--insensitive` or `{ |o| ... }`), `where { |o| ... }`, `index-of` (`-i`/`--insensitive` or `{ |o| ... }`), `split`, `join` (separator string/char or `{ |a, b| ... }` / `{ |o| ... }`), `clear` / `clear-all`, `match`.
  - Collection pipelines (call and pipeline forms, global): `map(list, { |x| ... })` / `$list | map { |x| ... }`, `reduce(list, init, { |acc, x| ... })` / `$list | reduce init { |acc, x| ... }`, `sort-by(list, field_or_block, --desc?)` (record field name, closure key, or the values themselves), `unique(list)` (first-seen order, deep equality), `keys(record)` / `values(record)`, `reverse(list_or_string)`, `flatten(list)` (recursive), `take(list, n)`, `skip(list, n)`.
  - Deferred cleanup: `defer { ... }` runs its block LIFO when the enclosing block/function/script exits — including when an error unwinds through it; `on-exit({ ... })` registers LIFO handlers that run when the script exits.
  - Predicates: `is-file`, `is-dir`, `path-exists` / `exists` (true when the path exists as a file, directory, or symlink — including a dangling symlink; like Bash `-e`), `is-symlink` (true when the path itself is a symbolic link, without following it; like Bash `-L`), `is-executable` (existing and executable: Unix execute bits from `st_mode`, or on Windows an existing file with an `.exe`/`.bat`/`.cmd`/`.com`/`.ps1`/`.vsh`/`.vash` or `PATHEXT` extension; like Bash `-x`), `is-readable` (existing and readable; like Bash `-r`), `is-writable` (existing and writable, checked from mode bits without modifying the file; like Bash `-w`), `is-elevated` (checks admin/root elevation across Linux, macOS, and Windows), `is-empty`, `is-not-empty`, `is-null`, `is-undefined`. The new predicates accept call (`is-symlink($p)`), command (`is-symlink $p`), and piped forms, return `bool`, and honor `--allow-dir` sandbox restrictions (paths outside the allowed directories fail, as with `read-file`/`stat-file`).
  - Testing: `test <name> [--skip [cond]] { ... }` / `test(name, action, skip?)`, `run-tests [filter]` (and CLI `vsh test [paths...] [--filter <glob>]`).
  - Files & values: `read-file`, `write-file`, `type-of`, `set-root`.
  - Scope introspection (always available globally, reflecting only what is currently in scope):
    - `list-functions [glob] [--as-records | -r]` — lists in-scope user functions, global builtins, and functions from imported `std/*` and top-level OS (`win/*`, `linux/*`, `darwin/*`) modules (sorted alphabetically; optional `*`/`?` glob filter; returns names by default or metadata records with `--as-records`).
    - `get-function <name>` — returns the introspection metadata record (`name`, `kind`, `signature`, `return_type`, `params`, `help`, `examples`, plus `module` for builtins) if `<name>` is in scope, or `null` otherwise.
    - `list-modules [glob] [--as-records | -r]` — lists modules currently loaded/imported in scope under their full keys (`std/json`, `win/registry`, `linux/systemd`, …; sorted alphabetically; optional glob filter; returns names by default or module records with `--as-records`).
    - `get-module <name>` — returns the module metadata record (`name`, `version`, `kind`, `path`, `functions`, `vars`) if loaded in scope, or `null` otherwise.
  - Secrets: `secret(...)`, `unprotect($secret)` (unmasks a secret to string/binary), `clear-secret`/`clear-all` (explicit in-memory clearing of secret vars and encrypted env vars; no-argument `clear-all` scrubs everything, and all secrets are scrubbed automatically on script/REPL/CLI exit — see §8.2), plus the `protect` / `unprotect` encrypted-envelope builtins (see §8.2).
  - Shell & interactive: `cd`, `pwd`, `cwd`, `pushd`, `popd`, `add-cd-hook(fn, pre: bool = false) -> long`, `rm-cd-hook(handle: long) -> bool`, `source <file>`, `alias`, `readline`, `history [--cwd] [--ok] [--as-records]`, `prompt-string`, `prompt-choice`, `prompt-secret`.
  - Completion: `register-completer <target> <block>`, `unregister-completer <target> -> bool`, `list-completers`, `docopt-parse <text> -> { commands, usages, options, subcommands }`, `register-docopt-completer <cmd> <docopt-text> [--resolvers <record>] -> bool`, `complete-line <line> [--cursor <n>] -> list[record]` (see §5 "Parameter Completion" and "Docopt completers").
    - `cd` hooks receive `(oldpath, newpath)` and may return `void`, `null`, or `string`. When `pre = true` and a `string` is returned, it overrides the actual destination path.
    - `$PWD`, `$CWD`, `$LAST_EXIT_CODE` (and `$env.LAST_EXIT_CODE`) are updated automatically; `~` expands to the user's home directory in paths.
  - Modules & imports: `module std/help { ... }` and `import std/json`, `import std/util`, or local file paths.

### `try` / `catch`, `result[T, error]`, `ok`, and `fail`
- Non-zero command exit codes convert into an `error` record (`{ message, code, trace }`).
- **Runtime stack traces:** a runtime error raised inside user functions (call-style `f(...)` or command-style `f args`), closures, or `source`/`import` loads carries a real call stack in its `trace`: `$err.trace` inside `catch (err) { ... }` is the innermost-first list of frame strings (`"at fn <name> (<file>:<line>)"`, plus a top-level `"<file>:<line>"` frame for errors outside any function), `--error-format=json` serializes the same frames in its `"trace"` array, and text-mode CLI errors print each frame indented (`"  at fn ..."`) under the error message.
- **`try` with `catch`** handles errors inline:
  ```vsh
  try {
    git push origin dev
  } catch (err) {
    echo "failed ($err.code): $err.message"
  }
  ```
- **Standalone `try` (without `catch`)** evaluates to `result[T, error]`:
  ```vsh
  res := try { is-file "README.md" }   // result[bool, error]
  attempt := try { my-func --alpha "x" }
  ```
- **Global `ok(value)` and `fail(err)`** construct `result[T, error]` values directly.

---

## 7. Pipelines, Chaining & Redirection

- **Pipelines:** `cmd1 | cmd2 | cmd3`
- **Logical chaining:** `&&` (run next on exit 0), `||` (run next on non-zero), `!` (negate exit status)
- **Builtins:** `true`, `false`, `cd`, `pwd`, `pushd`, `popd`, `dotenv`, `exit`, `test`, `run-tests`
- **Redirections:** `>`, `>>`, `<`, `2>`, `2>>`, `&>`, `&>>`, `2>&1`, `1>&2`, `<<<` (here-string), `<<EOF` / `<<'EOF'` (here-doc)
- **Path-based commands & cross-platform `#!` shebangs:** Scripts can be invoked directly by path (`./path/to/script my-arg`, `../script`, `~/bin/script`, `/abs/script`, `dir/script.vsh`). Leading UTF-8 BOMs (`0xEF 0xBB 0xBF`) before `#!` are skipped automatically. Scripts with a VaelShell shebang (`#!/usr/bin/env vsh`, `#!/usr/bin/vsh`, etc.) execute directly in a child VaelShell evaluator across Linux, macOS, and Windows; scripts targeting other interpreters (e.g., `#!/usr/bin/env python3`, `#!/bin/bash`) automatically resolve their shebang on Windows or when direct `execve` fails on Unix.

---

## 8. Standard Library Modules (`std/*`)

Standard library modules are imported with `import std/<name>`:

- **`std/json`:** `json-parse` / `parse json`, `json-emit` / `emit json` (`--indent N`). Format builtins use canonical `area-verb` names (`json-parse`, `yaml-emit`, …); the `*-stringify` spellings (`json-stringify`, …) and the legacy verbs (`parse-json`, `emit-json`, `to-json`) keep working as aliases in call, command, and pipeline forms, and all spellings appear in `list-functions` / tab completion.
- **`std/yaml`:** `yaml-parse` / `parse yaml`, `yaml-emit` / `emit yaml` (aliases: `yaml-stringify`, `parse-yaml`, `emit-yaml`, `to-yaml`)
- **`std/toml`:** `toml-parse` / `parse toml`, `toml-emit` / `emit toml` (aliases: `toml-stringify`, `parse-toml`, `emit-toml`, `to-toml`)
- **`std/ini`:** `ini-parse` / `parse ini`, `ini-emit` / `emit ini` (aliases: `ini-stringify`, `parse-ini`, `emit-ini`, `to-ini`)
- **`std/csv`:** canonical `csv-parse`/`csv-emit` and `tsv-parse`/`tsv-emit` (`tsv` is also importable from `std/csv`; aliases: `csv-stringify`, `tsv-stringify`, `parse-csv`, `emit-csv`, `to-csv`, `parse-tsv`, `emit-tsv`, `to-tsv`; `--no-headers`, `--columns`, `--delimiter`)
- **`std/dotenv`:** `dotenv-parse` / `dotenv-emit` (aliases: `dotenv-stringify`, `parse-dotenv`, `emit-dotenv`, `to-dotenv`) — flat `KEY=value` records; `export ` prefixes, comments, and quoted values handled; emit quotes values containing whitespace/`#`/`=`/quotes/newlines; the `# vaelenv:secret` / `# vaelenv:encrypted secret` comment directives are honored (see §8.2), and emit writes encrypted values back in that directive form
- **`std/semver`:** canonical `semver-parse`, `semver-emit`, `semver-bump`, `semver-satisfies` (aliases: `semver-stringify`, `parse-semver`, `emit-semver`, `bump-semver`; SemVer range matching: exact, `^`, `~`, `>=`/`<=`/`>`/`<`/`!=`/`=`, wildcards `1.x`/`1.2.*`/`*`, hyphen ranges, AND comparators, and `||` OR branches)
- **`std/ansi`:** `red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`, `black`, `gray`, `bold`, `dim`, `italic`, `underline`, `rgb-ansi`, `hex-ansi`, `style({ underline, bold, color, bg })` (returns a reusable style function), `emit-code` (`--color`, `--hex`, `--rgb`, `--font-style`), and terminal color capability detection: `is-color-enabled`, `color-mode` (`"none"`, `"8"`, `"16"`, `"256"`, `"truecolor"`), `color-support` (record with `enabled`, `mode`, `level`, `has8`, `has16`, `has256`, `truecolor`), and `set-color-mode` (`"auto"`, `"off"`, `"none"`, `"on"`, `"8"`, `"16"`, `"256"`, `"truecolor"`)
- **`std/log`:** Color-formatted logging (`log-debug`, `log-info`, `log-success`, `log-warn`, `log-error`), respecting `NO_COLOR` and `--no-color`
- **`std/datetime`:** Calendar & UTC utilities: canonical `datetime-new`, `datetime-now` (current UTC datetime from the host wall clock; optional timezone-offset argument), `datetime-add-year`, `datetime-add-month`, `datetime-add-day`, `datetime-add-hour`, `datetime-add-minute`, `datetime-add-second`, `datetime-to-utc`, `datetime-from-utc` (legacy aliases: `new-datetime`, `add-year`, `add-month`, `add-day`, `add-hour`, `add-minute`, `add-second`, `to-utc`, `from-utc`)
- **`std/paths`:** Path & `PATH` utilities: canonical `path-add` (with optional `--prepend`), `path-remove`, `path-has`, `path-resolve`, `path-is-absolute`, `path-join`, `path-pop` (legacy aliases: `add-path`, `remove-path`, `has-path`, `resolve-path`, `is-absolute-path`, `join-path`, `pop-path`)
- **`std/winreg`:** Windows Registry utilities (Windows-only; canonical `winreg-get`, `winreg-set` with optional `--name`/`-n`, `--value`/`-v`, `--type`/`-t`, `winreg-delete`, `winreg-exists`, `winreg-list`, `winreg-keys`, `winreg-values`; legacy `reg-*` aliases — `reg-get`, `reg-set`, `reg-delete`, `reg-exists`, `reg-list`, `reg-keys`, `reg-values` — still work. Registry key paths accept `/` or `\` separators (mixed separators too) and URL/PowerShell-style hive prefixes with leading separators after `:` collapsed, e.g. `HKCU/Environment`, `HKCU://Environment`, `HKCU:///Environment`, and `HKCU\Environment` all denote the same key (`winreg-get "HKCU/Environment" --name "PATH"`)
- **`std/workers`:** PowerShell-style background jobs and bounded worker queues: canonical `work-add` (`--name`, `--arg`, `--start`), `work-start`, `work-wait` (`--all`), `work-cancel` (`--all`), `work-remove` (`--all`), `work-info` (returns job record with `id`, `name`, `state`, `result`, `error`, `exit_code`, `stdout`, `stderr`), and `work-queue` (`--concurrency` / `--workers` / `-c`, default `10`) (legacy aliases: `add-work`, `start-work`, `wait-work`, `cancel-work`, `remove-work`, `get-work-info`, `queue-work`)
- **`std/progress`** (also available via `import std/ansi`): Live `\r` terminal status updates, progress bars, and spinners: `status-line`, `clear-line`, `progress-bar` (`--width`, `--label`, `--fill`, `--empty`, `--done`), `spinner-frame` (`--style "line"|"dots"|"arrows"`, `--label`), `spinner-update`, and `spinner-done` (`--fail`)
- **`std/help`:** Interactive & programmatic documentation generated from `@help`, `@desc`, `@example`, `@alias`, `@index`, and `@in` attributes: `help` (index of user functions & `std/*` modules), `help <fn>` (full function help), `help <fn> --param <name>` / `help <fn> -p <alias>` (focused parameter help), and `help-info <fn>` (structured record with `name`, `signature`, `help`, `examples`, and `params`)
- **`std/assert`:** Test assertions: `ok(cond, message?)`, `fail(cond, message?)`, the unambiguous aliases `assert-ok(cond, message?)` / `assert-true(cond, message?)` / `assert-false(cond, message?)` (usable alongside result `ok()`/`fail()`), `assert-equal(left, right, message?)` (deep strict equality), `assert-not-equal(left, right, message?)`, `assert-throws(action, match?, message?)`, `assert-null(value, message?)`, `assert-not-null(value, message?)`, and `assert-type(value, type, message?)`
- **`std/keychain`:** Uniform cross-platform secret storage (see §8.1): `keychain-get(service, account)` → `secret` or `null`, `keychain-set(service, account, secret, --label <label>)`, `keychain-delete(service, account)` → `bool`, `keychain-exists(service, account)` → `bool`. Dispatches to the Linux Secret Service (libsecret FFI), the macOS Keychain (`/usr/bin/security`), or the Windows Credential Manager, depending on the host OS.
- **`std/binary`:** Byte/text codec and digest utilities (see §8.2): canonical `base64-encode`, `base64-decode`, `hex-encode`, `hex-decode`, `bytes-from`, `bytes-to-str`, `bytes-slice(bin, offset, length?)`, `bytes-concat(bin1, bin2, ...)`, `sha256` (hex digest) (legacy aliases: `encode-base64`, `decode-base64`, `encode-hex`, `decode-hex`, `to-bytes`, `from-bytes`, `slice-bytes`, `concat-bytes`).
- **`std/fs`:** Portable filesystem scripting (sandbox-aware: respects `--allow-dir`, `--readonly-fs`, and `--dry-run`): `glob(pattern, --dir <dir>?) -> list[string]` (recursive `**` plus single-segment `*`/`?`, sorted), `list-dir(path?) -> list[record]` (`{name, path, is_dir, is_file, size}`, sorted by name), `stat-file(path) -> record | null` (`{path, exists, is_dir, is_file, size}`), `mktemp(--dir?, --prefix "vsh-") -> string` (unique temp file, or directory when `--dir` is given), `mkdir-all(path)`, `rm-all(path)`, `cp-all(src, dst)`, `mv-path(src, dst)` — implemented with portable filesystem operations, never by shelling out.
- **`std/regex`:** Regular expressions via a bounded, linear-time Thompson NFA (Pike VM; no catastrophic backtracking; Blood's stdlib has no regex module, so this is implemented in-engine): `.`, `*`, `+`, `?`, `^`, `$`, `[a-z]`, `[^a-z]`, `\d`, `\w`, `\s` (and negations), `|`, `(...)` groups. Functions: `regex-match(pattern, text) -> bool`, `regex-find(pattern, text) -> string | null`, `regex-find-all(pattern, text) -> list[string]`, `regex-replace(pattern, text, replacement, --all?) -> string`, `regex-split(pattern, text) -> list[string]`. Matching is leftmost-first over Unicode scalar values.
- **`std/http`:** Native Blood `http.Client` over `tls.Tls` (`http.ClientFetch` at the entrypoints; respects `--no-exec`, `--dry-run`, and `--timeout`): `http-get(url, --headers <record>?, --out <dest>?)` (with `-o` as an alias, `--out` delegates directly to the native download implementation below — forwarding `--progress`/`--no-progress`, `--resume`, `--checksum`, `--algo`, `--headers`, `--timeout`, and `--max-redirects` — and returns its `{status, bytes, path, resumed, ok}` record instead of `{status, body, ok}`), `http-post(url, body, --headers <record>?, --content-type "application/json"?)`, `http-request(method, url, --body?, --headers <record>?)`, each returning `{status: long, body: string, ok: bool}`, plus `http-download(url, dest, --progress?, --no-progress?, --resume?, --checksum <hex>?, --algo "sha256"?, --headers <record>?, --timeout <dur>?, --max-redirects 5?) -> {status: long, bytes: long, path: string, resumed: bool, ok: bool}`. `http-download` is fully native (never `curl`): it follows 301/302/303/307/308 redirects up to `--max-redirects` (default 5) while strictly refusing HTTPS -> HTTP downgrades, resumes from `<dest>.part` (or a partial `<dest>`) via `Range` when `--resume` is given (`206` appends, `200` restarts), renders a `\r` progress line to stderr when interactive or `--progress` is passed (suppressed by `--no-progress` / `--progress=false`), and verifies `--checksum` against the fully assembled file before the `.part` file is moved into place (a mismatch aborts and removes the partial file). It enforces `--allow-dir`, `--readonly-fs`, `--no-exec`, and `--dry-run` (logging `[dry-run] http-download <url> -> <dest>`). URLs must start with `http://` or `https://`. HTTPS verifies certificates against system roots; the AWS-LC entrypoint (`vaelshell.cli.main`) uses `neotales.tls.awslc` on all targets (including musl and windows-arm64), and the optional Unaudited entrypoint (`vaelshell.cli_unaudited.main`) uses pure-Blood `tls.Unaudited`.
- **`std/checksum`:** File digests and `SHA256SUMS`-style manifests (sandbox-aware: `--allow-dir` gates reads, `--readonly-fs`/`--dry-run` gate `--output`): `checksum-file(path, --algo "sha256"?) -> string` (lowercase hex), `checksum-verify(path, expected, --algo?) -> bool` (case-insensitive, whitespace-trimmed), `checksum-create(paths..., --algo?, --output <file>?) -> string` (one `<hex>  <filename>` line per path; `--output` writes atomically via a sibling temp file + rename), and `checksum-verify-file(sums-file, --dir <dir>?, --algo?) -> {ok: bool, passed: long, failed: long, results: [{file, expected, actual, ok}]}` (parses `<hex>  <file>` and `<hex> *<file>`, skips blank/`#` lines, resolves relative entries against `--dir` or the sums file's directory). Algorithms cover every digest Blood 0.0.29 exposes: `md5`, `sha1`, `sha256`, `sha384`, `sha512`, `sha3-224/256/384/512`, `blake2b`, `blake2s`, and `blake3` (spellings like `SHA-256` normalize).
- **`std/archive`:** Cross-platform archives via the native Blood `zip`, `tar`, and `xz` packages plus `std.compress` gzip/zstd (identical on Linux glibc/static-musl, macOS, and Windows; no external tools): `archive-list(archive) -> [{path: string, size: long, is_dir: bool}]`, `archive-extract(archive, dest, --strip <n>?, --overwrite?) -> {extracted: long, dest: string}`, and `archive-create(output, paths...) -> {archive: string, entries: long}` (format inferred from the output extension; directories are walked recursively; entry names are rooted at each input's basename). Supported formats: `.zip`, `.tar`, `.tar.gz`/`.tgz`, `.tar.xz`/`.txz`, `.tar.zst`/`.tzst`, and `.tar.bz2`/`.tbz2`. Extraction inspects **every** entry (and link target, and existing symlink components under the destination) before writing anything and rejects path traversal: `..` segments (on `/` or `\`), leading `/`/`\`, Windows drive letters, NULs, and symlinks escaping the destination. By default existing files are not overwritten (`--overwrite` allows it). Bzip2 has no pure-Blood codec in 0.0.29, so `.tar.bz2`/`.tbz2` cleanly delegates to an external `tar -cjf`/`tar -xjf` after the same in-process entry-list traversal inspection (`archive-list` uses `tar -tvjf` parsing).
- **`std/env`:** Environment variables with **explicit scopes** (`--scope process|user|machine`, default `process`): `env-get(name) -> string | null`, `env-set(name, value) -> bool`, `env-delete(name) -> bool` (alias `env-unset`), `env-list() -> record`, and `env-backend() -> record` describing exactly which store will be read/written and when changes take effect. The default `process` scope is **in-memory only** (this shell's evaluator environment — `$env.NAME` and later child processes see changes immediately, lost on exit, zero disk/registry side effects). `user`/`machine` persist to the OS store (files on Linux/macOS, the registry on Windows); `machine` requires root/Administrator. See §8.3 for the per-OS targets and take-effect timing. `--file <path>` overrides the target on file-backed stores.
- **`std/process`:** Cross-platform process inspection and control (all functions in call + command/pipeline forms, honoring `--no-exec` and `--dry-run`): `process-list(--filter <glob>?) -> [{pid: long, ppid: long, name: string, cmd: string, user: string}]` (reads `/proc/<pid>/stat` + `cmdline` + `status` directly on Linux — zero subprocesses, so it works in minimal Alpine/musl containers, with a `ps -eo pid=,ppid=,user=,comm=,args=` fallback when `/proc` is unavailable; `ps` on macOS; `tasklist /FO CSV /NH`, with a PowerShell `Get-CimInstance Win32_Process` fallback, on Windows; `--filter` is a case-insensitive substring-or-glob match against `name`/`cmd`), `process-start(cmd, args..., --detached?, --nohup?, --wait?, --cwd <dir>?, --env <record>?, --stdout <file>?, --stderr <file>?) -> {pid: long, detached: bool}` (plus `code: long` with `--wait`; detached/nohup spawns in its own session so the child survives shell exit), `process-kill(pid, --signal TERM|KILL|INT|HUP?, --force?) -> bool` (`--force` implies `KILL`; pid must be positive), and `process-exists(pid) -> bool` (false for pid ≤ 0; `/proc` check on Linux — zombies count as gone — `kill(pid, 0)` on macOS, `tasklist` on Windows).
- **`std/net`:** Cross-platform network probes (call + command/pipeline forms, gated on `import std/net`, sandbox-aware `--dry-run`/`--no-exec`): `net-ping(host, --count 4?, --timeout 2s?) -> {host, transmitted, received, loss_percent, min_ms, avg_ms, max_ms, ok, rtts}` (alias `ping`) via the OS `ping` (`ping -c <n> -W <sec> -- <host>` on Linux, `ping -c <n> -t <sec> <host>` on macOS, `ping -n <n> -w <ms> <host>` on Windows), parsed from iputils/BSD/Windows output; `net-interfaces() -> [{name: string, mac: string, up: bool, loopback: bool, ipv4: [string], ipv6: [string]}]` (Linux `ip -j addr show` parsed as JSON, falling back to plain `ip addr show` then `/sys/class/net`; macOS `ifconfig`; Windows `ipconfig /all`; the pure parsers `parse_ip_addr_json`/`parse_ip_addr_text`/`parse_ifconfig_output`/`parse_ipconfig_output` are unit-tested on every OS); `net-dns-lookup(host, --type A|AAAA|MX|TXT|CNAME|NS|PTR|ANY?) -> {host, type, records: [string], ok: bool}` (native `std.sys.Dns` for A/AAAA when available, else `dig +short`/`getent ahosts`/`nslookup -type=`); `net-dns-reverse(ip) -> {ip, hostnames: [string], ok: bool}` (`dig +short -x`/`getent hosts`/`nslookup`); and `net-port-open(host, port, --timeout 2s?) -> bool` — a native Blood `std.sys.Net` TCP connect with timeout (no subprocess; identical on Linux glibc/musl, macOS, and Windows). Hosts/IPs are validated first (non-empty, no whitespace or NUL, no leading `-`) so they can never be interpreted as tool options, and ports must be 1–65535. `--dry-run` logs and returns the success shape without probing; `--no-exec` refuses probing operations.
- **`std/schedule`:** Unified cross-platform task scheduling (all functions in call + command/pipeline forms, sandbox-aware: `--readonly-fs`, `--allow-dir`, `--dry-run`, `--no-exec`): `schedule-backend(--scope user|machine?, --backend auto|systemd|cron|launchd|schtasks?) -> {scope, os, backend, target, notes}` (transparent metadata — exactly which native scheduler will be used, like `env-backend`), `schedule-list(--scope?, --backend?) -> [{name, schedule, command, enabled, backend}]`, `schedule-create(name, cmd, --cron <expr>, --scope?, --backend?, --args <list>?, --cwd <dir>?, --description <d>?) -> {name, cron, backend, target, created: true}`, `schedule-remove(name, ...) -> bool`, `schedule-enable(name, ...) -> bool`, `schedule-disable(name, ...) -> bool`, and `schedule-run(name, ...) -> bool`. Cron expressions are standard 5-field (`min hour dom mon dow` with `*`, `*/n`, lists, and ranges) plus `@hourly`/`@daily`/`@weekly`/`@monthly`/`@reboot`, validated by a pure parser and translated per OS (see §8.4). Task names must match `[A-Za-z0-9_.-]+` with no path traversal, separators, or whitespace.
- **`std/desktop`:** Cross-platform desktop provisioning (all functions in call + command/pipeline forms, sandbox-aware: `--readonly-fs`, `--allow-dir`, `--dry-run`, `--no-exec`): fonts — `font-install <path> [--scope user|machine] -> {name, path, dest, scope, installed: true}` (validates a font extension `.ttf`/`.otf`/`.woff`/`.woff2`/`.ttc`/`.otc`, copies to `$XDG_DATA_HOME/fonts` or `~/Library/Fonts` or `%LOCALAPPDATA%\Microsoft\Windows\Fonts` for `user` — `/usr/local/share/fonts`, `/Library/Fonts`, or `%WINDIR%\Fonts` for `machine` — registers the Windows `HKCU`/`HKLM` `CurrentVersion\Fonts` value, and runs `fc-cache -f` best-effort on Linux), `font-remove <name> [--scope ...] -> bool`, `font-list [--scope ...] -> [{name, path, scope}]`; app icons — `icon-install <path> <name> [--size 256] [--scope ...] -> {name, path, dest, scope, installed: true}` (`.svg`/`.png`/`.ico`/`.icns`; Linux hicolor `scalable/apps` or `<size>x<size>/apps`, macOS `~/Library/Application Support/vaelshell/icons`, Windows `%LOCALAPPDATA%\vaelshell\icons`, with best-effort `gtk-update-icon-cache`), `icon-remove <name> [--size ...] [--scope ...] -> bool`; OS menu items — `menu-install <name> <exec> [--id <id>] [--comment <c>] [--icon <i>] [--categories <list>] [--terminal] [--mime <list>] [--scope ...] -> {id, name, path, scope, installed: true}` (Freedesktop `.desktop` + best-effort `update-desktop-database` on Linux, PowerShell `WScript.Shell` `.lnk` in the Start Menu on Windows, minimal launcher `.app` bundle with `Contents/Info.plist` + executable `Contents/MacOS/<id>` on macOS), `menu-remove <name-or-id> [--scope ...] -> bool`; desktop shortcuts — `shortcut-install <name> <exec> [--id <id>] [--comment <c>] [--icon <i>] [--terminal] -> {id, name, path, installed: true}` (alias `desktop-shortcut-install`; executable `.desktop` in `$XDG_DESKTOP_DIR`/`~/Desktop` on Linux, `.lnk` on Windows, executable `~/Desktop/<name>.command` on macOS), `shortcut-remove <name-or-id> -> bool`; file-extension associations — `filetype-register <ext> <app-id> <exec> [--mime <type>] [--description <d>] [--icon <i>] [--scope ...] -> {ext, app_id, mime, target, scope, registered: true}` (normalizes `<ext>` by stripping one leading `.`, defaults `--mime` to `application/x-<ext>`; shared-mime-info XML + `.desktop` with best-effort `update-mime-database`/`xdg-mime default` on Linux, `HKCU\Software\Classes` (or `HKLM` for `machine`) via `neotales.win.reg` on Windows, `CFBundleDocumentTypes` in the launcher `.app` plist + best-effort `lsregister` on macOS), `filetype-remove <ext> [--app-id <id>] [--scope ...] -> bool`. Names/ids are validated against path traversal (`..`, `/`, `\`, NUL); the `.desktop`, MIME XML, macOS plist, and Windows shortcut/registry builders (`format_desktop_entry`, `format_mime_xml`, `format_macos_info_plist`, `format_windows_shortcut_script`, `format_windows_filetype_registry`) are pure functions so they are unit-tested cross-platform. Under `--no-exec` best-effort refresh commands are skipped (operations that fundamentally spawn one, such as Windows `.lnk` creation, are refused); `--dry-run` logs `[dry-run] <op> ...` and reports the would-be record without mutating.
- **Global `start` / `open`:** PowerShell-style launchers available **without any import** (like `cd`/`ls`), in both call (`start("./file")`) and command (`start .`, `open ./file`, `start notepad`, `start -e ./file`) forms, returning `{pid, detached, command}` (plus `code` when waiting): `start <target> [args...] [-e|--edit] [-w|--wait] [--cwd <dir>]`, with `open` as an exact alias. A URL (`http://`/`https://`/`mailto:`/`file://`) or existing file/directory goes to the OS opener (`xdg-open` on Linux, `open` — `-W` when `--wait` — on macOS, `cmd /c start ""` — `/wait` when `--wait` — on Windows); anything else is spawned as a command/app with its trailing args, detached unless `--wait`. `-e`/`--edit` opens the target in an editor resolved as `$VISUAL`, then `$EDITOR`, then the OS default (`notepad` on Windows, `open -t` on macOS, `nano` on Linux) and waits for the editor to exit. Honors `--no-exec` and `--dry-run` (logging `[dry-run] start <resolved-command>`). The pure `resolve_start_command` helper resolves the exact argv per OS, so dispatch is unit-testable without launching anything.

```vsh
import std/json
import std/log
import std/datetime

let obj = '{"a":1,"b":2}' | json-parse
let pretty = $obj | json-emit --indent 4
let dt = datetime-new(2026, 1, 31, 12, 0, 0) | datetime-add-month 1 | datetime-from-utc "-06:00"
log-info "scheduled: $dt"
```

### 8.1 Top-Level OS Modules (`win/*`, `linux/*`, `darwin/*`)

Platform modules are imported with top-level prefixes (`import win/registry`, `import linux/systemd`, …) in addition to `std/*`. Imports are recorded under their full key (`win/registry`, `linux/systemd`, `darwin/plists`, `std/keychain`), so `list-modules`, `get-module`, `list-functions`, `get-function`, `complete-line`, and LSP completions all see them. Commands fail cleanly without their import (`'<cmd>' requires 'import <module>'`) and fail with a platform error on the wrong OS. `win/registry` is an alias of `std/winreg` — either import satisfies `winreg-*` gating (legacy `reg-*` aliases for the same commands also work), and both spellings appear in `list-modules`. Pure output parsers (`parse_proc_mounts`, `parse_systemctl_show`, `parse_systemctl_list`, `parse_icacls_output`, `parse_schtasks_csv`, `parse_net_user_list`, `parse_net_localgroup_list`, `parse_cmdkey_list`, `parse_launchctl_list`) are unit-testable on any OS.

- **`win/registry`** (alias of `std/winreg`, Windows only): canonical `winreg-get`, `winreg-set` (`--name`/`-n`, `--value`/`-v`, `--type`/`-t`), `winreg-delete`, `winreg-exists`, `winreg-list`, `winreg-keys`, `winreg-values` (legacy aliases: `reg-get`, `reg-set`, `reg-delete`, `reg-exists`, `reg-list`, `reg-keys`, `reg-values`). Key paths accept `/` or `\` separators and URI-style hive prefixes (`HKCU/Environment`, `HKCU://Environment`, `HKCU:///Environment`, `HKCU\Environment`), e.g. `winreg-get "HKCU/Environment" --name "PATH"`
- **`win/acl`** (Windows only, `icacls.exe`): `acl-get(path)` → list of `{ principal, permissions }`, `acl-grant(path, principal, perm)`, `acl-revoke(path, principal)`
- **`win/scheduler`** (Windows only, `schtasks.exe`): `schtask-list()`, `schtask-get(name)`, `schtask-create(name, cmd, --schedule "DAILY", --start-time "09:00")`, `schtask-delete(name)`, `schtask-run(name)`, `schtask-enable(name)`, `schtask-disable(name)`
- **`win/svc`** (Windows only, via `neotales.win.service` / the Service Control Manager): `win-svc-list()` → list of `{name, display_name, state, start_type, bin_path, pid}`, `win-svc-status(name)` → record or `null`, `win-svc-install(name, bin, --display <d>?, --description <d>?, --start auto|manual|disabled?)` → `bool`, `win-svc-remove(name)`, `win-svc-start(name)`, `win-svc-stop(name)`, and `win-svc-restart(name)` (each → `bool`). `start_type`/`bin_path` are enriched from the SCM registry key (`HKLM\SYSTEM\CurrentControlSet\Services\<name>`); mutating operations honor `--dry-run`/`--no-exec`, and all operations fail with a clean platform error off Windows.
- **`win/hyperv`** (Windows only, via WMI `root\virtualization\v2`): `hyperv-list()` → `[{name, id, state, uptime_ms, notes}]`, `hyperv-get(name)` → record or `null`, `hyperv-new(name, --memory-mb 2048?, --cpus 2?, --generation 2?, --switch <name>?, --vhd <path>?)` → `{name, created: true}`, `hyperv-start(name)` / `hyperv-stop(name, --force?)` / `hyperv-restart(name)` / `hyperv-remove(name)` → `bool` (`RequestStateChange` 2/3/11, graceful `Msvm_ShutdownComponent.InitiateShutdown` unless `--force`, and `DestroySystem`), `hyperv-snapshot-list(vm)` → `[{name, id, vm, created}]`, `hyperv-snapshot-create(vm, name)` → `{vm, name, created: true}`, `hyperv-snapshot-remove(vm, name)` → `bool`. Every operation runs a clean, safely-quoted PowerShell script (`powershell.exe -NoProfile -NonInteractive -Command` with `Get-CimInstance`/`Invoke-CimMethod` over `Msvm_ComputerSystem`, `Msvm_VirtualSystemManagementService`, and `Msvm_VirtualSystemSnapshotService`) that emits JSON parsed back in-process; the pure builders (`hyperv_list_script`, `hyperv_state_script`, `hyperv_new_script`, …) and parsers (`parse_hyperv_list_output`, `parse_hyperv_bool_output`, …) are unit-tested on Linux. VM/snapshot names are strictly validated (printable allowlist; no quotes, separators, shell metacharacters, or control characters — also single-quoted for PowerShell). Mutating operations honor `--dry-run`/`--no-exec`; off Windows they fail with `win/hyperv: <op> is only supported on Windows` (after dry-run handling).
- **`win/accounts`** (Windows only, `net.exe`/`whoami.exe`): `win-users()`, `win-groups()`, `win-whoami()`
- **`win/creds`** (Windows only, Credential Manager via `cmdkey`/PowerShell `CredRead`/`CredWrite`): `cred-get(service, account)` → `secret|null`, `cred-set(service, account, secret)`, `cred-delete(service, account)` → `bool`, `cred-list()`
- **`linux/systemd`** (Linux only, `systemctl`/`journalctl`, `--user` supported): `systemd-status(unit, --user?)` → `{ unit, active_state, sub_state, load_state, description }`, `systemd-is-active(unit, --user?)`, `systemd-start`/`systemd-stop`/`systemd-restart`/`systemd-enable`/`systemd-disable(unit, --user?)`, `systemd-list(--type "service", --user?)`, `systemd-logs(unit, --lines 50, --user?)`
- **`linux/mounts`** (Linux only; reads `/proc/mounts` directly — zero subprocess): `mount-list()` → list of `{ device, mountpoint, fstype, options }`, `mount-find(path)` → record or `null` (longest matching mountpoint), `is-mounted(path)` → `bool`
- **`linux/libsecret`** (Linux only; Blood C FFI, zero CLI subprocess and zero hard link dependency — `libsecret-1.so.0` is `dlopen`ed at runtime via `pkg/engine/c/libsecret_shim.c`, linked only with `-ldl` on Linux): `libsecret-get(service, account)` → `secret|null`, `libsecret-set(service, account, secret, --label <label>)`, `libsecret-delete(service, account)` → `bool`, `libsecret-exists(service, account)` → `bool`. Schema `org.vaelworks.vaelshell.Generic` with `service`/`account` attributes; secrets travel as `(ptr, len)` buffers and temporary copies are zeroized before freeing.
- **`darwin/launchd`** (macOS only, `launchctl`): `launchd-list()` → list of `{ pid, status, label }`, `launchd-start(label)`, `launchd-stop(label)`, `launchd-load(path)`, `launchd-unload(path)`
- **`darwin/plists`** (macOS only, `plutil`): `plist-read(path)` → value (via `plutil -convert json` + JSON parsing), `plist-write(path, value)`, `plist-to-json(path)` → string
- **`darwin/keychain`** (macOS only, `/usr/bin/security`): `mac-keychain-get(service, account)` → `secret|null`, `mac-keychain-set(service, account, secret)`, `mac-keychain-delete(service, account)` → `bool`
- **`std/keychain`** (uniform facade, all platforms): `keychain-get`, `keychain-set` (`--label`), `keychain-delete`, `keychain-exists` — dispatching to `linux/libsecret` on Linux, `darwin/keychain` on macOS, and `win/creds` on Windows.

```vsh
import linux/mounts
import std/keychain

let root = mount-find "/"
println "$root.fstype $($root.mountpoint)"
keychain-set "git.example.com" "ted" "$(prompt-secret "token: ")" --label "work token"
let tok = keychain-get "git.example.com" "ted"   // secret: prints *******

import win/registry                              // alias of std/winreg
let v = winreg-get "HKCU/Software/VaelTest" --name "Count"   // forward slashes work too (legacy alias: reg-get)
```

### 8.2 `protect` / `unprotect`, the VSHP Envelope & `std/binary`

`protect` and `unprotect` are global builtins (available in function-call, command, and pipeline forms) that encrypt values into a **self-contained binary envelope** using pure-Blood AES-256-GCM (FIPS 197 / SP 800-38D; SHA-256, HMAC-SHA256, PBKDF2-HMAC-SHA256, and HKDF-SHA256 are likewise implemented in `pkg/engine/src/crypto.blood` and verified against NIST/RFC test vectors):

```vsh
let enc = protect("my-token", --key "correct horse", --iterations 1000)  // "vshp1:<base64>"
let tok = unprotect($enc, --key "correct horse")                            // "my-token"
let blob = protect(bytes-from("raw"), --key "k")                              // binary envelope
let plain = unprotect($blob, --key "k")                                     // binary
```
- `protect(val, --key <k>?, --iterations <n>?, --chunk-size <n>?, --kdf <pbkdf2|hkdf>?)`: a `string` encrypts its UTF-8 bytes (payload type 1) and returns `"vshp1:" + base64(envelope)`; a `binary` value (payload type 2) returns the raw envelope bytes; a `secret` encrypts its underlying bytes (payload type 1 for `secret[string]`, 2 for `secret[byte]`) and returns a `vshp1:` string (string secret) or binary envelope (byte secret).
- `unprotect(val, --key <k>?)`: a `secret` unmasks to string/binary exactly as before (backwards compatible); a `binary` envelope, a `"vshp1:..."` string, a `"vsh:enc:v1:..."` encrypted-env string (below), or raw base64 of an envelope is parsed, decrypted, and authenticated, returning a string for payload type 1 and binary for type 2. Any other string passes through unchanged. Corruption, a wrong key, or any tampered header/ciphertext/tag fails cleanly with a runtime error. Under `--no-unprotect` (`RunOptions.allow_unprotect == false`) every script-level `unprotect(...)` call instead fails with `sandbox: unprotect is disabled` — the `with-secrets` / `secret-env-allow` machinery below may still decrypt internally to hand plaintext to an authorized child process.

**Envelope format** — a fixed 60-byte header, bound as AAD into AES-256-GCM so tampering with any header byte fails decryption, followed by the ciphertext:

| Offset | Size | Field |
| --- | --- | --- |
| 0 | 4 | magic `"VSHP"` (`0x56 0x53 0x48 0x50`) |
| 4 | 1 | version = `1` |
| 5 | 1 | mode: `1` single-shot, `2` chunked |
| 6 | 1 | payload type: `1` string, `2` binary |
| 7 | 1 | KDF: `1` PBKDF2-HMAC-SHA256, `2` HKDF-SHA256 |
| 8 | 4 | iterations, u32 big-endian (`0` for HKDF) |
| 12 | 4 | chunk size, u32 big-endian (`0` in mode 1) |
| 16 | 32 | salt (CSPRNG, `std.sys.Random`) |
| 48 | 12 | nonce/IV (CSPRNG, `std.sys.Random`) |

- **Mode 1** (payloads up to the effective chunk size, default 262144 bytes): `header || ciphertext || 16-byte GCM tag`, with the header as AAD.
- **Mode 2** (larger payloads, or whenever `--chunk-size <n>` is given and the payload exceeds it): a sequence of `[4-byte chunk_len BE | chunk_ciphertext | 16-byte GCM tag]` records. Chunk *i* uses nonce = base nonce XOR big-endian-u64(*i*) in the last 8 bytes, and AAD = `header(60B) || u64be(i) || final_flag(1u8)`. Decryption rejects trailing garbage and a missing final chunk. Absurd PBKDF2 iteration counts in untrusted blobs (>10,000,000) are rejected before any key derivation.

**Key resolution.** With `--key <k>`: secret/binary keys contribute their raw bytes; a string key is base64-decoded when it is valid base64, otherwise its UTF-8 bytes are used. The 32-byte data-encryption key (DEK) is derived with PBKDF2-HMAC-SHA256 (KDF 1; default 60000 iterations, override with `--iterations`) or HKDF-SHA256 (KDF 2, `--kdf hkdf`) over the header salt. Without `--key`, an automatic per-user master key is used (KDF 2, DEK = HKDF-SHA256(master, salt, `"vaelshell-protect-v1"`, 32)): first the OS credential store (`std/keychain`, service `vaelshell.protect`, account `master-key`; a fresh 32-byte key is generated and stored there on first use), falling back — when no OS keychain is available (e.g. headless Linux) — to `<state_dir>/protect.key` (parent directory created as needed, 32 random bytes stored as base64 text, `chmod 600` best-effort on Unix). Setting `$VSH_PROTECT_KEYFILE_ONLY` (non-empty, not `"0"`) skips the OS keychain entirely and uses only the keyfile.

**Encrypted environment variables, `with-secrets`, and `secret-env-allow`.** An environment value can be stored encrypted in the `vsh:enc:v1:<base64-VSHP-envelope>` form (`SECRET_ENV_PREFIX` in `pkg/engine/src/secret_env.blood`): `env-set-secret NAME VALUE [--scope process|user|machine] [--file <path>] [--key <b64>]` (`std/env`) encrypts `VALUE` with the `protect` engine (VSHP AES-256-GCM; custom `--key` or the per-user master key above) and stores the prefixed form in the requested scope (default in-memory `process`). The same storage form is produced by `export secret NAME = "value"`, `export NAME = secret("value")` / `export NAME = protect("value")`, `$env.NAME = secret("value")`, and by `env-set NAME <secret-or-protected-value>`.

**Already-encrypted values: `export encrypted secret` and dotenv directives.** When the ciphertext already exists (produced by an earlier `protect`, another machine, or a secrets manager emitting VSHP envelopes), it must not be encrypted again. `export encrypted secret NAME = <expr>` (also `:=`) evaluates `<expr>` — a string or raw VSHP binary — accepting raw base64, `"vshp1:<base64>"`, or `"vsh:enc:v1:<base64>"` (surrounding whitespace trimmed), validates that the decoded bytes are a VSHP envelope (60-byte header with the `VSHP` magic), and stores the normalized `vsh:enc:v1:` form directly; anything else fails with `export encrypted secret: invalid encrypted secret (expected base64 VSHP envelope)`. The same forms are read back exactly like any other encrypted variable (`$env.NAME` masks to `*******`, `unprotect($env.NAME)` decrypts, `with-secrets` / `secret-env-allow` inject it for authorized commands only). `.env` files carry the same intent as comment directives for the next assignment (`dotenv <file>` and `dotenv-parse` alike; an ordinary comment in between keeps the directive pending, a blank line clears it, applying it consumes it):

```env
PLAIN=hello

# vaelenv:secret
export MY="password"

# vaelenv:encrypted secret
export MY2="<raw-base64-vshp>"

# vaelenv:encrypted secret
MY3="vsh:enc:v1:<raw-base64-vshp>"
```

`# vaelenv:secret` encrypts the plaintext value on load; `# vaelenv:encrypted secret` / `# vaelenv:encrypted-secret` validates and stores the already-encrypted envelope without re-encrypting (malformed values fail with `dotenv: invalid encrypted secret for '<KEY>' (expected base64 VSHP envelope)`). In `dotenv-parse` both directives yield masked `Value.Secret`s, and `dotenv-emit` (alias `dotenv-stringify`) emits a secret wrapping `vsh:enc:v1:<base64>` back as `# vaelenv:encrypted secret` plus the raw base64, so encrypted `.env` files round-trip.

**CLI subcommands: `vsh protect` / `vsh unprotect`.** The same engine is exposed as CLI subcommands for shell pipelines and scripts (see also §10):

```sh
echo "my-token" | vsh protect                       # base64 VSHP envelope + "\n" (one trailing stdin newline trimmed; --raw keeps it)
vsh protect "my-token"                              # positional value
vsh protect --input-file secret.txt -o secret.enc   # exact raw bytes in, atomic 0600-best-effort file out
MY_TOKEN=... vsh protect --input-env MY_TOKEN       # value from an OS environment variable (fails when unset)
vsh protect --prefix "my-token"                     # "vsh:enc:v1:<base64>"
vsh protect --binary --input-file secret.bin        # raw VSHP bytes instead of base64 text
vsh protect --key "$VSH_KEY_B64" "my-token"         # custom base64 key (PBKDF2/HKDF-SHA256); --key-env <var> reads it from the OS env
vsh unprotect secret.enc                            # auto-detects raw VSHP, vsh:enc:v1:<base64>, vshp1:<base64>, or bare <base64>
vsh protect --encrypt-env .env                      # encrypt every `# vaelenv:secret` entry in-place
vsh unprotect --decrypt-env .env                    # and back to `# vaelenv:secret` + plaintext
```

- **Inputs are mutually exclusive**: a positional value, `-i/--input-file`, `-e/--input-env`, and `--encrypt-env`/`--decrypt-env` may not be combined (usage error, exit 2). With no input flag, `protect` reads stdin (trimming a single trailing `\r\n` or `\n` unless `--raw`) and `unprotect` reads stdin byte-exactly (so raw `--binary` output pipes straight through). `--input-file` reads exact raw bytes.
- **`vsh protect` output** is the base64 VSHP envelope plus `\n` on stdout (or in `-o/--out-file`, written atomically via a sibling temp file + rename) — ready to paste into a `# vaelenv:encrypted secret` entry or an `export encrypted secret` line. `--prefix` emits `vsh:enc:v1:<base64>`; `--binary` emits the raw envelope bytes with no trailing newline.
- **`--encrypt-env <path>`** (returned by the pure transformer `encrypt_dotenv_secrets` in `pkg/engine/src/secret_env.blood`) parses the file with `neotales.dotenv.Document.parse` and walks `doc.nodes()`, preserving every unrelated line, blank line, and comment verbatim from the original source (via node spans), including quote style and `export` prefixes on untouched entries. For every `# vaelenv:secret` comment followed by an assignment, the directive is rewritten to `# vaelenv:encrypted secret` (indentation and any trailing comment text preserved) and the assignment becomes `[export ]KEY="<base64-VSHP>"`, encrypted with `--key`/`--key-env` or the per-user master key. Plain entries and existing `# vaelenv:encrypted secret` entries are left completely untouched, so re-running `--encrypt-env` is idempotent (0 changes). Output goes to `-o/--out-file` when given, otherwise atomically in-place. **`vsh unprotect --decrypt-env <path>`** is the exact reverse (`decrypt_dotenv_secrets`): each `# vaelenv:encrypted secret` becomes `# vaelenv:secret` again and its value is decrypted back to the double-quoted plaintext.
- **Sandbox flags** work as usual: `--readonly-fs` refuses any planned file write (`sandbox: filesystem is read-only`, exit 1); `--dry-run` logs the planned write to stderr without touching disk — for dotenv files exactly `[dry-run] protect --encrypt-env <path> -> <dest> (<N> secret(s))` (and the `unprotect --decrypt-env` mirror), for `-o` writes `[dry-run] protect -> <path>` / `[dry-run] unprotect -> <path>`; `--no-unprotect` (on `vsh unprotect`, or before the subcommand) refuses decryption with `sandbox: unprotect is disabled` (exit 1). Global startup flags may precede the subcommand (`vsh --clean protect ...`, `vsh --no-unprotect unprotect ...`).

Default protection outside `with-secrets`:

- Reading `$env.NAME` (and `${env.NAME}` / `$[env.NAME]` interpolation) or `env-get NAME` for an encrypted value returns a masked `Value.Secret` wrapping the ciphertext — it prints as `*******` and `unprotect($env.NAME)` decrypts it directly to plaintext (unless `--no-unprotect` is set). `env-list` masks encrypted values as the literal string `"*******"`, so dumping `$env`/`env-list` never prints ciphertext or plaintext.
- Child processes are default-closed: spawning any external command omits every `vsh:enc:v1:...` variable (not even ciphertext reaches `env`/`printenv` in the child) unless the variable is active under `with-secrets` or allowlisted for that exact command (below), in which case the decrypted plaintext is passed for only those names.

`with-secrets` (global builtin) decrypts the named variables for a block or a single command only, in all three forms:

```vsh
with-secrets GH_TOKEN STRIPE_KEY {
  gh pr list
  println "token is $env.GH_TOKEN"      # prints "token is *******"
}
with-secrets GH_TOKEN -- gh pr list
with-secrets(["GH_TOKEN"], { gh pr list })   # call form; --key <b64> selects a custom protect key
```

While active, child processes receive the decrypted plaintext for only the named variables; `$env.NAME` still reads as masked `*******`; and **all** output is scrubbed — `println`/`print`/`eprintln`/`echo` and captured child stdout/stderr have every active secret (length ≥ 4, longest-first) replaced with `*******` for the duration. Activation resolves every name up front (missing variable or failed decryption aborts before anything runs) and is always torn down on exit — normal, error, or return unwind — wiping the plaintext stacks. In `--no-unprotect` mode the block form is refused (`sandbox: unprotect is disabled`); the `--` command form runs only when the target command is allowlisted for those variables.

Per-command allowlist (global builtins; also `RunOptions.secret_env_allow: Map<str, Vec<str>>` for embedders): `secret-env-allow <cmd> <VAR1> [VAR2...]` authorizes external command `<cmd>` (matched by basename, e.g. `gh`) to automatically receive decrypted values for those variables on every spawn, with output redaction; `secret-env-revoke <cmd> [VAR...]` removes specific variables (or all for the command); `secret-env-list` returns `{ cmd: [vars...] }`. This works under `--no-unprotect`, so an agent in a `--no-unprotect` session can run an allowlisted `gh pr list` (receiving its token, output redacted) without ever being able to call `unprotect` or read the token itself.

**Clearing secrets from memory.** Secrets are evicted from all live evaluator state on three occasions:

- **Overwriting or unsetting an encrypted env var with a non-encrypted value.** Every environment mutation in the evaluator (and in `std/env`'s process scope, and on directory-rc layer unload) routes through `Evaluator.set_env_var(name, value)` / `Evaluator.unset_env_var(name)`, which call `Evaluator.evict_secret_env_state(name)` first. Whenever the previous value was a `vsh:enc:v1:...` value (or the name is currently active under `with-secrets`) and the new value is not that same encrypted value — in particular a plain string — the name is removed from `active_secret_env` and its old decrypted plaintext is removed from `active_redactions`, so `$env.NAME` now reads as the plain string (not masked `*******`), `unprotect` no longer sees the old secret, and the old plaintext no longer reaches child processes or redacts output. This covers `export NAME = "plain"` over a prior `export secret NAME = ...`, `env.NAME = "plain"`, `env-set NAME "plain"` (process scope), `unset NAME`, `env-delete`/`env-unset NAME`, and `dotenv` loading a plain `NAME=plain` over a previously encrypted `NAME` — including when the overwrite happens inside a `with-secrets NAME { ... }` block (deactivation is by `(name, plaintext)` identity, so an evicted inner activation never pops an enclosing one).
- **Explicit clearing.** `clear-secret <target>...` (aliases `clear` / `clear-all` with arguments) clears each target in order: a `secret` variable is zeroized in place, and an encrypted env var named directly — bare name (`clear-secret GH_TOKEN`), `$env.NAME` field/value (`clear-secret $env.GH_TOKEN`), or string name (`clear-secret("GH_TOKEN")`) — is removed from the environment with its active-secret state evicted. `clear-all` with arguments (`clear-all $a $b`, `clear-all GH_TOKEN STRIPE_KEY`) does the same for every argument. `clear-all` with **no arguments** scrubs everything (next bullet).
- **Automatic clearing on exit.** `Evaluator.scrub_all_secrets()` iterates every scope and zeroizes every `Value.Secret` slot in place (list/record slots containing a secret are emptied, result payloads cleared), scrubs the `globals` map, clears `active_secret_env`/`active_redactions` (and buffer marks), removes every `vsh:enc:v1:...` entry from `env_vars` (plain entries stay intact), and drops saved encrypted env entries / secret slots in directory-rc layers. It runs automatically after `on-exit`/`defer` handlers on **every** script exit — normal return and error unwind alike (`eval_source` / `eval_stmts_with_evaluator`, including a secret returned as the script value) — at REPL teardown in `run_repl` (per-line `eval_chunk`s do not scrub, so a REPL session keeps its secrets between lines until exit), and in the `vsh protect` / `vsh unprotect` CLI helpers before they return. Honest framing: Blood strings are heap-managed, so `scrub_all_secrets()` clears all live VaelShell references/slots/maps and zeroizes owned `Vec<u8>` key/secret buffers where mutable, preventing any post-exit or post-overwrite retention in evaluator state; it cannot scrub copies the runtime may have made of string data outside those slots/maps (see §3 `secret`).

**What this does and does not protect against.** It prevents accidental/agent leakage of secrets into transcripts, logs, `env`/`printenv` dumps, `echo` output, and child-process environments that were never meant to receive them. It is **not** a kernel enclave: plaintext necessarily exists in the shell's (and any authorized child's) memory and environment while active — readable by that child and by same-user process inspection (e.g. `/proc/<pid>/environ`) — and redaction only covers output that flows back through the shell. Pair `--no-unprotect` with `--allow-dir`/`--readonly-fs` sandboxing and OS-keychain-backed master keys (`std/keychain`) for a complete posture.

**`std/binary`** (`import std/binary`, gated like other `std/*` modules): canonical `base64-encode(string|binary) -> string`, `base64-decode(string) -> binary` (fails cleanly on invalid base64), `hex-encode(string|binary) -> string`, `hex-decode(string) -> binary` (fails cleanly on invalid hex), `bytes-from(string) -> binary`, `bytes-to-str(binary) -> string` (lossy UTF-8), `bytes-slice(bin, offset, length?) -> binary`, `bytes-concat(bin1, bin2, ...) -> binary`, `sha256(string|binary) -> string` (lowercase hex). Legacy aliases `encode-base64`, `decode-base64`, `encode-hex`, `decode-hex`, `to-bytes`, `from-bytes`, `slice-bytes`, and `concat-bytes` keep working in call, command, and pipeline forms. All accept piped input as their first argument in pipeline form.


### 8.3 `std/env`: Scopes (`process` vs `user` vs `machine`) & OS Persistence

`import std/env` provides `env-get`, `env-set`, `env-delete`/`env-unset`, `env-list`, and `env-backend`, in both call form (`env-set("FOO", "bar", --scope "user")`) and command/pipeline form (`env-set FOO bar --scope user`).

**The scope is explicit and defaults to `process` (in-memory).** There is no implicit persistence: a bare `env-set NAME VALUE` never touches disk, the registry, or `launchctl`. Run `env-backend [--scope <s>] [--file <path>]` first to inspect the exact store (`{ scope, os, backend, target, persistence, takes_effect }`) before any persisted write.

| Scope | Linux | Windows | macOS | When changes take effect |
|---|---|---|---|---|
| `process` (default) | In-memory evaluator environment | In-memory evaluator environment | In-memory evaluator environment | Immediately for this shell (`$env.NAME`) and child processes spawned after the call; lost on exit; zero disk/registry/`launchctl` side effects |
| `user` | `$XDG_CONFIG_HOME/environment.d/90-vaelshell.conf` (fallback `~/.config/environment.d/90-vaelshell.conf`), systemd `environment.d(5)` `KEY=VALUE` | Registry `HKCU\Environment` (`REG_SZ`, or `REG_EXPAND_SZ` with `--expand`, for `PATH`, or `%...%` values) + `WM_SETTINGCHANGE` (`"Environment"`) broadcast via the `blood_win_env_broadcast` C FFI shim | `~/Library/LaunchAgents/com.vaelworks.vaelshell.env.plist` (LaunchAgent recording `launchctl setenv` per variable) + immediate `/bin/launchctl setenv` | Linux: next systemd user login session (or after `systemctl --user import-environment`); bare non-systemd shells do not source it. Windows: newly launched applications/terminals after the broadcast; existing processes keep their environment. macOS: GUI apps/LaunchAgents launched after `launchctl setenv`, persisted across logins; existing terminal sessions and `.zshrc`/`.bash_profile` are not modified |
| `machine` (root / Administrator) | `/etc/environment` (PAM `pam_env(8)` `KEY=VALUE`) | Registry `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment` + `WM_SETTINGCHANGE` broadcast | `/Library/LaunchDaemons/com.vaelworks.vaelshell.env.plist` + `/bin/launchctl setenv` | Linux: next login session via PAM. Windows: newly launched processes/services after the broadcast. macOS: system-wide apps/daemons launched after `launchctl setenv`, persisted across reboots |

**Files & formats.** `--file <path>` overrides the target on the file-backed stores (Linux `environment.d` / `/etc/environment` — e.g. `--scope machine --file /etc/environment.d/90-vaelshell.conf` — and both macOS plists). The Linux writer preserves existing comments, blank lines, and unrelated keys, replacing only the target key's line (values containing whitespace, `#`, `"`, `'`, or `\` are double-quoted with `\`/`"` escaped). The macOS plist is deterministic XML (sorted `EnvironmentVariables` dict plus a `RunAtLoad` program replaying `launchctl setenv`).

**Validation & sandbox.** Names must match `[A-Za-z_][A-Za-z0-9_]*` (non-empty, no `=`, whitespace, NUL, or CR/LF). Values must not contain NUL; on the line-based Linux stores CR/LF are also rejected. `--readonly-fs` blocks `--scope user`/`machine` writes (`sandbox: filesystem is read-only`) while leaving the in-memory `process` scope usable; `--allow-dir` confines file-backed reads/writes; `--dry-run` logs `[dry-run] env-set <name> (scope=<scope>, target=<target>)` (or `env-delete`) to stderr without mutating anything. `std/env` never modifies `.bashrc`, `.zshrc`, `.profile`, or `.vshrc`.

```vsh
import std/env

println (env-backend(--scope "user"))        // inspect before writing
env-set("EDITOR", "hx")                        // process scope: this shell only, lost on exit
env-set EDITOR nano --scope user               // persist per-user (OS store above)
let editor = env-get "EDITOR" --scope user
env-delete "EDITOR" --scope user
```

### 8.4 `std/schedule`: One Cron Grammar, Every Native Scheduler

`import std/schedule` provides `schedule-backend`, `schedule-list`, `schedule-create`, `schedule-remove`, `schedule-enable`, `schedule-disable`, and `schedule-run`, in both call form (`schedule-create("nightly", "echo hi", --cron "0 9 * * 1-5")`) and command/pipeline form (`schedule-create nightly "echo hi" --cron "0 9 * * 1-5"`; a piped task name binds for `schedule-remove`/`-enable`/`-disable`/`-run`).

**Cron grammar.** Standard 5-field expressions (`min hour dom mon dow`) with `*`, `*/n` steps, single values, comma lists, and ranges (including stepped ranges like `1-10/2`), plus the shorthands `@hourly` (`0 * * * *`), `@daily` (`0 0 * * *`), `@weekly` (`0 0 * * 0`), `@monthly` (`0 0 1 * *`), and `@reboot`. Malformed expressions (wrong field count, out-of-range values, empty list items, zero steps, names) fail with a clear per-field error before anything is written. The parser and every translator are pure functions (`parse_cron`, `cron_on_calendar`, `format_systemd_service`/`format_systemd_timer`, `format_crontab_line`, `crontab_upsert`/`crontab_remove`, `format_launchd_plist`, `sched_win_kind`), so they are unit-tested on every OS.

**Backend resolution.** `--scope` is `user` (default) or `machine`; `--backend` is `auto` (default) or a concrete `systemd`/`cron`/`launchd`/`schtasks`. `schedule-backend` reports the resolved `{scope, os, backend, target, notes}` before anything is written — run it first, just like `env-backend`. Explicitly requesting a backend that does not belong to the host OS is a clean error.

| Backend | Where tasks live | Translation highlights |
|---|---|---|
| Linux `systemd` (`auto` when a `systemctl` binary is present) | `vaelshell-task-<name>.service` + `.timer` in `$XDG_CONFIG_HOME/systemd/user/` (user) or `/etc/systemd/system/` (machine, root) | `OnCalendar=` generated from the cron fields (`Mon,Tue *-*-* 09:00:00`); `@reboot` → `OnBootSec=0`. Units are enabled with `systemctl [--user] enable --now`. Note systemd ANDs weekday+date where cron ORs restricted dom/dow. |
| Linux `cron` (`--backend cron`, or `auto` fallback without `systemctl`) | Per-user crontab via `crontab -l`/`crontab -` (machine scope: `/etc/crontab` with a user field) | `<cron> <cmd> # vaelshell-task:<name>` lines; enable/disable comments the entry out. |
| macOS `launchd` (`auto`) | `com.vaelworks.vaelshell.task.<name>.plist` in `~/Library/LaunchAgents/` (user) or `/Library/LaunchDaemons/` (machine, root) | `StartCalendarInterval` dictionaries expanded from the fields (Weekday uses the tm_wday convention, Sunday = 0); `@reboot` → `RunAtLoad`. Loaded with `launchctl bootstrap`. |
| Windows `schtasks` (`auto`) | `VaelShell\<name>` tasks via `neotales.win.scheduler` (`schtasks.exe` fallback for monthly triggers) | Hourly/step → interval triggers, single times → daily/weekly, one day-of-month → monthly (`/SC MONTHLY`), `@reboot` → boot trigger; shapes Task Scheduler cannot express (hour ranges, combined dom+mon) are refused with a clear error. |

**Validation & sandbox.** Task names must match `[A-Za-z0-9_.-]+` with no `..`, path separators, or whitespace (so `../bad` is rejected). Commands/arguments/cwd/description must not contain CR/LF. `--dry-run` logs `[dry-run] schedule-create <name> (backend=<b>, target=<t>, cron=<expr>)` (or the remove/enable/disable/run equivalent) without mutating; `--readonly-fs` refuses mutations; `--allow-dir` confines the file-backed targets (systemd unit dirs, launchd plist dirs, `/etc/crontab`); `--no-exec` refuses operations that need to run `systemctl`/`crontab`/`launchctl`/`schtasks`.

```vsh
import std/schedule

println (schedule-backend)                          // inspect the resolved backend first
schedule-create("nightly", "echo hi", --cron "0 2 * * 1-5")
schedule-create nightly "make report" --cron "@daily" --args ["--full"] --cwd "/srv/app"
let jobs = schedule-list
schedule-run "nightly"
schedule-disable "nightly"
schedule-remove "nightly"
```

---

## 9. Modules (`module.vshm`) & Package Manager (`vsh pkg`)

A VaelShell module is a directory with a `module.vshm` manifest and one or more flat `.vsh`/`.vash` files:

```vsh
// module.vshm
export module {
  name: "mod1",
  version: "0.1.0",
  dep: [
    { type: "git", url: "https://github.com/acme/helper", version: "^1.0.0" },
    { type: "github", repo: "acme/tools", version: "~2.1.0", path: "lib/sub" },
    { type: "path", path: "../localdep", version: ">=0.5.0" },
    { type: "std", name: "std/json", version: "^0.1.0" }
  ],
  files: [
    "helpers.vsh",
    "mod.vsh"
  ],
  functions: [
    "test"
  ],
  vars: [
    "bob"
  ]
}
```

### Typed Module Dependencies (`dep` / `deps` / `dependencies`)
A `module.vshm` manifest may declare dependencies under `dep`, `deps`, or `dependencies`. Each entry is a record with:
- `type`: `"git"`, `"github"` / `"gh"`, `"path"` / `"local"`, or `"std"` (inferred from `url`/`repo`, `path`, or `name: "std/..."` when omitted).
- `url` / `repo`: Git repository URL or GitHub `owner/repo` slug (for `type: "github"`/`"gh"`, expands to `https://github.com/<owner>/<repo>.git`).
- `version`: Optional exact version or SemVer range (`^1.0.0`, `~1.2.0`, `>=1.0.0 <2.0.0`, `^1.0.0 || ^2.0.0`, `1.x`, `*`).
- `path`: Subpath inside a Git repository (`git`/`github`), or a relative/absolute directory path (`path`/`local`).
- `name`: Optional module alias (defaults to the `std/*` name or derived from `url`/`repo`/`path`).

When a module is imported, `vsh` validates `std` engine version constraints against the current engine version (`$host.version.SEMVER`), resolves `git`/`github` dependencies to the highest installed SemVer matching `version`, loads `path` dependencies relative to `module.vshm`, and detects circular dependencies.

### Visibility Rules (Manifest + `export` Keyword)
- Inside `.vsh`/`.vash` files, `export fn`, `export let`, `export var`, and `export const` mark public symbols; plain `fn`/`let`/`var` stay private to the module (shared across files listed in `files`).
- If `module.vshm` specifies `functions: [...]` or `vars: [...]`, those lists act as the strict public allowlist (`"*"` exports all functions/vars in `files`).
- If `functions` or `vars` is omitted (or empty), all `export fn` / `export let`/`var`/`const` items from `files` are exported automatically.

### Installing & Maintaining Packages (`vsh pkg`)
Packages are installed into the device modules directory (`$VSH_MODULES_DIR` or `~/.vsh/modules/`) using Git / GitHub:

```sh
vsh pkg add gh:owner/repo@v1.0.0
vsh pkg add gh:owner/repo@v1.0.0 --path lib/mod1
vsh pkg install [dir]   # installs all `dep`/`deps` declared in `<dir>/module.vshm` and validates `std` engine ranges
vsh pkg list
vsh pkg update [name]
vsh pkg remove mod1
vsh pkg sync [dir]      # scans `files` in module.vshm and updates `functions`/`vars` allowlists
```

`vsh pkg add` also inspects the installed module's `module.vshm` and recursively installs any missing `git`/`github` dependencies while validating `std` engine requirements.

### Importing Modules (Versioned, Range-Aware & Selective)
```vsh
import my/mod@v1.0.0                      // imports all exports from v1.0.0
import my/mod@^1.0.0                      // imports highest installed version satisfying ^1.0.0
import my/mod                             // imports latest installed version
import { name, name2 } from my/mod@v1.0.0 // selective import
import { greet as hello } from "./mod.vsh" // alias a single export
import {                                       // multiline lists are fine, trailing comma included
  datetime-new as dt,
  datetime-add-month as add-month,
  datetime-now as now,
} from "std/datetime"
import std/ansi                           // std/* always ships with vsh (works in REPL too)
import std/json@^0.1.0                    // validates current vsh engine SemVer against ^0.1.0
```

`import <name>` resolves in order: (1) built-in `std/*` modules (validating `@<range>` against `$host.version.SEMVER` when specified), (2) `<modules_dir>/<name>@<ver>/module.vshm` (exact match, highest installed SemVer satisfying `@<range>`, or latest SemVer `<name>@*`), (3) local `<name>/module.vshm`, and (4) local `.vsh`/`.vash` files (`mod.vsh`/`mod.vash`, `index.vsh`/`index.vash`, or `<name>.vsh`/`<name>.vash`).

Selective imports may span multiple lines: newlines are skipped after `import`, after `{`, after each symbol, after `as`, after each comma, after `}`, and after `from`, and a trailing comma before `}` is allowed. The module path may be quoted (`from "std/datetime"`) or bare (`from std/datetime`), with an optional `@<version>` suffix in both cases. Inside `{ ... }`, each entry is `<name> [as <alias>]`; `as` without a following identifier is a parse error (`expected alias identifier after 'as' in import { ... }`). For user modules (`./mod.vsh`, `module.vshm`), only the requested exports are bound, under their alias names (functions and variables alike); requesting a symbol the module does not export fails with `import: '<name>' is not exported by '<path>'`. For `std/*` and OS modules, the module is imported as usual and each differing alias is verified against the module's exported functions (failing with the same `import: '<name>' is not exported by '<path>'` message) and registered as a function alias, so `alias(...)`, `alias args`, and `value | alias ...` all dispatch to the original function in call, command, and pipeline forms.

---

## 10. Startup / Bootstrap Files, CLI Flags & Interactive REPL

`vsh` follows the classic login-shell bootstrap scheme below.

### Directory resolution

| Directory | Resolution order |
| --- | --- |
| Config dir (`$host.CONFIG_DIR`) | `$VSH_CONFIG_DIR` if non-empty → `$XDG_CONFIG_HOME/vsh` if set (on all platforms, including Windows) → on Windows `%APPDATA%/vsh` → `~/.config/vsh` |
| State dir (`$host.STATE_DIR`) | `$XDG_STATE_HOME/vsh` if set (on all platforms, including Windows) → on Windows `%LOCALAPPDATA%/vsh` → `~/.local/state/vsh` |
| History file (`$host.HISTORY_FILE`) | `$VSH_HISTORY_FILE` if non-empty → `<state_dir>/history` |
| System config dir | on Windows `%ProgramData%/vsh` → `/etc/vsh` |

### File lookup order (first existing regular file wins, per level)

- **Login profile** (only for login shells, unless `--no-profile`): optional system `<sys>/profile.vsh`, then `<sys>/profile.vash`, then `<sys>/profile`; then user `<config>/profile.vsh`, `<config>/profile.vash`, `<config>/profile`, `~/.profile.vsh`, `~/.profile.vash`.
- **Interactive rc** (interactive shells, unless `--no-rc`): optional system `<sys>/vshrc.vsh`, `<sys>/vshrc.vash`, `<sys>/vshrc.sh`, `<sys>/vshrc`; then user `<config>/vshrc.vsh`, `<config>/vshrc.vash`, `<config>/vshrc.sh`, `~/.vshrc`. With `--rc <file>`, that file is sourced instead of the lookup (an unreadable `--rc` file is reported on stderr without aborting).
- **Logout** (login shells only, on clean exit, unless `--no-profile`): first existing of `<config>/logout.vsh`, `<config>/logout.vash`, `<config>/logout`, `~/.logout.vsh`, `~/.logout.vash`.

Each startup file runs in the current evaluator with `$SCRIPT_FILE`/`$SCRIPT_DIR` pointing at it (restored afterwards); errors are reported on stderr and never crash the shell. System-level and user-level files both run when present (system first, then user).

**Scripts stay clean by default (profile/global rc):** `vsh <file.vsh|.vash>` and `vsh -c ...` load neither profile nor the global interactive rc unless `--login` or `--rc <file>` is passed explicitly. Directory-scoped `.vshrc` files are considered for scripts and `-c` too, but only load when trusted (see the trust policy below) unless `--no-rc`, `--no-profile`, or `--clean` is used.

### Directory-scoped `.vshrc` files (direnv-style)

On startup and on every directory change (`cd`, `pushd`, `popd`), `vsh` synchronizes a stack of directory-scoped `.vshrc` layers with the current directory:

- **Discovery:** all ancestor directories of the cwd, from the filesystem root down to the cwd itself, are checked outermost-first; every directory containing a regular `.vshrc` file contributes one layer. The home directory itself is skipped, so `~/.vshrc` remains the user-global interactive rc rather than a project overlay.
- **Loading:** newly applicable layers are sourced outermost → innermost, on top of any login profile / interactive rc, with `$SCRIPT_FILE`/`$SCRIPT_DIR` pointing at the `.vshrc` while it runs (errors are reported on stderr without aborting). This applies to the interactive REPL, `vsh <file.vsh|.vash>` / `vsh run <file.vsh|.vash>`, and `vsh -c ...` alike — a child directory inherits its ancestors' layers, and the innermost layer wins on conflicts.
- **Unloading:** when a directory (or branch) is left, its layers unload innermost-first (LIFO). Everything the `.vshrc` changed — exported environment variables, variables, functions, aliases, and completers registered with `register-completer` — is rolled back to its pre-load state: keys it added are removed, and keys it shadowed get their previous values back. Moving into a child or sibling subdirectory keeps the common ancestor layers loaded and only loads/unloads the differing tail of the chain. A project `.vshrc` can thus register project-specific CLI/function completers that cleanly unload on `cd` out.
- **Opt-out:** directory `.vshrc` loading/unloading is skipped entirely while `--no-rc`/`--norc`, `--no-profile`/`--noprofile`, or `--clean` (both) is active.
- **Trust:** before a directory `.vshrc` is sourced, its SHA-256 (pure-Blood `sha256_hex`) must be trusted — see below. Untrusted layers are recorded as empty layers (nothing sourced, nothing to roll back) so the layer stack stays consistent.

```sh
mkdir -p ~/work/app/sub
printf 'export APP_ENV := "dev"\nlet app_var := "app"\n' > ~/work/app/.vshrc
cd ~/work/app/sub   # APP_ENV=dev, $app_var == "app" (ancestor .vshrc loaded; interactive prompt on first use)
cd /tmp             # both unloaded and rolled back
vsh trust ~/work/app
vsh -c 'println "$APP_ENV"'          # run inside ~/work/app: prints dev (trusted)
vsh --clean -c 'println "$APP_ENV"'  # prints undefined
```

### Directory `.vshrc` trust store

System config (`/etc/vsh/*`, `%ProgramData%/vsh/*`) and user config (`$VSH_CONFIG_DIR/*`, `$XDG_CONFIG_HOME/vsh/*`, `~/.config/vsh/*`, `~/.vshrc`, `~/.profile.vsh`, `~/.logout.vsh`) are **always trusted** and never prompt. A project `<dir>/.vshrc` loads only when one of these applies, checked in order:

1. `<state_dir>/trusted.json` maps the file's canonical path to its current SHA-256 hex digest (any modification invalidates the entry until re-trusted).
2. `--allow-dir-rc` was passed (`RunOptions.allow_dir_rc`).
3. The user already answered `[o]nce`/`[t]rust` for this path in this session.
4. The user already denied this path in this session → skip silently.
5. Interactive (`$IS_INTERACTIVE`, i.e. `is_interactive && !non_interactive`): prompt `Untrusted .vshrc at <path>. [t]rust / [o]nce / [v]iew / [d]eny?` on stdout and read one line from stdin (byte-wise, so piped REPL input after the answer is preserved): `v`/`view` prints the file and re-prompts; `t`/`trust` persists path → SHA-256 to `trusted.json` and loads; `o`/`once` loads for this session only; anything else (including EOF) denies for this session.
6. Non-interactive (`vsh -c`, `vsh run`, `vsh complete`, CI, agents): never block on a prompt — skip the file and print one notice line to stderr: `vsh: skipping untrusted .vshrc at <path> (run 'vsh trust <path>' or pass --allow-dir-rc)`.

Manage the store with `vsh trust [path]` (defaults to `./.vshrc`; a directory argument gets `/.vshrc` appended), `vsh trust list`, and `vsh untrust [path]`. The store is a plain JSON object mapping canonical paths to hex digests under `$host.STATE_DIR`, so it can be inspected or edited by hand.

### CLI flags

| Flag | Effect |
| --- | --- |
| `-`, `-s` | Read the script from stdin and run it non-interactively (`vsh - [args...]`, `vsh -s [-- args...]`): never prompts and never enters the REPL (`$IS_INTERACTIVE` is `false`); everything after `-`/`-s` (with a single leading `--` consumed, so `vsh -s -- --dry-run` passes `--dry-run` to the script) becomes `$args`. Malformed UTF-8 on stdin fails cleanly. In this mode `$SCRIPT_DIR` is the cwd (there is no script file) |
| `-l`, `--login` | Login shell: source profile files (and logout on exit) |
| `--rc <file>` (also `--rc=<file>`) | Source `<file>` as the rc instead of the vshrc lookup |
| `--no-rc`, `--norc` | Do not source any rc file (also skips directory-scoped `.vshrc` files) |
| `--no-profile`, `--noprofile` | Do not source profile/logout files (also skips directory-scoped `.vshrc` files) |
| `--clean` | Shorthand for `--no-rc --no-profile` |
| `--noninteractive`, `--non-interactive` | Never prompt: forces non-interactive mode (`$IS_INTERACTIVE` false) and skips untrusted directory `.vshrc` files even on a TTY |
| `--allow-dir-rc` | Load directory `.vshrc` files without trust for this run |
| `trust` / `untrust` | `vsh trust [path]`, `vsh trust list`, `vsh untrust [path]` — manage the SHA-256 trust store (see above) |
| `--error-format=json` (or `--error-format json`) | Machine-readable diagnostics: lex/parse/check/runtime errors print one JSON object to stderr (see below) |
| `--readonly-fs` | Sandbox: block `write-file`, output redirections (`>`, `>>`, `2>`, `&>`), `mkdir`/`rm`/`cp`/`mv`/`touch`/`tee`/`ln`/`rmdir`, and `vsh pkg` mutations |
| `--allow-dir <dir>` (repeatable) | Sandbox: restrict `read-file`/`write-file`, redirections, and `source` to paths inside `<dir>` |
| `--allow-module <pattern>` (repeatable) | Embedder policy: only import modules matching `<pattern>` (exact name or `*`/`?` glob, e.g. `std/*`) |
| `--deny-module <pattern>` (repeatable) | Embedder policy: never import modules matching `<pattern>`; denied patterns always win over `--allow-module` |
| `--no-exec` | Sandbox: block external OS command execution |
| `--no-unprotect` | Sandbox: disable script-level `unprotect(...)` (`sandbox: unprotect is disabled`); `with-secrets -- <cmd>` / `secret-env-allow` spawns may still decrypt internally for allowlisted commands (see §8.2) |
| `--dry-run` | Sandbox: log external commands and writes to stderr as `[dry-run] <cmd> <args>` without performing them (exit 0) |
| `--timeout <duration>` | Default external-command timeout (`500ms`, `5s`, `2m`, …), applied via `neotales.exec.Command.timeout_ms(...)` |
| `check` / `inspect` / `test --json` | Structured JSON output for static checking, zero-execution inspection, and tests (see below) |

Embedding via `RunOptions` exposes the same switches: `is_login`, `is_interactive`, `non_interactive`, `allow_dir_rc`, `no_rc`, `no_profile`, `custom_rc` (all default off/empty), plus the sandbox fields `readonly_fs`, `allow_dirs`, `no_exec`, `dry_run`, and `timeout_ms` (all default off/empty/0, so existing embeddings are unaffected), plus `allow_unprotect: bool` (default `true`; `false` blocks script-level `unprotect`) and `secret_env_allow: Map<str, Vec<str>>` (default empty; per-command secret-env allowlist, see §8.2), plus the embedder module access-control fields `allowed_modules: Option<Vec<str>>` (default `.None` = allow all) and `denied_modules: Vec<str>` (default `[]`), with builders `RunOptions.allow_only_modules(list)` / `RunOptions.deny_modules(list)` and the pure predicate `is_module_permitted(opts, mod_name)`. Patterns match exact module names (`std/json`, `win/hyperv`, `./local.vsh`) or globs (`std/*`, `win/*`, `linux/*`, `darwin/*`, `*`); `denied_modules` always wins (fail-closed). The policy is enforced at **every** `import` statement (built-in `std/*`, top-level OS modules, local files, and manifest/package/git dependencies) before anything loads, failing with `sandbox: module '<name>' is not permitted`. The CLI exposes it as the repeatable `--allow-module <pattern>` / `--deny-module <pattern>` flags. Setting the environment variable `VSH_CLEAN=1` is equivalent to `--clean`. The session also carries `config_dir`, `state_dir`, and `history_file`, mirrored read-only on `$host` as `CONFIG_DIR`, `STATE_DIR`, `HISTORY_FILE`, `IS_LOGIN`, `IS_INTERACTIVE`. The effective interactive state is also exposed as the top-level read-only `$IS_INTERACTIVE` variable (bool), mirroring `$host.IS_INTERACTIVE`.

### Machine-readable output, inspection & sandboxing (agent ergonomics)

Tooling and AI agents should prefer these structured surfaces over scraping human text:

- **Human error rendering (default text format):** lex/parse/check errors print the offending source line with a caret (`^`) under the error column, and unknown command/function errors suggest up to three close matches (`Did you mean: ...`, edit distance <= 2). Both are suppressed under `--error-format=json` (machine consumers keep the single-line JSON object).
- **`--error-format=json`** (also `--error-format json`, anywhere before `--`): every lex/parse/check/runtime failure prints a single JSON object to **stderr** and nothing else on that line: `{"kind":"lex|parse|check|runtime","code":<int>,"line":<int>,"col":<int>,"message":"...","trace":[...]}` (`line`/`col` are `0` for runtime errors; `trace` is empty for lex/parse/check errors and holds the real innermost-first runtime call-stack frames — see §6 "Runtime stack traces" — for runtime errors). In text mode, a runtime error with a non-empty trace prints each frame indented under the error message. Engine helpers: `VshError.error_json(err)`, `VshError.kind_name()/error_line()/error_col()/error_message()`, and `make_error_json(kind, code, line, col, message, trace)`.
- **`vsh check <file> [--json]`**: `check_source_all(src) -> Vec<VshError>` (and `check_program_all`) collect **all** static errors instead of stopping at the first. With `--json` the command prints `{"ok":true|false,"file":"...","errors":[{"kind":"...","line":...,"col":...,"message":"..."}]}` to stdout and exits `0` when ok, else `2`. Without `--json`, all collected errors are printed (honoring `--error-format`).
- **`vsh test --json [--clean] [paths...] [--filter <glob>]`**: prints `{"passed":N,"failed":N,"skipped":N,"total":N,"files":[{"file":"...","passed":N,"failed":N,"skipped":N,"results":[{"name":"...","status":"...","error":"..."}]}]}` to stdout and exits `0` iff `failed == 0`, else `1`. File-level failures (unreadable file, lex/parse/check/runtime error while loading) appear as a synthetic failed result named after the file.
- **`vsh inspect <file> [--json]`**: zero-execution static inspection (`inspect_source`): the file is tokenized and parsed **only — never evaluated**, so top-level side effects (writes, commands, output) cannot happen. It extracts declared functions (`name`, `signature`, `params` with types/aliases/`@help`/`@example`/`@in`/`@index`, `return_type`, `@help`, `@example`), `typedef`s (`name`, `fields`), and imports (`path`, `version`, `names`, `bindings`/`aliases` as `{name, alias}` records). Default output is a human-readable summary; `--json` prints the structured record (plus `file`).
- **`vsh protect` / `vsh unprotect`**: CLI access to the §8.2 VSHP envelope engine — positional value, stdin (default), `--input-file`, `--input-env`, `--out-file`/`-o`, `--prefix`, `--binary`, `--raw` (protect stdin), `--key`/`--key-env`, and `--encrypt-env <path>` / `--decrypt-env <path>` for rewriting `# vaelenv:secret` ⇄ `# vaelenv:encrypted secret` dotenv entries in place (or to `-o`). Input modes are mutually exclusive; `--readonly-fs`, `--dry-run`, and `--no-unprotect` are honored (see §8.2 "CLI subcommands").
- **Sandbox flags** (CLI flags and `RunOptions` fields, safe defaults off): `--readonly-fs` fails writes with `sandbox: filesystem is read-only`; `--allow-dir <dir>` (repeatable) fails out-of-tree reads/writes/`source` with `sandbox: path '<p>' is outside allowed directories`; `--no-exec` fails external spawning with `sandbox: external command execution is disabled` (in-process builtins and POSIX fallbacks are unaffected); `--dry-run` logs `[dry-run] <cmd> <args>` / write operations to stderr and returns success without executing or writing; `--timeout <duration>` sets the default external-command timeout. `VSH_CLEAN=1` is equivalent to `--clean`. The `timeout(duration, block)` builtin runs a block under a temporary external-command timeout.
- **Builtin parameter schemas**: `get-function <name>` and `list-functions --as-records` return real structured `params` (name/type/aliases/`is_in`/`index`/`has_default`/help) for core builtins (`builtin_introspect_record` / `builtin_param_schemas` in `pkg/engine/src/help.blood`), instead of empty lists.
- **`std/assert` aliases**: `assert-ok` / `assert-true` / `assert-false` join `ok`/`fail` in `std/assert` (`std_module_functions("assert")`), so scripts can use assertion `assert-ok(cond)` unambiguously alongside result-constructing `ok(value)`/`fail(err)`; the aliases require `import std/assert` like the other `assert-*` functions.

```sh
vsh check --json src/app.vsh                     # {"ok":false,"file":"...","errors":[...]} (exit 2)
vsh inspect src/app.vsh --json                   # declared surface only; the file is never run
vsh test --json --clean tests/                   # structured results (exit 0 iff no failures)
vsh --no-exec -c 'ls' --error-format=json        # {"kind":"runtime",...,"message":"sandbox: external command execution is disabled",...}
vsh --readonly-fs --dry-run --timeout 5s run app.vsh
VSH_CLEAN=1 vsh -c 'println "$APP_ENV"'          # no profile/rc/dir-rc loaded
printf 'println "hi $($args[0])"\n' | vsh --clean - hello    # stdin script; $args = ["hello"]
echo "my-token" | vsh protect | vsh unprotect               # prints my-token (VSHP envelope round-trip)
vsh protect --encrypt-env .env && vsh unprotect --decrypt-env .env  # rewrite # vaelenv:secret entries ⇄ encrypted
printf 'println "hi $($args[0])"\n' | vsh --clean -s -- world
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh - vscode neovim vim
curl -fsSL https://raw.githubusercontent.com/vaelworks/vaelshell/dev/editors/install.vsh | vsh -s -- --dry-run vscode
```

### `vsh complete` (shell completion integration)

```sh
vsh complete 'list-'                          # one candidate per line: list-functions, list-modules, ...
vsh complete 'git ch' --cursor 6 --json       # JSON array of { text, description, kind } records
vsh complete deploy --env pr                  # unquoted words are joined with spaces
vsh --clean complete 'list-'                  # startup flags also work before the subcommand
```

`vsh complete <line> [--cursor <n>] [--json]` initializes an evaluator, runs the normal startup files (login profile when `--login`, interactive rc, and directory-scoped `.vshrc` files — so functions and completers registered there are available) unless `--clean`/`--norc`/`--no-rc` or `--no-profile` suppresses them, then prints the candidates from the same completion engine as `complete-line` (§5): one candidate text per line by default, or a JSON array of `{ text, description, kind }` records with `--json`. This is the entry point shells use (via `complete -C` or similar) for `vsh` tab completion.

### `vsh lsp` & host packs (`vsh-host.json`)

`vsh lsp` runs the Language Server over stdio (`Content-Length`-framed JSON-RPC 2.0): diagnostics, completion, hover, document symbols, Go to Definition (`textDocument/definition`), and Signature Help (`textDocument/signatureHelp`, triggered by `(` and `,`). Completion is context-aware and environment-aware:

- **`$env.*`** — environment variable **names only** (values are never read into completion/hover output, so secrets cannot leak), taken from the server process environment plus `export`/`$env.X =` assignments written in the open document; `$env`/`$env.NAME` hover states that the value is hidden.
- **`$host.*`** — the reserved `$host` record's fields (`OS`, `ARCH`, …, `version.{SEMVER, MAJOR, MINOR, PATCH}`) complete and hover like typed host-pack globals.
- **`$PATH` executables** — cached executable names from the server's `PATH` (deduplicated, capped at 1024) in command position.
- **Imported modules** — functions from the document's `std/*`, OS (`win/*`/`linux/*`/`darwin/*`), and relative local imports (including selective `{ name as alias }` imports and the local module's exported functions, which also resolve in hover and Go to Definition), plus local `let`/`var`/`const` variables, parameters, and loop variables after `$`.
- **Context filtering** — inside `import "..."`/`from "..."` only module paths complete; after `$global.` only that global's fields; after `@` only attributes; after a known builtin's `--`/`-` only its flags (from `builtin_param_schemas`); a bare `$` prefix offers only reserved/host globals and locals.

Embedder apps (e.g. `vaelget`) extend it with **host packs** — a `vsh-host.json` per app declaring activation patterns, ambient globals, and virtual modules. Packs are discovered from `$XDG_DATA_HOME/vael/lsp-hosts/<app>/vsh-host.json` (falling back to `~/.local/share/vael/lsp-hosts/<app>/vsh-host.json`, or `%LOCALAPPDATA%\vael\lsp-hosts\<app>\vsh-host.json` on Windows) and from the workspace at `<workspace>/.vael/lsp-hosts/<app>/vsh-host.json`, which overrides a user-wide pack with the same `app`. On `initialize` the workspace root comes from `rootUri`, else `rootPath`, else the first `workspaceFolders` entry.

- **`files`** — activation globs, matched ASCII case-insensitively with `/` normalized. Supported: `{a,b,c}` brace expansion (several groups per pattern, capped at 64 expansions per entry), `*` (any chars except `/`), `**` (across `/`, so `**/foo` matches `foo`), and `?` (one char except `/`). A pattern with no `/` matches the file's basename (`vpkg.{vsh,vash}` matches `repo/sub/vpkg.vash`); a pattern with `/` matches the full path or any `/`-aligned suffix (`scripts/{install,uninstall}.{vsh,vash}` matches `repo/pkg/scripts/install.vsh` but not `repo/myscripts/install.vsh`). An empty `files` list activates everywhere.
- **`globals`** — ambient names always passed to the checker, in any of three shapes: a legacy string list (`["ctx"]`), an object list (`[{"name":"ctx","type":"VaelgetContext","doc":"...","fields":{...}}]`), or an object map keyed by name (`{"ctx":{"type":"...","doc":"...","fields":{...}}}` or the shorthand `{"ctx":"VaelgetContext"}`). `"fields"` is either an object map (`{ "os": "str", "vars": {"type":"record","doc":"...","fields":{...}} }`) or a list of `{name,type,doc,fields}`. Typed globals drive `$<name>` completions (with type/doc) and dotted-chain completions/hover: `$ctx.` and `$ctx.vars.` complete nested fields, and hovering any segment of `$ctx.vars.version` shows its type, doc, and (for records) field list.
- **`virtual_modules`** — maps module names to stubs or metadata: a relative `.vsh` stub path (`"mod": "stubs/config.vsh"`, traversal-rejected), an inline object (`{"path":"..."}` / `{"source":"..."}`), or a declarative object (`{"doc":"...","functions":[{"name":"define-config","signature":"(cfg: record) -> record","doc":"..."}]}`) declaring function signatures and docs with no stub file. Stub and declarative functions surface in completions and hover.

### Interactive REPL

- **Startup:** `run_repl` sources profile/rc files once (per the flags above; the CLI sets `is_interactive` when launching the REPL) and loads persistent history from `$host.HISTORY_FILE`.
- **Multi-line buffering:** input is accumulated until balanced. Open `{`/`[`/`(` delimiters, unclosed single/double/backtick quotes (backslash escapes honored in double/backtick quotes), and a trailing `\` continuation all trigger the `... ` continuation prompt; `//` comments are skipped when scanning. Only the complete buffer is evaluated An unterminated heredoc (`<<EOF` with no closing `EOF` line yet) also triggers continuation.
- **Persistent history (structured JSONL):** every non-empty submitted command is appended to `$host.HISTORY_FILE` (parent directories are created as needed; I/O errors are ignored) and is available via the `history()` builtin. New entries are one compact JSONL line per command — `{"cmd":...,"cwd":...,"exit_code":...,"duration_ms":...}` — with structured `HistoryEntry` values kept on the evaluator alongside the legacy `Vec<str>` history; the exit code and duration are recorded when execution finishes. Embedded newlines in multi-line commands are escaped in the JSON and restored on load. Loading is backwards compatible: lines not starting with `{` are treated as legacy plain-text entries (empty `cwd`, exit code 0). The `history` builtin accepts optional flags (command style `--cwd` / `--ok` / `--as-records`, or call/named equivalents): `--cwd` keeps entries recorded in the current working directory, `--ok` keeps exit-code-0 entries, and `--as-records` returns `list[record]` values `{ cmd, cwd, exit_code, duration_ms }` instead of plain strings.
- **Raw-mode line editing (TTY only):** when stdin is a terminal (Unix `/dev/pts/*`), each line is edited in raw no-echo mode — the terminal state is saved with `stty -g` (via `stty -F /dev/tty`) and **always restored before the command runs** and on exit/EOF/Ctrl-C. Supported keys: **Tab** completes via the completion engine (a single match completes inline; multiple matches insert their longest common prefix and open the interactive completion menu — up to 8 candidates below the prompt line with the active item reversed and descriptions in dim gray; **Tab/Down** and **Shift-Tab/Up** cycle, **Enter** inserts the selected candidate, **Esc** or any printable character closes the menu), **Up/Down arrows** walk the in-memory history — **prefix-filtered**: the first Up press captures the currently typed buffer as the history prefix, and subsequent Up/Down steps move only through entries starting with that prefix (Down past the newest match returns to the saved prefix line; an empty prefix walks all entries as before; any editing keypress resets history browsing and the captured prefix; the pure helpers `history_prev_match`/`history_next_match` implement the filtering), **Left/Right** move the cursor, **Backspace** deletes, **Ctrl-A/Ctrl-E** jump to line start/end, **Ctrl-W** deletes the previous word, **Ctrl-U** deletes to line start, **Ctrl-K** deletes to line end, **Ctrl-Left/Ctrl-Right** and **Alt-B/Alt-F** move word-wise, **Ctrl-C** cancels the current line, **Ctrl-D** exits on an empty line, **Ctrl-R** performs reverse incremental history search (the current buffer is the query; repeated presses walk to older matches), and **Enter** submits (honoring multi-line continuation). Cursor movement, backspace, and redraw step by UTF-8 codepoint boundaries, so multi-byte characters edit cleanly. The pure helpers behind these behaviours (`find_history_hint`, `prev_word_pos`/`next_word_pos`, `delete_prev_word`/`delete_to_line_start`/`delete_to_line_end`, `parse_bracketed_paste`/`strip_bracketed_paste_markers`, `highlight_input_line`) are public in `vaelshell.repl` and unit-tested.
- **Bracketed paste:** entering raw mode emits `ESC[?2004h` and restoring the terminal (before command execution, on Ctrl-C/Ctrl-D, and on exit) emits `ESC[?2004l`. Pasted text framed by `ESC[200~`...`ESC[201~` is inserted verbatim into the buffer — Enter and Tab inside a paste neither submit nor complete.
- **Inline history autosuggestions:** at end of line, the newest history entry starting with the current buffer (see `find_history_hint`) is rendered after the cursor in dim gray (`ESC[90m`); **Right-arrow** or **Ctrl-E** accepts it into the buffer.
- **Live syntax highlighting:** in raw mode the buffer is redrawn through `highlight_input_line` (built on `vaelshell.engine.tokenize`, falling back to the plain line when lexing fails on an unfinished string/token while typing): keywords magenta, a known command in position 0 green (unknown red), strings yellow, `$variables` blue, numbers/durations green, `@attributes` magenta, `--flags` dim, `//` comments dim gray. `NO_COLOR` and `TERM=dumb` disable coloring. Original whitespace/characters are preserved exactly.
- **Right and transient prompts:** when `$host.rprompt` is non-empty it is rendered right-aligned on the prompt line (terminal width from `$COLUMNS`, default 80); when `$host.transient_prompt` is non-empty, the submitted line is rewritten with it before execution.
- **Cooked mode (non-TTY):** when stdin is piped or captured (tests), the original cooked-line loop runs completely unchanged, keeping piped sessions 100% deterministic; if raw mode cannot be entered (`stty` unavailable), the REPL likewise falls back smoothly to cooked lines.

```sh
vsh                    # interactive REPL (loads ~/.config/vsh/vshrc.vsh etc.)
vsh --login            # login REPL (also loads profile, and logout on exit)
vsh --clean            # REPL with no profile/rc/logout
vsh --rc ~/myrc.vsh    # REPL with a custom rc file
vsh --login script.vsh # script that explicitly opts into profile loading
```

---

## 11. Implementation Architecture (Blood)

- **Repo:** `/home/dev/work/vaelshell`
- **Blood dependencies:** `neotales.exec`, `neotales.os.env`, `neotales.dotenv` (omitting `neotales.exec_script`).
- **Planned modules:**
  - `lexer` — tokens, string interpolation, `\` continuation/escapes, comments.
  - `ast` — typed AST for statements, expressions, commands, pipelines, redirections, `typedef`, attributes.
  - `parser` — recursive-descent parser with command/expression disambiguation.
  - `checker` — static type hints, definite assignment, `const` evaluation, `env` protection.
  - `value` — runtime values (`string`, `long`, `double`, `bool`, `binary`, `duration`, `datetime`, `semver`, `secret`, `list`, `slice`, `record`, `result`, `error`, `fn`, `null`, `undefined`).
  - `eval` — interpreter, scope/closures, `try`/`catch`/`result`, path traversal `$.`, command & option-flag dispatch.
  - `builtins` — core builtins, `std/*` modules, optional `vaelshell.posix` fallbacks (Windows-default).
  - `cli` — `vsh` entrypoint (`vsh` REPL, `vsh run`, `vsh -c`, `vsh -`/`vsh -s` stdin scripts, `vsh check [--json]`, `vsh inspect [--json]`, `vsh test --json`, `vsh complete`, `vsh pkg`, `vsh protect`, `vsh unprotect`, `--no-runtime-types`, `--posix-fallbacks`, `--error-format=json`, and the `--readonly-fs`/`--allow-dir`/`--no-exec`/`--dry-run`/`--timeout` sandbox flags backed by `RunOptions`).

---

## 12. TODO / Planned Security & Features

- [ ] **Code signing & signed-only execution policy:**
  - Sign individual `.vsh`/`.vash` scripts and `module.vshm` module bundles (verifying `module.vshm` + all listed `files`).
  - Enforce a signed-only execution policy (e.g. `AllSigned` / `--require-signed` / system policy config) that refuses to run or `import`/`source` any unsigned or tampered script/module.
  - Trusted public-key / keyring management (`vsh sign ...`), backed by audited cryptography (do not rely on Blood's pre-alpha unaudited `std.crypto`). (The SHA-256 `.vshrc` trust store in §10 is implemented as a stop-gap, not code signing.)
