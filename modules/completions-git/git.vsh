// completions-git: Docopt completion pack for `git`.
// Import this module (see ../README.md), then call register-git-completions()
// (importing also auto-registers). Dynamic <branch>/<remote>/<tag>/<ref>
// resolvers shell out to git and return [] outside a git repository.

let git_docopt_text = <<DOC
Usage:
  git status [options]
  git add [options] <path>...
  git commit [options]
  git checkout [-b <branch>] <ref>
  git switch [-c <branch>] <branch>
  git branch [options]
  git merge <branch>
  git rebase <branch>
  git pull [options] [<remote> [<branch>]]
  git push [options] [<remote> [<branch>]]
  git fetch [options] [<remote>]
  git log [options]
  git diff [options]
  git stash [options]
  git tag [options] [<tag>]
  git remote [options]
  git remote add <name> <url>
  git remote remove <name>
  git reset [options] [<ref>]
  git restore [options] <path>
  git cherry-pick <commit>
  git worktree list
  git worktree add <path> [<branch>]
  git submodule [options]

Options:
  -m <msg>, --message=<msg>    commit or tag message
  -b <branch>, --branch=<branch> create a new branch
  -c <branch>, --create=<branch> create a new branch on checkout/switch
  -a, --all                    show information for all refs
  -v, --verbose                verbose output
  -f, --force                  force the operation
  -u, --update                 update
  --amend                      amend the previous commit
  --oneline                    show one-line log entries
  --hard                       discard working tree changes
  --soft                       keep changes staged
  --detach                     detach HEAD
  -n <namespace>, --namespace=<namespace> branch namespace prefix
DOC

export fn register-git-completions() bool {
  register-docopt-completer "git" $git_docopt_text --resolvers {
    "<branch>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git branch --format="%(refname:short)")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "branch": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git branch --format="%(refname:short)")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<remote>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git remote)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "remote": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git remote)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<tag>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git tag)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "tag": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git tag)
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "<ref>": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git branch --format="%(refname:short)")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      try {
        let raw2 = $(git tag)
        let ls2 = $raw2 | split "\n"
        for line in $ls2 {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
    "ref": { |ctx|
      var out: list[string] = []
      try {
        let raw = $(git branch --format="%(refname:short)")
        let ls = $raw | split "\n"
        for line in $ls {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      try {
        let raw2 = $(git tag)
        let ls2 = $raw2 | split "\n"
        for line in $ls2 {
          if $line != "" { $out += $line }
        }
      } catch (err) {
        $out = []
      }
      $out
    },
  }
}

register-git-completions
