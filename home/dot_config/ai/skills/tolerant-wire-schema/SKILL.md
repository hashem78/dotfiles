---
name: tolerant-wire-schema
description: Use when parsing an external or streamed payload you don't control (SSE events, API responses, webhooks) with zod. Make the schema degrade instead of throw, and make new fields forward-compatible.
---

# Tolerant wire-schema parsing (zod)

## When this triggers
You're writing/editing a zod schema for a payload from a backend, stream, or
third party — anything where the wire shape can lag, partially fail, or evolve
independently of this code.

## The rules

**1. Degrade, don't throw.** Give fields defaults so a partial/degraded payload
still yields a usable object:
```ts
z.object({
  calls:  z.number().default(0),
  tools:  z.record(ToolStat).default({}),
  label:  z.string().catch('unknown'),   // .catch = fall back on invalid, not just missing
})
```

**2. Drop malformed frames; never fail the whole stream.** In a streaming
parser, `safeParse` each frame and skip failures — one bad frame must not kill
the connection:
```ts
const r = EventSchema.safeParse(json)
if (r.success) out.push(r.data)   // else: silently drop this frame
```

**3. New fields are `.nullish()` by default — forward-compat.** When adding a
field the backend hasn't shipped (or might remove), make it optional and guard
the UI on presence. Then old and new servers both parse, and the feature simply
stays hidden until the data arrives — no coordinated deploy, no crash on either
side:
```ts
elapsed_ms: z.number().nullish(),          // pre-deploy backend omits it -> still parses
```
```tsx
{value != null && <Stat>{value}</Stat>}    // shows up the moment it lands
```

## Why it matters
Backend metric/event contracts churn (a field gets added, renamed, reverted).
Strict schemas turn every such change into a coordinated frontend deploy or a
runtime crash. Tolerant schemas absorb the churn: this session an `elapsed_ms`
field was added then removed a version later, and `.nullish()` + a presence
guard meant neither change broke the client mid-flight.

## Don't over-correct
Tolerance is for shape/availability drift, not for silently accepting garbage in
fields you *do* control end-to-end. And do NOT reflexively rename wire fields to
local casing — mirror the wire shape; transform only at a deliberate boundary.
