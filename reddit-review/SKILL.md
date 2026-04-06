---
name: reddit-review
description: Fetches one or more Reddit posts (by URL, multiple URLs, or post number/title from browse tables in chat) and returns output in the requested format (TLDR, article, blog, email, script, STAR + R-I-S-E, bullets, poll-style, reuse/reference) as a finished, standalone artifact by default; add citations or links when the user asks. Supports "grouped" (thematic sections) and "filtered" (popularity threshold, mainly bullets). Use when the user says "reddit review", "reddit review star", "star summarize", "TLDR this thread", or similar with a URL or browse-context post reference.
---

# Reddit Review

Fetch one or more Reddit threads and return output in the requested format. Uses `.cursor/skills/reddit-get-json/scripts/run` with `--normalize`. Run from repo root.

**Reddit cache hub:** Same as [reddit-browse](../reddit-browse/SKILL.md#reddit-cache-hub). Before `append-visited`, ensure `.reddit` exists and `.reddit/cache.json` exists (write the default JSON from the browse skill if missing). Review uses `visited_dir` only (`append-visited` creates it as needed); browse session files under `cache_dir` stay out of this flow.

---

## Workflow

### Step 1: Resolve thread URL(s)

Resolve one or more post URLs before fetching.

| User says | URL source |
|-----------|------------|
| `…` with one or more `https://…reddit.com/…/comments/…` links | Use those URLs as given (order preserved). |
| `reddit review 5 …` / `TLDR post 5 …` | Post **#5** from the **most recent** browse table in chat. |
| `… 5 from AI_Agents …` | Post **#5** from the r/AI_Agents table in chat. |
| `… "Partial post title …" …` | Match **title** (partial) against posts in browse tables in chat. |
| Same patterns with **multiple numbers** (e.g. `review 2, 4, 7`) or **multiple pasted URLs** | Resolve each; fetch all. |
| `reddit review grouped` (no numbers/URLs, after a browse table) | **All posts** from the most recent browse results in chat. |

**If nothing resolves:** No URLs and no matching browse context → ask for at least one Reddit post URL or run browse first.

### Step 2: Format

From the user's wording, choose a **base format** and any **modifiers**. If unspecified, default to **TLDR**.

**Base formats**

| User says (examples) | Format |
|----------------------|--------|
| TLDR this thread: … | TLDR |
| One paragraph: what's the point and what did commenters add? … | TLDR (emphasize OP + comments) |
| Bullet list only—every distinct answer as one line, merge duplicates. … | Bullets |
| Poll-style: bullets with rough popularity from votes/repeats. … | Bullets (with popularity) |
| Reuse / reference summary: keep the OP's section structure, short paragraph per section, lists stay lists. … | Reuse / reference |
| Article / as an article / write-up: … | Article |
| Blog / blog post style: … | Blog |
| Email / send this as an email: … | Email |
| Script / video script / voiceover: … | Script |
| `reddit review star …` / `review star …` / `star summarize …` | STAR + R-I-S-E |
| Fresh TLDR: … | TLDR (each run hits Reddit live; no disk cache to bypass) |

**Modifiers** (combine with any base format)

| Modifier | Trigger phrases | Effect |
|----------|----------------|--------|
| **Grouped** | "grouped", "group by category", "by topic" | Infer categories from the posts and organize output under `## category` headings (thematic sections within one unified piece). See [Grouped output](#grouped-output). |
| **Filtered** | "min upvotes 5", "top 10 by popularity", "popularity > N" | Keep only items meeting the threshold. Primarily useful with bullets. See [Optional: filter](#optional-filter). |

### Step 3: Fetch

Run from repo root with **one URL or many** (same command, multiple arguments):

```bash
.cursor/skills/reddit-get-json/scripts/run --normalize "URL1" ["URL2" ...]
```

Parse the JSON: normalized array with `type` `post` or `comment`, `body`, `title`, `permalink`, `subreddit`, `ups`, `score`, etc. Multiple URLs produce **one combined** normalized list; use each `type: post` row (and its comments via `parent_id` / thread structure) to separate threads when writing the review.

### Step 4: Output by format

**Standalone artifact (default)**

- Deliver a **finished piece** in the chosen format: ideas, story, and takeaways read as if written directly for that medium—blog as a blog post, article as an article—not as a recap of having read threads or a list of what people posted.
- **Fill the format:** Match the natural voice, pacing, and reader address the format implies (hook, through-line, optional soft headings by **topic**, not by source thread).
- **Input vs output:** Treat fetched posts and comments as raw material; the chat reply is the **published artifact**.
- **Citations when asked:** When the user wants sources, links, or attribution, add thread links, titles, or subreddit callouts. Default delivery is the piece on its own—no source footer and no opening that frames the work as a roundup of posts.

**Multiple threads (default)**

- **One unified result:** More than one URL or post number → **one** deliverable in the chosen format (one narrative, one email, one bullet list, one STAR analysis, etc.), with themes merged across threads.
- **Single flow:** Use `##` per **thread** only when the user explicitly asks (e.g. "separate section per thread", "TLDR each one"); otherwise keep one voice and optional `##` by **topic**.
- **Grouped** applies topical `##` headings across the combined material (see [Grouped output](#grouped-output)).

### Log visited posts

After a **successful** review (output delivered, fetch succeeded), append to the per-sub visited file so future browses exclude these threads. For each reviewed post URL, parse subreddit and post id (e.g. `https://www.reddit.com/r/SubName/comments/1r4sobm/title/` → sub `subname`, id `1r4sobm`). From workspace root run:

`.cursor/skills/reddit-browse/scripts/cache.sh .reddit/cache.json append-visited <lowercase_sub> <post_id>`

Once per thread is enough (omit if bootstrap failed or config path is unknown).

**Grouped output**

When the **grouped** modifier is active, organize the unified piece by **inferred categories** (themes), not by thread. Same [Standalone artifact](#step-4-output-by-format) default: each category reads like part of one finished work.

1. Read all posts (and comments as the base format needs).
2. Infer categories from the substance (e.g. "Prompting techniques", "Workflows", "Plan mode behavior", "MCP / tooling", "Testing & QA"). Use a sensible "Other" for stragglers.
3. Under each `## category` heading, synthesize content that belongs there; if something fits several categories, put it under the best fit.
4. Within each category, apply the base format (e.g. flowing prose, bullets, short sections) in standalone voice; add thread titles or links only when the user asked for citations.

Example structure with TLDR base (standalone prose under each theme):

```
## Prompting techniques
[One short paragraph that states ideas in this theme directly, as finished prose.]

## Workflows
[One short paragraph for this theme.]
```

Example structure with bullets base (when citations requested, optional trailing link):

```
## Prompting techniques
- distilled idea (↑12, 2×)
- distilled idea (↑8)

## Workflows
- distilled idea (↑15)
```

**TLDR**

- One short paragraph (2–4 sentences) with the situation, stakes, and what the discussion converges on; flowing prose, no bullet list.
- **Several threads:** one flowing TLDR (or two short paragraphs if needed) merged across threads—see **Multiple threads** above.

**Article**

- Neutral, readable long-form piece: `##` sections for context, claims, merged comment themes, takeaways or open questions.
- Build each section from **merged themes** across OP and comments; brief quotes only where they sharpen a point.
- A reader should get a coherent standalone story; see **Standalone artifact** above.
- **Several threads:** one article woven by theme; per-thread mini-articles only when the user asks for that layout.

**Blog**

- Approachable, conversational tone; address the reader as "you" where it fits.
- Looser than article: optional soft `##` by **topic**, strong paragraph flow, easy to scan.
- Write as **your** post: parenting hacks, travel anxiety, gear joy—whatever the substance is—without narrating Reddit as the setting unless the user asked for citations.
- **Several threads:** one post, one voice, merged themes; multiple URLs serve a single read.

**Email**

- Start with a **Subject:** line (derive from substance unless the user supplied one). **Several threads:** one subject, one body that merges everything the reader needs.
- Body: short paragraphs, scannable; optional greeting or sign-off only when they add warmth or clarity.
- Same standalone bar as other formats: sendable as a real email about the **topics**, not about "threads I saw."
- Length fits a normal paste into an email unless the user asks for longer or shorter.

**Script (e.g. video)**

- Built to **read aloud**: host voice, short sentences, clear rhythm, breathing room between beats.
- `##` sections as speaker landmarks (hook, context, tension, counterweight, takeaway, outro). Optional bracketed stage notes when they help (e.g. `[B-roll: stroller at gate]`).
- One **through-line** for the viewer: themes synthesized from OP and comments; paraphrase by default, verbatim only when it hits harder spoken.
- Length matches the user’s hint (e.g. "60 seconds", "8 minutes"); default roughly a few minutes spoken.

**STAR + R-I-S-E**

- Read post(s) and relevant comments, then extract **structure**: causality, decisions, impact. Analytical tone; concise over ornate.
- Ground every claim in the thread; name uncertainty where the record is thin. Reserve editorial opinion for explicit user requests.
- **Several threads:** one merged **STAR** + **R-I-S-E** for the batch (cross-thread patterns, shared context, combined lessons); repeat per thread only when the user asks.

**STAR — structural**

| Letter | Focus |
|--------|--------|
| **S — Situation** | Context: environment, pressures/constraints/trends, why now. |
| **T — Task** | Core issue: problem solved, decision made, objective pursued. |
| **A — Action** | What was done: strategies, decisions, mechanisms. |
| **R — Result** | Immediate outcomes: what changed, metrics, consequences. |

**R-I-S-E — depth**

| Letter | Focus |
|--------|--------|
| **R — Reflection** | Lessons: what worked, challenged assumptions, insights. |
| **I — Impact** | Broader implications: industry, org, culture/behavior. |
| **S — Scalability** | Transferability: repeatable vs one-off, systematizable. |
| **E — Evolution** | Forward view: second-order effects, strategic shifts, what's next. |

**STAR + R-I-S-E output shape**

```markdown
## STAR Analysis

**Situation:**  
[Concise structural context]

**Task:**  
[Core problem or objective]

**Action:**  
[Key decisions and execution steps]

**Result:**  
[Direct measurable or observable outcomes]

---

## R-I-S-E Analysis

**Reflection:**  
[Key lessons or insights]

**Impact:**  
[Broader implications]

**Scalability:**  
[Transferable model or limitations]

**Evolution:**  
[Forward-looking consequences]
```

**Reuse / reference**

- Mirror the OP’s structure: infer section headings from the original (e.g. Problem, What fixes it, Investment, Before/After).
- One short paragraph per section; keep explicit lists (e.g. "stopped suggesting X" / "started suggesting Y") as bullets under the right heading.
- Optimized for docs and "how I do X" reference: stay inside the author’s framing; layer separate critique only if the user asks.

**Bullets**

- A flat list of short phrases: one distinct idea or answer per bullet, no numbering unless the user asks.
- **Several threads:** one combined list; merge duplicates across threads the same way as within a thread.
- Start at the first bullet—no preamble paragraph unless the user asks for a one-line intro.
- Ideal for poll-style threads (e.g. must-have products): each bullet is a distilled recommendation or answer.
- **Merge similar items:** Combine bullets that express the same or closely related idea into one bullet when one phrase still carries both (e.g. "Nuna stroller" + "Nuna RX" → "Nuna stroller (e.g. RX)"). Leave separate bullets when products or concepts stay genuinely distinct.
- **Popularity:** Assign a popularity score per bullet from the parsed JSON: use comment upvotes (score/ups) and how often the item is mentioned (repetition). Show it inline, e.g. `(↑12, 3×)` for upvotes and mention count, or a short label like `(popular)` when high. Keep the format consistent within one summary.
- Dedupe exact or near-duplicates (e.g. "Nuna stroller" and "nuna stroller" → one bullet).

**Optional: filter**

- Interpret expressions like `popularity > 5`, `popularity >= 10`, or `min upvotes 5`: include only bullets whose popularity score meets the threshold (using the same upvote + repetition data used for the popularity display). For "top 10 by popularity", take the ten highest by that score.
- If no operator is given (e.g. "filter popularity"), use a sensible default (e.g. top by popularity or popularity > 0).
- Other filters (e.g. by mention count, by category) can be supported if the user phrase is clear; otherwise default to popularity.

---

## Examples

- `TLDR post 5` (after a browse table in chat)
- `Article for 2 and 4 from python` (post numbers from the r/python table)
- `reddit review "claude code agents" as blog` (title match in a prior table)
- `TLDR this thread: https://www.reddit.com/r/.../comments/.../`
- `Email format: https://...` and `https://...` (two URLs in one request)
- `One paragraph: what's the point and what did commenters add? https://...`
- `Bullet list only—every distinct answer as one line, merge duplicates. https://...`
- `Poll-style: bullets with rough popularity from votes/repeats. https://...`
- `Bullets only, min upvotes 5 https://...`
- `Reuse / reference summary: keep the OP's section structure, short paragraph per section, lists stay lists. https://...`
- `Article: https://...` / `As an article: https://...`
- `Blog post style: https://...`
- `Email this thread to my team: https://...`
- `Video script: https://...` / `Script for a YouTube video: https://...`
- `reddit review star 5` / `review star https://www.reddit.com/r/.../comments/.../` / `star summarize "partial title"` (after browse)
- `reddit review grouped` (after a browse table — all posts, grouped by inferred category, default TLDR per post)
- `reddit review grouped bullets` (all posts as one-liner bullets, organized by category)
- `reddit review grouped article` (synthesized article with category-based sections)
- `Fresh fetch, then TLDR: https://...` (same command; fetches live each time)
