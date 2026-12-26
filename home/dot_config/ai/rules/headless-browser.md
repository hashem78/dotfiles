# Headless Browser: One Pinned Playwright

Applies to every agent and every workspace on these machines.

- **Use the `capturing-pages-with-playwright` skill for any headless-browser work**: screenshots, visual QA,
  rendered-page scraping, scripted clicks. Shoot with `~/.config/ai/skills/capturing-pages-with-playwright/scripts/pw shot`,
  or import `chromium` from that directory's `pw.mjs` and run the script with `pw run`.
- **Never `npx playwright`, `uvx --from playwright`, `pip install playwright`, or a fresh `npm install playwright`.**
  Each picks a version whose Chromium build is not cached, and the capture fails or downloads a second browser.
- **When a launch fails, run `pw doctor` before anything else.** It installs the pinned version
  and proves that Chromium launches.

**Why:** captures broke the same ways for weeks: an unpinned version, and helpers kept in `/tmp`. Each agent
rediscovered one of them.

**How to apply:** before the first browser command in a task, read the skill.
