# storage-scripts

Personal scripts for reclaiming disk space on my Mac by clearing regenerable caches.

## `clear-storage.sh`

Safe-by-default cache cleaner. With no flags it only clears developer tool caches
that rebuild automatically. Bigger reclaims are opt-in behind flags because each
has a re-fetch cost.

**It never touches Docker volumes, databases, or real data files.**

### Usage

```bash
./clear-storage.sh                 # safe dev caches only (npm, bun, yarn, pnpm, pip, uv, ...)
./clear-storage.sh --apps          # + GUI app caches (Spotify, JetBrains, browsers, Telegram, ...)
./clear-storage.sh --hf            # + Hugging Face model cache (~/.cache/huggingface)
./clear-storage.sh --docker        # + docker system prune -a (unused images; volumes kept)
./clear-storage.sh --all           # everything above
./clear-storage.sh --dry-run --all # preview sizes, delete nothing
./clear-storage.sh --help
```

### What each group clears

| Flag | Clears | Re-fetch cost |
|------|--------|---------------|
| (default) | npm, bun install cache, yarn, pnpm store, pip, uv, standalone bun cache, Playwright browsers, ts/node-gyp caches | redownloaded on next install/build |
| `--apps` | Spotify, JetBrains, Telegram, Chrome/Firefox/Mozilla, Electron app + updater caches | apps re-cache; JetBrains re-indexes (slower first open) |
| `--hf` | `~/.cache/huggingface` model blobs | models re-download on next use (can be large/slow) |
| `--docker` | `docker system prune -a` (all unused images) | images re-pulled/rebuilt on next use |

### Notes

- Run `--dry-run` first if you want to see sizes before deleting.
- `--docker` requires Docker Desktop to be running.
- This intentionally does **not** clear Docker volumes or delete large data files
  (e.g. dataset `.jsonl` files) — those are real data, not cache.
- Tip: after `--apps`, restart the affected apps so they rebuild cleanly.
