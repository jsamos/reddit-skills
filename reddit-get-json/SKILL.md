---
name: reddit-get-json
description: Fetches raw Reddit JSON for any Reddit page URL via a Docker container. Supports optional flatten and normalize steps. Use when the user says "reddit:fetch", wants raw Reddit JSON, needs to fetch a subreddit listing, post, or search result as JSON, or asks to get Reddit data without summarization.
---

# Reddit Get JSON

Fetch JSON from Reddit for one or more URLs. Runs inside Docker — the wrapper script builds the image automatically on first use.

## Instructions

Run from repo root:

```bash
.cursor/skills/reddit-get-json/scripts/run [OPTIONS] "REDDIT_URL" ["URL2" ...]
```

### Options

| Flag | Effect |
|------|--------|
| *(none)* | Raw Reddit JSON |
| `--flatten` | Flatten nested children/replies into a flat array |
| `--normalize` | Clean schema with `source_id`, `type` (post/comment), `body`, `created`, etc. Implies `--flatten` |
| `--attrib "key:val ..."` | Add extra key:value pairs to each object. Requires `--flatten` or `--normalize` |
| `--filter KEY:OP:VALUE` | Keep normalized objects matching the condition (repeatable; AND). **Requires `--normalize`.** Ops: `gt`, `lt`, `gte`, `lte`, `eq`, `ne`, `includes` |
| `--case-sensitive` | Text ops for `--filter` match case-sensitively (default: case-insensitive) |

### Output

- Single URL: one JSON object (or array if flattened/normalized) on stdout.
- Multiple URLs: combined output on stdout.
- Failures print to stderr. Exit code 1 if every URL fails.
- Subreddit searches automatically include `restrict_sr=1`.

## Examples

```bash
.cursor/skills/reddit-get-json/scripts/run "https://www.reddit.com/r/python/hot"
```

```bash
.cursor/skills/reddit-get-json/scripts/run --flatten "https://www.reddit.com/r/python/hot"
```

```bash
.cursor/skills/reddit-get-json/scripts/run --normalize "https://www.reddit.com/r/python/hot"
```

```bash
.cursor/skills/reddit-get-json/scripts/run --normalize --attrib "source:hot" "https://www.reddit.com/r/python/hot"
```

```bash
.cursor/skills/reddit-get-json/scripts/run --normalize --filter 'type:eq:post' "https://www.reddit.com/r/python/hot"
```
