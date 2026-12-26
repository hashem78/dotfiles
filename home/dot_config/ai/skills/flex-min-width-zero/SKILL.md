---
name: flex-min-width-zero
description: Use when content overflows its container horizontally, a wrapping row refuses to wrap, or a page scrolls sideways. A flex child defaults to min-width:auto and will not shrink below its content. Add min-w-0 down the whole chain.
---

# Flex children need min-w-0

## When this triggers
Something is wider than the box that should contain it: a card row that will not
wrap, a chat bubble running past the transcript edge, a page that scrolls
sideways, or a sidebar being squeezed instead of the content area giving way.
The offending element is almost never the one that looks too wide.

## The rules

**1. Every flex child that holds unbounded content needs `min-w-0`.** A flex item
computes `min-width: auto`, which means "never shrink below my content's
min-content width". One long unbreakable token or one fixed-width card makes the
item refuse to shrink, and the overflow surfaces somewhere else entirely.
```tsx
<div className="flex">
  <aside className="w-60 shrink-0">…</aside>
  <main className="min-w-0 flex-1">…</main>   {/* without min-w-0, main cannot shrink */}
</div>
```
Apply it at every level between the scroll container and the content, not just
the outermost one. Missing it on any single link re-breaks the chain.

**2. `shrink-0` on the thing that must keep its width.** Without it a fixed-width
sidebar gets compressed while the content area keeps its size, which is backwards.

**3. Use ONE max-width utility, not two.** Tailwind resolves competing utilities
by stylesheet emission order, not the order you wrote them, so `max-w-full
max-w-[85ch]` is ambiguous. Express the intent in a single value:
```tsx
className="max-w-[min(85ch,100%)]"   // caps the measure, still yields to the container
```

**4. Long unbreakable strings need explicit breaking.** Mono ids, URLs, and hashes
do not wrap by default: `break-all` for ids, `break-words` for prose.

## Why it matters
Diagnosed twice in one session. `<main className="flex-1 p-6">` lacked `min-w-0`,
so the sidebar was being squeezed at narrow viewports instead of the content
shrinking. Separately a user chat bubble measured **1216px inside a 766px
scroller**, because `flex-1 flex flex-col items-end` had no `min-w-0` and the
`inline-block` bubble sized to max-content. Adding `min-w-0` took it to 690px,
tracking its container at every viewport. Note the reported symptom pointed at a
wrapping product row that turned out to be innocent: it wrapped correctly in
isolation.

## Don't over-correct
`min-w-0` is not free everywhere. Do not sprinkle it on items that are supposed
to hold an intrinsic width (icons, avatars, fixed-width gutters), which want
`shrink-0` instead. And measure before applying: build a harness with the real
class chain and confirm which ancestor actually blows out, rather than adding
`min-w-0` to ten elements and declaring victory.
