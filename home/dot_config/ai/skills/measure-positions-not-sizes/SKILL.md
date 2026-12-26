---
name: measure-positions-not-sizes
description: Use when UI is reported invisible, blank, or "in the wrong place". Measure element positions relative to the scroll container before colour, font, or size. Sizes look self-consistent while the content sits outside the visible band.
---

# For invisible UI, measure positions before sizes

## When this triggers
"I can't see the text", "the box is empty", "it appears in the middle of the
view". The content is in the DOM, styles look applied, and every size you measure
looks plausible.

## The rules

**1. Ask where it is, not how big it is.** The decisive probe is the position of
the content relative to its scroll container:
```js
const sc = document.querySelector('.scroller')
const R = (e) => { const b = e.getBoundingClientRect()
  return { l: Math.round(b.left), t: Math.round(b.top), w: Math.round(b.width), h: Math.round(b.height) } }
;({ scroller: R(sc), content: R(sc.querySelector('.content')),
    scrollTop: sc.scrollTop, clientH: sc.clientHeight, scrollH: sc.scrollHeight,
    children: [...content.children].slice(0, 4).map(R) })
```
A container whose `clientHeight` equals its `scrollHeight` is not scrolling. A
child whose `top` is thousands of pixels below the container's `top` is laid out
correctly and parked off-screen.

**2. Sum the parts and compare to the whole.** `8804 ≈ 4395 + 4395` was the tell
that a gutter and a content pane had stopped being side-by-side flex items and
were stacking vertically as blocks. Geometry that adds up the wrong way names the
broken property.

**3. Rule out stale unpainted values early.** An editor that is not focused often
has `display: none` on its cursor, so a cursor at `top: 4358px` is a stale value
that was never painted. Confirm an element is actually rendered before reasoning
from its coordinates.

**4. Ask for a screenshot early.** One screenshot localised the problem faster
than several rounds of numbers: the box was the right height, the gutter painted,
only the content area was empty. That immediately excluded height and colour.

## Why it matters
Six rounds went into sizes, fonts, cascade order, and colour on a "blank editor",
including three wrong remote diagnoses. Every size and colour reading was
self-consistent and correct: `color: oklch(0.984 …)`, `opacity: 1`, real glyph
dimensions. One position probe settled it: `content.top` was 4395px below
`scroller.top`, and the sticky gutter kept painting line numbers while the text
sat outside the visible band.

## Don't over-correct
Positions are the first probe, not the only one. Once geometry is explained, the
usual suspects (colour, `visibility`, `opacity`, stacking) still apply. And when
a remote environment cannot be reproduced locally, get the measurement from the
real page instead of shipping another theory: local reproductions that keep
passing are evidence the bug is not where you are looking.
