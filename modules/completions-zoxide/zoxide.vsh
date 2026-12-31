// completions-zoxide: Docopt completion packs for `zoxide`, `z` and `zi`.
// Import this module (see ../README.md), then call
// register-zoxide-completions() (importing also auto-registers). The
// <dir>/<query> resolver lists frecency-ranked directories from
// `zoxide query -l` and returns [] when zoxide is not installed.

let zoxide_docopt_text = <<DOC
Usage:
  zoxide add <path>
  zoxide edit [<query>]
  zoxide import [options] <file>
  zoxide init [options] <shell>
  zoxide query [options] [<keyword>...]
  zoxide remove [options] <path>
  zoxide remove --interactive [<keyword>...]

Options:
  -l, --list           list matching directories
  -s, --score          print the matched directory with its score
  --exclude <path>     exclude the given path from results
  -i, --interactive    prompt interactively for a match
  --hook <hook>        init hook (none, prompt, pwd)
  --no-aliases         do not define the z and zi aliases
  --cmd <cmd>          rename the jump command
DOC

let z_docopt_text = <<DOC
Usage:
  z <dir>

Options:
  -h, --help  print help
DOC

let zi_docopt_text = <<DOC
Usage:
  zi [<query>]

Options:
  -h, --help  print help
DOC

export fn register-zoxide-completions() bool {
  var dir_resolvers = {
    "<dir>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "dir": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<query>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "query": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<keyword>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "keyword": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(zoxide query -l)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
  }
  register-docopt-completer "zoxide" $zoxide_docopt_text --resolvers $dir_resolvers
  register-docopt-completer "z" $z_docopt_text --resolvers $dir_resolvers
  register-docopt-completer "zi" $zi_docopt_text --resolvers $dir_resolvers
  true
}

register-zoxide-completions
