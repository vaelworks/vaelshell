// completions-bat: Docopt completion pack for `bat`.
// Import this module (see ../README.md), then call
// register-bat-completions() (importing also auto-registers). <theme> and
// <language> resolvers query `bat --list-themes` / `--list-languages` and
// return [] when bat is not installed.

let bat_docopt_text = <<DOC
Usage:
  bat [options] [<file>...]

Options:
  -l <language>, --language=<language>  set the language for syntax highlighting
  --theme=<theme>        set the theme for syntax highlighting
  --style=<style>        configure which decorations to show (full, plain, header, grid, numbers)
  --paging=<when>        when to use the pager (auto, never, always)
  --color=<when>         when to use colors (auto, never, always)
  --decorations=<when>   when to show decorations (auto, never, always)
  --line-range=<range>   only print the given line range
  --highlight-line=<line> highlight the given line
  --list-themes          list all available themes
  --list-languages       list all available languages
  -p, --plain            show unadorned contents
  -n, --number           show line numbers
  -A, --show-all         show non-printable characters
  --tabs <width>         set tab width
  --wrap <mode>          specify wrapping mode (auto, never, character)
  --terminal-width <width> override terminal width
  -f, --force-colorization force colorization even when not a tty
  --italic-text <when>   when to use italic text (always, never, auto)
DOC

export fn register-bat-completions() bool {
  register-docopt-completer "bat" $bat_docopt_text --resolvers {
    "<theme>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(bat --list-themes)
        let ls = $raw | split "\n"
        for line in $ls {
          let ws = $line | split " "
          for w in $ws {
            if $w != "" { $out += $w; break }
          }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "theme": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(bat --list-themes)
        let ls = $raw | split "\n"
        for line in $ls {
          let ws = $line | split " "
          for w in $ws {
            if $w != "" { $out += $w; break }
          }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<language>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(bat --list-languages)
        let ls = $raw | split "\n"
        for line in $ls {
          let ws = $line | split " "
          for w in $ws {
            if $w != "" { $out += $w; break }
          }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "language": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(bat --list-languages)
        let ls = $raw | split "\n"
        for line in $ls {
          let ws = $line | split " "
          for w in $ws {
            if $w != "" { $out += $w; break }
          }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
  }
}

register-bat-completions
