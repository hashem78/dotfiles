# No AI Attribution

Applies to all projects, and to every artifact written on the user's behalf.

- **Never add an AI attribution line, footer, or banner.** This includes the generated-by footer
  some tooling appends to PR descriptions.
- **Never add a `Co-Authored-By` trailer** naming Claude, Anthropic, or any model, and never add
  "Generated with Claude Code" or similar to a commit message.
- Applies to: PR descriptions, PR comments and replies, commit messages, design and working docs, issues,
  wiki pages, chat messages, and code comments.
- **Remove the footer if tooling adds it.** When a template or a tool injects an attribution line into content being raised, strip it before submitting rather than
  leaving it for the user to delete.
- Do not replace it with a softer variant. No "AI-assisted", no "drafted with an assistant", no
  model name in parentheses, no robot emoji.

**Why:** the user reviews and owns everything that goes out under their name, so a generated-by
banner is both noise and a misleading signal about authorship.

**How to apply:** write the artifact and stop. Add nothing about how it was produced. If a template
or command supplies the line, delete it in the same step. Composes with [[writing-style]] (no slop)
and [[git-commit-style]] (subject line only, no body).
