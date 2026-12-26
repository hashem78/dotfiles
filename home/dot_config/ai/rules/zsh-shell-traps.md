# zsh Shell Traps

Applies to every command run through the agent shell on these machines, because that shell is zsh,
not bash. Each trap below was verified in it on 2026-10-02.

- **Never start a word with `=`.** zsh equals-expansion treats `=foo` as "the path of command
  `foo`", so a separator line fails: `echo ======` gives `(eval):1: ===== not found`. Quote it
  (`echo '======'`) or, better, do not print separator lines at all.
- **An unquoted variable does not split into words.** `F="a b c"; printf '[%s]\n' $F` prints one
  `[a b c]`, where bash prints three. So a variable holding a file list silently becomes a single
  argument. Use an array, or `${=F}` to force splitting, or pipe the list through `xargs`.
- **An unmatched glob aborts the whole command line.** zsh does not pass the pattern through as
  bash does; it fails with `no matches found: <pattern>` and exit 1, and nothing after it runs.
  One missing path therefore kills a command that would otherwise have matched everything else.
  When a pattern may legitimately match nothing, guard it: `setopt local_options null_glob`, or
  `ls <dir> 2>/dev/null`, or run that line under `bash -c`.
- **Never put a zsh history modifier in anything bash will run.** `${C:t}` is the basename in zsh,
  but in bash it is substring expansion from offset 0, so it returns the **whole string** with no
  error. A script with a bash shebang, or a heredoc fed to `bash`, gets a silently wrong path. Use
  `$(basename "$C")` in anything portable.
- **Never name a variable `path`** (nor `cdpath`, `fpath`, `manpath`). In zsh, `path` is the array tied
  to `PATH`, so `while read -r mode type sha path` replaces `PATH` with a filename on the first
  iteration. Every later command then fails with `command not found`, and any `2>/dev/null` on it
  hides that, so a check reports "missing" for everything it tested. That produced a false
  "108 of 108 files missing" on 2026-10-03, minutes before a deletion. Use `file` or `rel`, or run the
  loop under `bash -c`.
- **Bracket the first character of any `pkill -f` pattern.** The agent's own shell command contains
  the pattern, so `pkill -f 'tunnel create'` matches that shell and kills it (exit 144). Write
  `pkill -f '[t]unnel create'`.
- **`cat` is `bat` on these machines.** The shell profile aliases it, so a
  missing file fails as `[bat error]: 'a.filter': No such file or directory (os error 2)` rather than with
  cat's message, which reads like a tool failure. Use `/bin/cat` in scripts and in anything that parses
  the output.
- **`disown` inside a subshell has no job.** `(nohup cmd & disown) && next` fails with
  `(eval):disown:1: no current job`, so the subshell exits 1 and nothing after `&&` runs. Write
  `nohup cmd > log 2>&1 < /dev/null & disown` at top level, then the next command on its own line.

**Why:** these cost real time, the equals-expansion one repeatedly, because each failure looks like a problem with the command
rather than with the shell. They are shell semantics, not package or tool behaviour, so no skill
owns them.

**How to apply:** before running a command, scan it for a leading `=`, an unquoted list variable, a
glob that might not match, a zsh modifier crossing into bash, a variable named `path`, a bare
`pkill -f` pattern, a `cat` whose output is parsed, and a `disown` after a subshell. Any loop that feeds a safety decision (what to delete, what is missing) belongs
under `bash -c`, where none of these apply. When a
command fails in a way that makes no sense for the tool being called, suspect the shell first.
