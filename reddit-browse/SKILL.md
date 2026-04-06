---
name: reddit-browse
description: Browses Reddit subreddits and searches, lists posts as a table. Subreddit listings use `.cursor/skills/reddit-browse/scripts/fetch_sub_listings` (not hand-rolled shell loops). Use when the user says "browse sub", "browse search", or "smart browse sub" (apply sub-specific include/exclude rules from smart-browse-rules at repo root) with a subreddit, a group name (see smart-browse-rules/groups.json), or query. Supports natural-language filters (e.g. "remove posts that…", "only posts where…") using LLM analysis of title and body. Say "more" or "more N" to paginate. Say "pick 1" or "pick 3" to add to picked list. Say "select 1, 3, 5" to get posts printed immediately.
---

# Reddit Browse

Browse subreddits or search Reddit. Fetch posts and list them as a table in chat. Results are paginated (default 25 per page).

## Reddit cache hub

At **workspace root** (directory that contains `.reddit/`), maintain `.reddit/cache.json`.

**Schema (v1):**

- `cache_dir` – Directory for browse session files (`browse_results_<ctx>.json`, `browse_state_<ctx>.json`, `browse_picked_<ctx>.json`) and other large blobs (e.g. `deep_research_picked_<output_dir>.json`). Default string: `.reddit/cache`. Relative values resolve against workspace root (parent of `.reddit/`).

- `visited_dir` – Directory for **per-subreddit visited logs**: one file per sub, `<lowercase_sub>.json`, each a JSON array of `{"id": "<reddit_post_id>", "logged_at": "<ISO8601 UTC>"}`. Default string: `.reddit/visited`. Relative values resolve against workspace root the same way as `cache_dir`.

**Bootstrap** (minimal — start of browse or once per workspace): `mkdir -p .reddit`. If `.reddit/cache.json` is missing, write:

```json
{"cache_dir": ".reddit/cache", "visited_dir": ".reddit/visited"}
```

Read `cache_dir` and `visited_dir` with `jq`, resolve to absolute **`CACHE_DATA_DIR`** and **`VISITED_DATA_DIR`** (if a path is not absolute, prepend `WORKSPACE` = parent of `.reddit`).

**Do not** `mkdir -p "$CACHE_DATA_DIR"` during bootstrap. Create it only immediately before the first write to a path under `cache_dir` in that run (semantic-filter results write, browse cache write, pick list append, or deep-research picked JSON). **`visited_dir`** is created by `cache.sh append-visited` when needed; if it does not exist yet, treat visited files as absent (no IDs to exclude).

**reddit-review** and other flows that only fetch threads and log visited posts must not create `cache_dir` — they do not write browse session files.

**Maintenance script** (requires `jq`): `.cursor/skills/reddit-browse/scripts/cache.sh <path-to-cache.json> <subcommand> …` (first argument is always the path to `cache.json`).

- `clean-processed [SUBREDDIT]` – Prune entries older than three days in `visited_dir`: all `*.json` files, or only `<sub>.json` if `SUBREDDIT` is given.

- `clear` – Empty `CACHE_DATA_DIR` (except `.gitkeep`). Does not remove `visited_dir`.

- `purge <path>` – Remove a path relative to `CACHE_DATA_DIR` (no `..`).

- `append-visited <SUB> <POST_ID> [ISO8601]` – Append one `{id, logged_at}` to `visited_dir/<lowercase_sub>.json` (creates directory and file as needed).

From repo root, `./cache.sh` delegates to the script above with `.reddit/cache.json` as the first argument.

---

## Two layers of work

Everything in this skill falls into one of two layers. Use the right layer for each job.

**Plumbing** handles fetching, deduplication, processed-post exclusion, sorting, and writing cache files. Plumbing uses shell scripts, `jq`, and Docker commands. It operates on structural fields (`source_id`, `permalink`, `num_comments`). These operations are mechanical — the same input always produces the same output — so automation is the right tool.

**Judgment** decides whether a post belongs in the results based on its **meaning**. This includes user-specified filters ("remove posts that…") and smart-browse Include/Exclude rules. Judgment is performed by reading each post's `title` and `body` and reasoning about whether it fits the criteria, because semantic criteria (e.g. "posts about agentic workflows," "exclude pricing rants") require understanding meaning that keyword or regex matching cannot reliably capture. Use a subagent when the volume of posts makes inline reasoning slow or context-heavy (see [Semantic filtering](#semantic-filtering)).

---

## Tools

**Subreddit listings** — use `fetch_sub_listings` (bash script, run from any cwd) because it handles multi-sub fetching, dedup, and sort in one invocation, and because zsh (the default shell) does not word-split unquoted variables the way bash does, which breaks hand-rolled fetch loops:

```
.cursor/skills/reddit-browse/scripts/fetch_sub_listings [--sort SORT]... SUB [SUB ...]
```

Pass each subreddit as a **separate argument**. For non-default sorts, use repeated `--sort` flags. Defaults to hot, new, best, top, rising. Output is a JSON array on stdout: posts only, filtered to the requested subreddits (case-insensitive), deduped by `permalink` (keeps max `num_comments`), sorted by `num_comments` descending.

**Search / ad-hoc URL** — use `run --normalize`:

```
.cursor/skills/reddit-get-json/scripts/run --normalize "<URL>"
```

- Subreddit search: `https://www.reddit.com/r/<SUB>/search?q=<url-encoded-query>&restrict_sr=1`
- Global search: `https://www.reddit.com/search?q=<url-encoded-query>`

After search merges, deduplicate by URL, sort by `num_comments` descending.

**Processed-post exclusion** — use Docker filter on `source_id`:

```
docker run --rm -i redred-fetch filter --filter source_id:ne:<id1> --filter source_id:ne:<id2> ...
```

Pipe a JSON array of post objects on stdin. Only run this when there is at least one `--filter` argument, because the command errors with zero filters.

---

## Context files

Generate a context ID at the start of each new browse: `ctx_` + 8 random alphanumeric chars (e.g. `ctx_a7f2k9m1`). Store it in the footer for recovery on `more`, `pick`, and `select`. Paths below are under **`CACHE_DATA_DIR`** from `.reddit/cache.json` (see [Reddit cache hub](#reddit-cache-hub)).

| File | Contents |
|------|----------|
| `browse_results_<ctx>.json` | Full filtered/deduped results array |
| `browse_state_<ctx>.json` | Pagination state |
| `browse_picked_<ctx>.json` | Accumulated picked posts (title, URL) |

---

## Workflow

### 1. Resolve subreddits

Read `smart-browse-rules/groups.json` at repo root. For each token in the command, if it is a key in the file (case-insensitive), expand it to that group's list. Other tokens are single subreddit names. The resolved list is the union.

Examples:
- `browse sub AI_Agents` — single sub
- `browse sub parenting` — expands group → beyondthebump, newparents, daddit
- `browse sub AI_Agents python` — two subs
- `browse sub AI_Agents python hot new` — two subs, only hot and new sorts
- `browse sub AI_Agents n 50` — show first 50
- `smart browse sub cursor` — fetch r/cursor, then apply smart-browse rules
- `smart browse sub agentic` — expand group → claudecode, cursor, claudeai; fetch and filter per sub
- `browse search AI_Agents memory` — search r/AI_Agents for "memory"
- `browse search jobs` — search all of Reddit for "jobs"
- `browse sub newparents and remove any post that explicitly mentions babies older than 12 weeks` — fetch then semantic filter

### 2. Fetch

Run `fetch_sub_listings` with the resolved subreddit list (separate args, optional `--sort` flags). For search, build the URL and use `run --normalize`. The result is a merged JSON array of post objects with `source_id`, `title`, `body`, `permalink`, `subreddit`, `num_comments`, and optional fields.

### 3. Exclude processed posts

1. Ensure [bootstrap](#reddit-cache-hub) for `.reddit/cache.json` (minimal bootstrap only — do not create `cache_dir` until a write below).
2. Run `.cursor/skills/reddit-browse/scripts/cache.sh .reddit/cache.json clean-processed` (from workspace root, or pass an absolute path to `cache.json`) to prune visited files older than three days.
3. Load IDs to exclude from **`VISITED_DATA_DIR`**:
   - **Subreddit browse (`fetch_sub_listings` with one or more subs):** For each resolved sub (lowercase), read `$VISITED_DATA_DIR/<sub>.json` if it exists; collect `id` values with `jq -r '.[]?.id'` (empty if file missing). For **multiple subs with different sets**, run `fetch_sub_listings` per sub, apply Docker filter with that sub's IDs only, then merge with `jq -s 'add'` and re-dedupe/sort by `num_comments`.
   - **Global search** (no single sub): Union every `id` from every `*.json` in `VISITED_DATA_DIR` (e.g. loop files with `jq -r '.[]?.id'`), dedupe, then filter the merged search results once.
4. If there is at least one ID to exclude, pipe the JSON array through the Docker filter (one `--filter source_id:ne:<id>` per ID). Do not run the filter with zero filters. If there are no IDs, skip filtering.

### 4. Semantic filtering

This step applies when the user gave a natural-language filter **or** when this is a smart browse (rules from `smart-browse-rules/`). The approach is the same in both cases: **read each post's `title` and `body`, reason about whether it fits the criteria, and build a keep list.** This is a judgment task — criteria like "posts about agentic workflows" or "remove pricing rants" depend on understanding what a post is about, which varies in phrasing, tone, and context across posts. Reasoning handles that naturally; keyword matching does not.

**How filtering works:**

1. Obtain the criteria. For inline filters, the criterion is the user's phrase (e.g. "remove posts about pricing"). For smart browse, the criteria are the loaded Include/Exclude rules (see [Smart browse rules](#smart-browse-rules)).
2. For each post, read its `title` and `body` and decide whether it passes. Interpret the criteria as a human reader would — the same concept can appear in many phrasings. For exclusions, keep posts that do **not** match. For inclusions, keep posts that **do** match.
3. `mkdir -p "$CACHE_DATA_DIR"`. Build the filtered list and overwrite `$CACHE_DATA_DIR/browse_results_<ctx>.json`. Optionally store `"total_before_filter": N` in state.

**Using a subagent for filtering:**

Prefer launching a subagent when there are many posts (roughly 30+), because filtering large sets inline consumes main-thread context and slows the response. The subagent receives **only**:
- The criteria text (user phrase or concatenated rules)
- The list of posts: `title`, `body`, `permalink` (or `source_id`), `subreddit`

The subagent's only job is to return the list of posts to **keep** (as permalinks or source_ids). The main agent then uses that list to build the filtered results file. This keeps the main thread focused on plumbing and output while the subagent handles judgment in a clean, dedicated context.

For very large sets or multiple subs with different rule files, use parallel subagents (one per sub or per batch) to keep latency low.

**When there is no filter:** skip this step entirely and proceed to output.

### 5. Write cache and output

1. `mkdir -p "$CACHE_DATA_DIR"`. Write `$CACHE_DATA_DIR/browse_results_<ctx>.json` (the final filtered/deduped list).
2. Write `$CACHE_DATA_DIR/browse_state_<ctx>.json`:
   ```json
   {"source": "<label>", "total": N, "offset": <page_size>, "ctx": "<ctx>"}
   ```
   If a filter was applied, include `"filter": "<short description>"`.
3. Output the table (first `page_size` rows, default 25). Format:

**r/AI_Agents**

| # | title | comments | link |
|---|-------|----------|------|
| 1 | Post title | 42 | [link](https://www.reddit.com/r/AI_Agents/comments/abc123/example/) |
| 2 | Another post | 1 comment | [link](https://www.reddit.com/r/python/comments/def456/other/) |

- **Link column:** Markdown **`[link](FULL_URL)`** only. Anchor text is always the word **`link`** (lowercase), never the URL. `FULL_URL` is `https://www.reddit.com` plus `permalink` (leading slash on `permalink` is fine—normalize to a single slash if needed).
- Use "1 comment" when count is 1
- Row numbers start at 1

4. Footer: `[ctx_a7f2k9m1] Showing 1–X of Y. Say "more" for next 25, or "more 10" for next 10. Say "pick 1" or "pick 3" to add to picked list.`
   - With filter: `Filtered: <criterion>. Showing 1–X of Y. …`
   - With processed exclusions: optionally add "N posts hidden (already discussed or researched)."

---

## Pagination (more)

If the user says `more` or `more N`:

1. Resolve context ID: (a) "more from X" → find `$CACHE_DATA_DIR/browse_state_*.json` whose `source` matches X; (b) otherwise extract from footer `[ctx_...]`.
2. Read `$CACHE_DATA_DIR/browse_results_<ctx>.json` and `$CACHE_DATA_DIR/browse_state_<ctx>.json`. If missing, respond there is no prior browse.
3. Parse `offset` and `total`. Default limit 25; use N from `more N` if given.
4. If `offset >= total`: "No more results."
5. Otherwise: slice from `offset` for `limit` items. Output table with row numbers starting at `offset + 1` (same format as initial browse, including **`[link](FULL_URL)`** with anchor text **`link`**). Update state: `offset += actual_shown`.
6. Footer with updated range.

---

## Smart browse rules

When the user says `smart browse sub …`, load rules before the semantic filtering step.

### Loading rules

For each resolved sub:

1. Read `smart-browse-rules/<sub>.md` (lowercase filename). If no file exists for any resolved sub, respond that there are no rules for that sub and stop. If at least one exists, continue.
2. Check the first non-empty, non-title line for `Import: <name>` or `Import: <name1>, <name2>`. For each imported name, read `smart-browse-rules/<name>.md`. If missing, respond "rule set X not found" and stop.
3. Build effective rules: concatenate imported rule-set content (in order), then the sub file's own content. Sub-specific rules come last.

Only sub files (keyed by subreddit name) can import. Rule-set files contain only Include/Exclude sections and are reusable across subs.

### Applying rules

Use the [Semantic filtering](#semantic-filtering) step. The criteria are the effective rules for each post's subreddit. For multiple subs with different rules, match `post.subreddit` to the correct rule set (case-insensitive, because Reddit capitalizes subreddit names inconsistently across API responses).

State should include `"filter": "smart-browse rules for r/<sub>..."`.

---

## Pick

Adds posts to `$CACHE_DATA_DIR/browse_picked_<ctx>.json` for later processing (e.g. reddit review, deep research).

| User says | Action |
|-----------|--------|
| `pick 1` | Add post #1 to picked list |
| `pick 2, 4` | Add posts #2 and #4 |
| `pick Post about memory` | Add all posts whose title contains phrase (case-insensitive) |
| `pick 2 from AI_Agents` | Add post #2 from r/AI_Agents table |
| `picked` / `show picked` | Display current picked list |
| `clear picked` / `discard picked` | Empty the picked list |

Resolve context from footer or "from X". Map row numbers via `$CACHE_DATA_DIR/browse_results_<ctx>.json` and state. `mkdir -p "$CACHE_DATA_DIR"` before creating or appending `browse_picked_<ctx>.json`. File format: `[{"title": "...", "url": "..."}, ...]`. Deduplicate by URL before appending. Confirm: "Added N post(s). Picked list: X total."

---

## Select

Prints posts directly in chat. Does not modify the picked list.

| User says | Action |
|-----------|--------|
| `select 1, 3, 5` | Print posts #1, #3, #5 from most recent table |
| `select 1, 3, 5 from AI_Agents` | Print from r/AI_Agents table |
| `select 1, 3, 5 from AI_Agents+python` | Print from combined table |
| `from AI_Agents: 1, 3, 5 and from python: 2, 4` | Print from multiple tables |

Output: list of (title, URL) pairs in chat.
