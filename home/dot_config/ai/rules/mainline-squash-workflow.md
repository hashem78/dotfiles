# Mainline Squash Workflow

Applies to all projects.

- **Work on `mainline` (or the repo's default branch), not feature branches.** Commit and build
  directly on it. Do not create a side branch for a change unless the user explicitly asks for one,
  or a rule requires it (e.g. the default-branch-protection guidance in the environment prompt when
  starting fresh work with no user direction). When in doubt, ask.
- **Keep related work as one logical commit.** Multiple edits that together form a single change
  (including a step that introduces something and a later step that removes or reworks it) belong in
  one squashed commit whose net diff is the final state. Do not leave introduce-then-undo history.
- **Always ask before squashing.** Before running any history-rewriting squash (`git reset --soft`,
  `git rebase -i`, `git merge --squash`, `commit --amend` that folds in other commits), stop and get
  the user's explicit go-ahead. Ask which shape they want (one squashed commit, keep N commits, or
  leave as-is). This is per squash, not a standing approval.
- **Squash only unpushed local work.** Never rewrite history that has been pushed or shared without
  explicit direction. Combined with the git-push-approval rule: nothing is pushed without "yes, git
  push", so squashing local commits before that is safe.
- Follow the git-commit-style rule for the resulting subject line (Conventional Commits, subject
  only, no body) and git-staging-hygiene for what goes in.
