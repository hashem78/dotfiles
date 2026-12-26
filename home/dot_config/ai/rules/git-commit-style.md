# Git Commit Style

Applies to all projects.

- **Always use Conventional Commits**: a single `type: subject` line (`feat:`, `fix:`, `refactor:`,
  `chore:`, `docs:`, `test:`, `build:`, etc.). Use `scope` when helpful, e.g. `fix(cart): ...`.
- **Subject line only. Never write a commit body/description.** No paragraphs, no bullet points, no
  "why" explanation in the commit message, even for large or non-obvious changes.
- Rationale, design notes, and context belong in design/summary docs or the PR description, not in the
  commit message.
- When re-messaging or squashing existing commits, keep only the conventional-commit subject and drop
  any body.
