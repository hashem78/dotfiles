# Git Staging Hygiene

Applies to all projects.

- **Always run `git status` immediately before every `git commit`** (including `git commit --amend`),
  and read the output. Never commit without first seeing exactly what is staged.
- **Never use `git add -A`, `git add .`, or `git commit -a` blind.** These sweep in build output,
  IDE metadata, logs, and other untracked junk. Prefer staging explicit paths (`git add <path>...`).
  If you do use a broad add, run `git status` first and confirm every listed path belongs in the
  commit.
- **Before committing, verify no slop is staged.** Watch for and exclude: compiled/build output
  (`build/`, `bin/`, `dist/`, `cdk.out/`, `*.class`, `*.pyc`, `__pycache__/`, `node_modules/`), IDE
  metadata (`.classpath`, `.project`, `.factorypath`, `.settings/`, `.idea/`, `*.iml`, `.vscode/`),
  logs (`*.log`), and local caches (`.gradle/`, `.eslintcache`). When in doubt whether a file
  belongs, leave it out and ask.
- **If junk is not ignored, fix the root cause.** Add the pattern to the package's `.gitignore` in
  the same change, rather than only unstaging it, so it cannot recur.
- **After `git add`, run `git status` (or `git diff --cached --stat`) one more time** to confirm the
  staged set is exactly what you intend before committing.
