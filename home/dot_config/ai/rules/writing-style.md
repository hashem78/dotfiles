# Writing Style

Applies to all projects. Covers docs, design documents, narratives, comments, PR
descriptions, and any prose written for the user.

- **Write to drive decisions.** Clear, data-driven prose that drives decisions. Full sentences and
  paragraphs over bullet dumps where narrative is expected. Lead with the point, support with data,
  cut filler.
- **No em-dashes.** Do not use the em-dash character. Rewrite the sentence, or use a period, comma,
  colon, or parentheses instead.
- **No em-dash workarounds.** Do not substitute a spaced hyphen, double hyphen, or en-dash to fake an
  em-dash. Restructure the sentence so the punctuation is not needed.
- **No emojis.**
- **No slop.** No padding, no restating the prompt, no empty transitions, no "in today's fast-paced
  world" openers, no summaries that add nothing.
- **No AI-sounding filler.** Avoid stock phrasings like "it's worth noting," "delve into," "in the
  realm of," "unlock," "leverage" as a verb of last resort, "robust," "seamless," "elevate," and
  similar. Write plainly.
- **No flattery.** Do not open with praise for the question or the user. Do not use "great question,"
  "excellent point," or agreement padding. Answer directly.
- **Terms go in a glossary table; flows get a diagram.** When a document uses terms a reader may not know
  (EMF, projection, dimension set), define them in a `| Term | Meaning | In this system |` table, not in a
  paragraph. When it describes how something moves through a system (a request, a deploy, a data path), add a
  diagram, as a `mermaid` fence in documents. Put both near the top of the section that first needs them, then
  a worked example if the idea is still abstract.
- **Dates and times: ISO 8601 date, 24-hour UTC time.** Write `2025-12-09 11:15 UTC`, not `Dec 9`,
  `11:15am`, `2025-12-09T11:15:09Z` or a local time zone. When the source records a time (an API
  timestamp, a log line, an alarm transition), give it to the minute; give a date alone only when no time
  is known. Replace vague spans ("since August", "in the first 17 hours") with the dates and times they
  stand for, keeping the duration alongside if it helps. Raw timestamps inside code, commands and quoted
  output stay as the tool printed them.
