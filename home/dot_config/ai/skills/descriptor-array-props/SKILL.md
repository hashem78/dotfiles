---
name: descriptor-array-props
description: Use when about to add extraX / secondX / thirdX props to a component that are variants of a prop it already has (a second dropdown, another button, one more field). Model the repeated thing as a typed descriptor array instead.
---

# Descriptor-array over enumerated props

## When this triggers
You're extending a component that renders one configurable thing (a select, a
tab, an action button) to render a second one, and you reach for `extraSelect`,
`secondValue`, `onExtraChange`… A third will mean `thirdSelect*`. Stop.

## The rule
Take an **array of typed descriptors**. The original single instance becomes
`items[0]`. Adding another instance is one array entry — not another prop trio,
not another optional-prop cluster the component has to null-check.

```ts
// props: one array, not extraX/secondX/thirdX
interface HeaderProps {
  readonly selectors: readonly SelectControl[]
}
```

## Keep call-site type safety with a define* helper
The array is heterogeneous (each descriptor may have a different value type), so
it erases to a common type. Recover per-descriptor checking at the call site
with a generic identity helper that ties `value`/`options`/`onChange` together,
then erases:

```ts
interface SelectControl<V extends string = string> {
  readonly label: string
  readonly value: V
  readonly options: readonly { label: string; value: V }[]
  readonly onChange: (value: V) => void
}

// Type-checks value/options/onChange as one V at the call site, erases for the array.
export function defineSelector<V extends string>(c: SelectControl<V>): SelectControl {
  return c as unknown as SelectControl
}
```

```tsx
<Header selectors={[
  defineSelector({ label: 'Stage',     value: stage,     options: STAGES,     onChange: setStage }),
  defineSelector({ label: 'Transport', value: transport, options: TRANSPORTS, onChange: setTransport }),
]} />
```

The `as unknown as` erasure is sound because the component only ever emits a
value it was given options for.

## Housekeeping
- Put the descriptor interface + `define*` helper in their **own module**, not
  the component file — a component file that also exports a function trips
  `react-refresh/only-export-components` under `--max-warnings 0`.
- Existing single-instance callers pass a one-element array; no special case.
