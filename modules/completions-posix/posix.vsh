// completions-posix: Docopt completion specs for common POSIX utilities.
// Import this module (see ../README.md), then call
// register-posix-completions() (importing also auto-registers). Positional
// <file>/<path>/<dir>/<source>/<dest> slots fall back to filesystem path
// completion automatically.

let ls_docopt_text = <<DOC
Usage:
  ls [options] [<file>...]

Options:
  -l             long listing format
  -a, --all      include hidden files
  -R, --recursive list subdirectories recursively
  -t             sort by modification time
  -h, --human-readable print sizes in human readable form
  -1             list one file per line
DOC

let cp_docopt_text = <<DOC
Usage:
  cp [options] <source> <dest>

Options:
  -r, --recursive    copy directories recursively
  -f, --force        overwrite destination files without asking
  -i, --interactive  prompt before overwriting
  -v, --verbose      explain what is being done
  -p, --preserve     preserve attributes
DOC

let mv_docopt_text = <<DOC
Usage:
  mv [options] <source> <dest>

Options:
  -f, --force        overwrite without asking
  -i, --interactive  prompt before overwriting
  -v, --verbose      explain what is being done
  -n, --no-clobber   do not overwrite existing files
DOC

let rm_docopt_text = <<DOC
Usage:
  rm [options] <file>...

Options:
  -r, --recursive  remove directories and their contents
  -f, --force      ignore nonexistent files, never prompt
  -i, --interactive prompt before every removal
  -v, --verbose    explain what is being done
DOC

let mkdir_docopt_text = <<DOC
Usage:
  mkdir [options] <dir>...

Options:
  -p, --parents   create parent directories as needed
  -v, --verbose   print a message for each created directory
  -m <mode>       set file mode (like chmod)
DOC

let chmod_docopt_text = <<DOC
Usage:
  chmod [options] <mode> <file>...

Options:
  -R, --recursive  change files in directory trees
  -v, --verbose    output a diagnostic for every file processed
  -c, --changes    like verbose, but only for files whose mode changes
DOC

let chown_docopt_text = <<DOC
Usage:
  chown [options] <owner> <file>...

Options:
  -R, --recursive  operate on files in directory trees
  -v, --verbose    output a diagnostic for every file processed
  -h, --no-dereference affect links themselves instead of targets
DOC

let grep_docopt_text = <<DOC
Usage:
  grep [options] <pattern> [<file>...]

Options:
  -i, --ignore-case    ignore case distinctions in pattern
  -n, --line-number    prefix each line with its line number
  -r, --recursive      search files recursively
  -v, --invert-match   select non-matching lines
  -c, --count          print only a count of matching lines
  -e <pattern>         pattern to search for
DOC

let find_docopt_text = <<DOC
Usage:
  find [<path>...] [options]

Options:
  -name <pattern>  match files by name pattern
  -type <type>     match files by type (f, d, l)
  -maxdepth <n>    limit search depth
  -mtime <n>       match files by modification time
DOC

let tar_docopt_text = <<DOC
Usage:
  tar [options] <archive> [<file>...]

Options:
  -c, --create      create a new archive
  -x, --extract     extract files from an archive
  -t, --list        list archive contents
  -z, --gzip        filter through gzip
  -j, --bzip2       filter through bzip2
  -f <archive>      archive file name
  -v, --verbose     verbosely list files processed
DOC

let curl_docopt_text = <<DOC
Usage:
  curl [options] <url>

Options:
  -o <file>, --output=<file>  write output to file
  -O, --remote-name   save to a file named after the URL
  -H <header>         custom request header
  -X <method>         request method
  -d <data>           HTTP POST data
  -L, --location      follow redirects
  -s, --silent        silent mode
  -I, --head          fetch headers only
  -f, --fail          fail silently on HTTP errors
  -u <user>           user and password for authentication
DOC

let ssh_docopt_text = <<DOC
Usage:
  ssh [options] <host> [<command>]

Options:
  -p <port>      port to connect to
  -i <identity>  identity file for public key authentication
  -l <user>      login name
  -v, --verbose  verbose mode
  -N             do not execute a remote command
  -f             request authentication agent forwarding
DOC

let ln_docopt_text = <<DOC
Usage:
  ln [options] <target> <link>

Options:
  -s, --symbolic  make symbolic links instead of hard links
  -f, --force     remove existing destination files
  -v, --verbose   print the name of each link created
DOC

let sort_docopt_text = <<DOC
Usage:
  sort [options] [<file>...]

Options:
  -r, --reverse   reverse the result of comparisons
  -n, --numeric   compare according to numeric string value
  -u, --unique    output only the first of an equal run
  -k <field>      sort by the given key field
  -t <sep>        use sep as the field separator
  -o <file>       write result to file instead of stdout
DOC

let head_docopt_text = <<DOC
Usage:
  head [options] [<file>...]

Options:
  -n <lines>, --lines=<lines>  print the first <lines> lines
  -c <bytes>                   print the first <bytes> bytes
  -q, --quiet                  never print headers for filenames
  -v, --verbose                always print headers for filenames
DOC

let tail_docopt_text = <<DOC
Usage:
  tail [options] [<file>...]

Options:
  -n <lines>, --lines=<lines>  output the last <lines> lines
  -c <bytes>                   output the last <bytes> bytes
  -f, --follow                 follow file growth
  -q, --quiet                  never print headers for filenames
  -v, --verbose                always print headers for filenames
DOC

let du_docopt_text = <<DOC
Usage:
  du [options] [<path>...]

Options:
  -h, --human-readable  print sizes in human readable format
  -s, --summarize       display only a total for each argument
  -a, --all             show counts for all files
  -L, --dereference     dereference all symbolic links
  -d <depth>            print only entries up to depth levels
DOC

let df_docopt_text = <<DOC
Usage:
  df [options] [<path>...]

Options:
  -h, --human-readable  print sizes in human readable format
  -i, --inodes          list inode information instead of blocks
  -T, --print-type      print file system type
  -x <fstype>           exclude filesystems of the given type
DOC

export fn register-posix-completions() bool {
  register-docopt-completer "ls" $ls_docopt_text
  register-docopt-completer "cp" $cp_docopt_text
  register-docopt-completer "mv" $mv_docopt_text
  register-docopt-completer "rm" $rm_docopt_text
  register-docopt-completer "mkdir" $mkdir_docopt_text
  register-docopt-completer "chmod" $chmod_docopt_text
  register-docopt-completer "chown" $chown_docopt_text
  register-docopt-completer "grep" $grep_docopt_text
  register-docopt-completer "find" $find_docopt_text
  register-docopt-completer "tar" $tar_docopt_text
  register-docopt-completer "curl" $curl_docopt_text
  register-docopt-completer "ssh" $ssh_docopt_text
  register-docopt-completer "ln" $ln_docopt_text
  register-docopt-completer "sort" $sort_docopt_text
  register-docopt-completer "head" $head_docopt_text
  register-docopt-completer "tail" $tail_docopt_text
  register-docopt-completer "du" $du_docopt_text
  register-docopt-completer "df" $df_docopt_text
  true
}

register-posix-completions
