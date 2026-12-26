---
name: definite-height-chain
description: Use when embedding a component that measures its own viewport (CodeMirror, virtualized list, chart) or when a panel should fill the screen. Give it a definite height through every element in the chain, derived structurally rather than with a calc(100vh - Nrem) magic number.
---

# Carry a definite height down the whole chain

## When this triggers
You are embedding something that measures its own viewport to decide what to
render (an editor, a virtualized list, a canvas chart), or you want a panel to
fill the window. Symptoms of getting it wrong: the widget grows to its full
content height, renders only a handful of rows followed by a huge blank gap, or
collapses to a few pixels.

## The rules

**1. `height: 100%` needs a definite parent at every level.** A percentage height
against an `auto` parent resolves to `auto`, and the widget sizes to content. The
chain breaks at any single link, including wrapper divs the library inserts:
```tsx
<div className="h-[520px] overflow-hidden">      {/* definite */}
  <div className="cm-theme-none h-full w-full">   {/* library wrapper needs h-full too */}
    <div className="cm-editor" />                 {/* height: 100% in index.css */}
```
Missing `h-full` on the library's own wrapper is easy to overlook because you did
not write that element.

**2. Derive the height structurally, never with a viewport magic number.**
`h-[calc(100vh-7rem)]` encodes the header height plus today's padding, and drifts
silently the moment either changes. Prefer:
```tsx
<div className="flex h-screen flex-col">      {/* root */}
  <Header />
  <div className="flex min-h-0 flex-1">       {/* min-h-0 lets the row shrink */}
    <main className="min-w-0 flex-1 p-3">
      <div className="flex h-full min-h-0 flex-col">   {/* the panel fills exactly */}
```

**3. Prefer px over rem for a fixed widget height.** `h-72` is rem-based, so a
non-16px root font size yields fractional line boxes and measurement drift. Use
`h-[520px]`.

**4. Re-measure after any size change you cause.** Toggling a mode, expanding to
full screen, or unhiding a panel changes the box; ask the widget to re-measure:
```ts
const frame = requestAnimationFrame(() => view.requestMeasure())
```

**5. Do not let a collapsible above the widget crush it.** Two open panels above a
`flex-1` list took its viewport to 25px. Collapse panels after their action
completes, or give the list a floor.

## Why it matters
An editor with no definite ancestor height grew to **5009px**, the full document
height, of which only the top 364px held lines and the remaining 4644px was a
blank virtualization gap. Adding `h-[288px]` on the wrapper and `h-full` on the
library wrapper brought it to 286px. Later, replacing `calc(100vh-7rem)` with the
structural chain let the same panel fill the window exactly, with the composer at
888px of a 900px viewport and no page scrolling.

## Don't over-correct
Do not add `overflow: auto` to every ancestor to force the issue: that creates
nested scrollbars and hides the real problem. And do not put a `min-h` on a widget
inside a fixed-height column without checking the total, or the column overflows
and clips whatever sits below it.
