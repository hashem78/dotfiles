import { chromium, devices } from './pw.mjs'

const usage = `usage: pw shot <url> <out.png> [--viewport=1600x1000] [--scale=1] [--wait=1500] [--wait-for=<css>]
                [--full-page] [--selector=<css>] [--device="Pixel 7"] [--dark] [--ignore-https] [--timeout=30000]`
const [url, out, ...rest] = process.argv.slice(2)
if (!url || !out) {
  console.error(usage)
  process.exit(2)
}
const opts = Object.fromEntries(
  rest.map((arg) => {
    const m = arg.match(/^--([\w-]+)(?:=(.*))?$/)
    if (!m) {
      console.error(`unknown argument ${arg}\n${usage}`)
      process.exit(2)
    }
    return [m[1], m[2] ?? true]
  }),
)
const [width, height] = String(opts.viewport ?? '1600x1000').split('x').map(Number)
const device = opts.device ? devices[opts.device] : undefined
if (opts.device && !device) {
  console.error(`unknown device ${opts.device}`)
  process.exit(2)
}

const browser = await chromium.launch()
try {
  const context = await browser.newContext({
    ...(device ?? { viewport: { width, height }, deviceScaleFactor: Number(opts.scale ?? 1) }),
    ignoreHTTPSErrors: Boolean(opts['ignore-https']),
    colorScheme: opts.dark ? 'dark' : 'light',
  })
  const page = await context.newPage()
  const errors = []
  page.on('pageerror', (e) => errors.push(e.message))
  const response = await page.goto(url, { waitUntil: 'networkidle', timeout: Number(opts.timeout ?? 30000) })
  if (opts['wait-for']) await page.waitForSelector(opts['wait-for'], { timeout: Number(opts.timeout ?? 30000) })
  await page.waitForTimeout(Number(opts.wait ?? 1500))
  const target = opts.selector ? page.locator(opts.selector).first() : page
  await target.screenshot({ path: out, ...(opts.selector ? {} : { fullPage: Boolean(opts['full-page']) }) })
  console.log(`${out}  HTTP ${response?.status() ?? '-'}  ${errors.length} page error(s)${errors.length ? ': ' + errors.join(' | ') : ''}`)
} finally {
  await browser.close()
}
