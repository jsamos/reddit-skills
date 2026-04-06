#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 <path-to-.reddit/cache.json> clear" >&2
  echo "       $0 <path-to-.reddit/cache.json> purge <path-relative-to-cache_dir>" >&2
  echo "       $0 <path-to-.reddit/cache.json> clean-processed [SUBREDDIT]" >&2
  echo "       $0 <path-to-.reddit/cache.json> append-visited <SUBREDDIT> <POST_ID> [ISO8601_UTC]" >&2
  echo "  clear            Remove all contents of cache_dir except .gitkeep" >&2
  echo "  purge <path>     Remove file or dir under cache_dir (relative, no ..)" >&2
  echo "  clean-processed  Prune visited files in visited_dir (3-day cutoff)" >&2
  echo "  append-visited   Append to visited_dir/<sub>.json" >&2
  exit 1
}

if [[ $# -lt 2 ]]; then
  usage
fi

CONFIG_RAW="$1"
shift

if [[ "$CONFIG_RAW" != /* ]]; then
  CONFIG="$(cd "$(pwd)" && pwd)/$CONFIG_RAW"
else
  CONFIG="$CONFIG_RAW"
fi

if [[ ! -f "$CONFIG" ]]; then
  echo "cache config not found: $CONFIG" >&2
  exit 1
fi

if ! command -v jq &>/dev/null; then
  echo "jq is required (install with e.g. brew install jq)" >&2
  exit 1
fi

WORKSPACE="$(cd "$(dirname "$CONFIG")/.." && pwd)"
cache_dir_raw="$(jq -r '.cache_dir // empty' "$CONFIG")"
if [[ -z "$cache_dir_raw" ]]; then
  echo "cache.json missing cache_dir" >&2
  exit 1
fi

if [[ "$cache_dir_raw" == /* ]]; then
  CACHE_DATA_DIR="$cache_dir_raw"
else
  CACHE_DATA_DIR="$WORKSPACE/$cache_dir_raw"
fi

visited_dir_raw="$(jq -r '.visited_dir // ".reddit/visited"' "$CONFIG")"
if [[ "$visited_dir_raw" == /* ]]; then
  VISITED_DATA_DIR="$visited_dir_raw"
else
  VISITED_DATA_DIR="$WORKSPACE/$visited_dir_raw"
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  cutoff_date() { date -u -v-3d +%Y-%m-%dT%H:%M:%SZ; }
else
  cutoff_date() { date -u -d '3 days ago' +%Y-%m-%dT%H:%M:%SZ; }
fi

case "${1:-}" in
  clear)
    if [[ ! -d "$CACHE_DATA_DIR" ]]; then
      echo "Cache directory does not exist: $CACHE_DATA_DIR" >&2
      exit 1
    fi
    find "$CACHE_DATA_DIR" -mindepth 1 -maxdepth 1 ! -name '.gitkeep' -exec rm -rf {} +
    ;;
  purge)
    if [[ $# -lt 2 ]]; then
      echo "purge requires a path argument" >&2
      usage
    fi
    path="$2"
    if [[ "$path" == /* ]] || [[ "$path" == *".."* ]]; then
      echo "Path must be relative to cache_dir and cannot contain '..'" >&2
      exit 1
    fi
    rm -rf "$CACHE_DATA_DIR/$path"
    ;;
  clean-processed)
    CUTOFF="$(cutoff_date)"
    if [[ $# -ge 2 ]]; then
      sub=$(echo "$2" | tr '[:upper:]' '[:lower:]')
      file="$VISITED_DATA_DIR/${sub}.json"
      if [[ ! -f "$file" ]]; then
        exit 0
      fi
      tmp=$(mktemp)
      jq --arg cutoff "$CUTOFF" 'map(select(.logged_at >= $cutoff))' "$file" >"$tmp"
      mv "$tmp" "$file"
    else
      if [[ ! -d "$VISITED_DATA_DIR" ]]; then
        exit 0
      fi
      shopt -s nullglob
      for file in "$VISITED_DATA_DIR"/*.json; do
        tmp=$(mktemp)
        jq --arg cutoff "$CUTOFF" 'map(select(.logged_at >= $cutoff))' "$file" >"$tmp"
        mv "$tmp" "$file"
      done
      shopt -u nullglob
    fi
    ;;
  append-visited)
    if [[ $# -lt 3 ]]; then
      echo "append-visited requires SUBREDDIT and POST_ID" >&2
      usage
    fi
    sub=$(echo "$2" | tr '[:upper:]' '[:lower:]')
    post_id="$3"
    if [[ $# -ge 4 ]]; then
      ts="$4"
    else
      ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    fi
    mkdir -p "$VISITED_DATA_DIR"
    file="$VISITED_DATA_DIR/${sub}.json"
    tmp=$(mktemp)
    if [[ -f "$file" ]]; then
      jq --arg id "$post_id" --arg at "$ts" '. + [{"id": $id, "logged_at": $at}]' "$file" >"$tmp"
    else
      jq -n --arg id "$post_id" --arg at "$ts" '[{"id": $id, "logged_at": $at}]' >"$tmp"
    fi
    mv "$tmp" "$file"
    ;;
  *)
    usage
    ;;
esac
