import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

// Pinned to the build of the Chromium in ~/.cache/ms-playwright/chromium-1234. Bump it only together with
// `pw doctor`, which installs the matching browser.
export const VERSION = '1.62.1'
export const PW_HOME = path.join(process.env.XDG_DATA_HOME ?? path.join(os.homedir(), '.local/share'), 'pw-capture', VERSION)

const entry = path.join(PW_HOME, 'node_modules/playwright/index.mjs')
if (!fs.existsSync(entry)) {
  throw new Error(`Playwright ${VERSION} is not installed at ${PW_HOME}; run ${path.join(path.dirname(fileURLToPath(import.meta.url)), 'pw')} doctor`)
}
// _android drives Chrome on an emulator or device over adb.
export const { chromium, firefox, webkit, devices, _android } = await import(entry)
