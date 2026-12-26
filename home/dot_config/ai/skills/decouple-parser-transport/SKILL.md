---
name: decouple-parser-transport
description: Use when a data/stream parser is typed to a transport wrapper (Response, an AWS SDK response object, an axios result) and a second source needs the same parsing. Type the parser to the primitive it actually consumes.
---

# Decouple a parser from its transport wrapper

## When this triggers
A parsing function's signature names a transport-specific wrapper — `Response`,
`SdkStream`, an axios/framework response — but the body only ever touches a
small primitive inside it (`response.body`, `.data`, bytes). Now a second source
(a different SDK, `fetch().body`, a test fixture) needs identical parsing and you
can't reach it without faking a `Response`.

## The rule
Type the parser to the **narrowest primitive it actually reads** — usually
`ReadableStream<Uint8Array>`, `AsyncIterable<T>`, `Uint8Array`, or a string.
Keep a thin wrapper for the common caller that unwraps and delegates.

```ts
// Core: transport-agnostic, consumes the primitive directly.
export async function* parseSSEStream(
  stream: ReadableStream<Uint8Array>,
  signal: AbortSignal,
): AsyncIterable<Event> { /* read/decode/yield */ }

// Thin wrapper for the fetch-based callers — unchanged behavior.
async function* parseEventStream(response: Response, signal: AbortSignal) {
  if (!response.body) return
  yield* parseSSEStream(response.body, signal)
}
```

Now a new transport feeds the core with zero duplication:

```ts
const stream = sdkResponse.transformToWebStream() // AWS SDK -> ReadableStream
yield* parseSSEStream(stream, signal)
```

## Why
The parsing logic (framing, buffering partial chunks, schema-validating each
frame) is the valuable, transport-independent part. Coupling it to one wrapper
forces copy-paste for every new source and blocks unit-testing with a plain
in-memory stream. This refactor is behavior-preserving — verify with
`tsc --noEmit` + the existing tests before and after.
