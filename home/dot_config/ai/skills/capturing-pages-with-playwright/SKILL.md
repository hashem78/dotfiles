---
name: capturing-pages-with-playwright
description: Use before ANY headless-browser work on these machines (screenshots, visual QA of a diagram or webapp, scraping a rendered page, scripted clicks), and when `npx playwright` asks to install a different version, or when `uvx playwright` says the browser executable does not exist. Provides `pw shot`, `pw run` and `pw doctor` on one pinned Playwright.
---

# Capturing pages with Playwright

One pinned Playwright for every agent and every workspace. Never run `npx playwright`, `npx -y playwright`,
`uvx --from playwright` or `pip install playwright`: each pulls the newest release, whose Chromium build is not in
`~/.cache/ms-playwright`, and fails or downloads a second browser.

```bash
P=~/.config/ai/skills/capturing-pages-with-playwright/scripts/pw
$P doctor                                              # repair and verify; run first on a new machine
$P shot http://127.0.0.1:8020/ /tmp/qa/page.png        # 1600x1000, waits for network idle plus 1.5 s
$P shot <url> out.png --full-page --wait=3000 --scale=2 --wait-for='.react-flow' --selector='header'
$P shot <url> out.png --device="Pixel 7" --ignore-https --dark
$P run my-flow.mjs args...                             # a script that does more than one shot
```

`pw shot` prints the HTTP status and every uncaught page error, so a blank or broken page shows in the output
and not only in the image. Look at the PNG with the Read tool before reporting a visual check as done.

## Scripts for multi-step flows

Import the browser from this skill, never from a package's own `node_modules`:

```js
import { chromium } from '/home/<you>/.config/ai/skills/capturing-pages-with-playwright/scripts/pw.mjs'
const browser = await chromium.launch()
```

`pw where` prints that path on any machine. Run the script with `pw run`, which installs anything missing first.
`pw.mjs` also exports `firefox`, `webkit`, `devices`, `_android` (Chrome on an Android emulator over adb), `VERSION` and `PW_HOME`. Keep throwaway scripts in their own
directory under `/tmp`, and anything worth keeping in a skill, not in `/tmp`, which is wiped.

## How it stays fixed

| Failure | Cause | Fix in this skill |
| --- | --- | --- |
| `npx` wants to install `playwright@1.64.1`, or `Executable doesn't exist at .../chromium-<rev>` | an unpinned Playwright whose browser revision is not cached | Playwright `1.62.1` lives in `~/.local/share/pw-capture/1.62.1`, outside `/tmp` and outside the dotfiles tree, and matches `chromium-1234` |
| the helper script is gone | it was kept in `/tmp` | the scripts live here, in the dotfiles repo |

On a fresh Ubuntu machine Chromium also needs system libraries (libnss3, libgbm1 and others). When the first launch
fails with "error while loading shared libraries", install them once with
`sudo env "PATH=$PATH" node ~/.local/share/pw-capture/<version>/node_modules/playwright/cli.js install-deps chromium`,
then run `pw doctor` again.

To move to a newer Playwright, change `VERSION` in `scripts/pw.mjs`, then run `pw doctor`, which installs the matching browser.
