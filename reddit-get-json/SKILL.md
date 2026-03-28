---
name: reddit-get-json
description: Fetches raw Reddit JSON for any Reddit page URL via a Docker container. Use when the user says "reddit:fetch", wants raw Reddit JSON, needs to fetch a subreddit listing, post, or search result as JSON, or asks to get Reddit data without normalization or summarization.
---

# Reddit Get JSON

Fetch raw JSON from Reddit for one or more URLs. Runs inside Docker — the wrapper script builds the image automatically on first use.

## Instructions

Run from repo root:

```bash
.cursor/skills/reddit-get-json/scripts/run "REDDIT_URL"
```

Multiple URLs:

```bash
.cursor/skills/reddit-get-json/scripts/run "URL1" "URL2"
```

### Output

- Single URL: one JSON object on stdout.
- Multiple URLs: a JSON array on stdout.
- Failures print to stderr. Exit code 1 if every URL fails.
- Subreddit searches automatically include `restrict_sr=1`.

## Examples

```bash
.cursor/skills/reddit-get-json/scripts/run "https://www.reddit.com/r/python/hot"
```

```bash
.cursor/skills/reddit-get-json/scripts/run "https://www.reddit.com/r/python/search?q=flask"
```
