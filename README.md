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
./clear-storage.sh --docker        # + docker system prune -a (unused images; named volumes kept)
./clear-storage.sh --docker-volumes # + docker volume prune (anonymous volumes only, e.g. testcontainers leftovers)
./clear-storage.sh --worktrees     # + git worktrees merged into origin/main and clean, plus merged local branches
./clear-storage.sh --stale-deps    # + node_modules/.venv/.next/dist in repos with no commit for 45 days
./clear-storage.sh --build-artifacts # + Rust target/, .next, .turbo in every checkout and worktree
./clear-storage.sh --toolchains    # + old nvm Node versions without global packages, cargo and rustup download caches
./clear-storage.sh --trash         # + empty the Trash
./clear-storage.sh --all           # everything above
STALE_DAYS=90 ./clear-storage.sh --stale-deps   # change the idle threshold
REPO_ROOTS="$HOME/code:$HOME/lab" ./clear-storage.sh --worktrees   # look for repos in other folders
WORKTREE_IDLE_DAYS=14 ./clear-storage.sh --worktrees   # keep worktrees used in the last 14 days
./clear-storage.sh --dry-run --all # preview sizes, delete nothing
./clear-storage.sh --help
```

### What each group clears

| Flag | Clears | Re-fetch cost |
|------|--------|---------------|
| (default) | npm, bun install cache, yarn, pnpm store, pip, uv, standalone bun cache, Playwright browsers, ts/node-gyp caches | redownloaded on next install/build |
| `--apps` | Spotify, JetBrains, Telegram, Chrome/Firefox/Mozilla, Electron app + updater caches (Claude, Wispr Flow, Granola), stale signed app copies Chrome and Zoom leave in the per-user temp folder (the newest is kept), and the `Cache` / `Code Cache` / `CachedData` / GPU cache folders of Claude, Cursor, VS Code, Discord, Signal, Granola, Cap, Wispr Flow and Zoom under `~/Library/Application Support` | apps re-cache; JetBrains re-indexes (slower first open) |
| `--hf` | `~/.cache/huggingface` model blobs | models re-download on next use (can be large/slow) |
| `--docker` | `docker system prune -a` (all unused images) | images re-pulled/rebuilt on next use |
| `--docker-volumes` | `docker volume prune` (anonymous, dangling volumes only; named project volumes such as `*_postgres_data` are never touched) | nothing: these are leftovers from test containers |
| `--worktrees` | every git worktree one level below `~`, `~/Documents/Cerebral_Valley/Software` and `~/Documents/Code` (or the `REPO_ROOTS` folders) whose checkout is already contained in `origin/main`, has no local changes (not even untracked files) and hasn't been used for `WORKTREE_IDLE_DAYS` (default 7), plus the main checkout's local branches that `origin/main` already contains; never the worktree you run it from | none: the work is on `origin/main`; recreate a worktree with `git worktree add` |
| `--stale-deps` | `node_modules`, `.venv`, `venv`, `.next`, `dist`, `.turbo` (up to three levels deep) where the repo holding them has no commit for `STALE_DAYS` (default 45). A folder of repos that is a repo itself doesn't count: each folder is judged by its nearest repo | `bun install` / `pip install` / rebuild when you come back to the project |
| `--build-artifacts` | Rust `target/` (next to a `Cargo.toml`), `.next` and `.turbo` in every checkout and worktree, merged or not, including worktrees under a repo's `.worktrees/` folder | The next build or dev server start |
| `--toolchains` | nvm Node versions other than the active one that hold no global packages, the cargo registry cache and sources, rustup and nvm download caches | Crates re-download on the next build |
| `--trash` | Everything in `~/.Trash` | Nothing, it is gone |

### Notes

- Run `--dry-run` first if you want to see sizes before deleting.
- `--docker` requires Docker Desktop to be running.
- This intentionally does **not** clear named Docker volumes or delete large data files
  (e.g. dataset `.jsonl` files) — those are real data, not cache. `--docker-volumes` only prunes
  anonymous volumes, the kind test containers leave behind.
- `--worktrees` keeps anything unmerged, dirty or recently used and prints it as `keep`, so the dry run doubles as a
  list of worktrees that still hold work. A worktree made from `main` a minute ago is clean and already in
  `origin/main`, which is why recent use counts.
- Repos somewhere else? Set `REPO_ROOTS` to a colon-separated list of the folders that hold them, e.g.
  `REPO_ROOTS="$HOME/lab:$HOME/lab/cv"`.
- `uv cache clean` gives up after 10 seconds if another uv process (often a long-running `uvx` MCP server) holds
  the cache lock, instead of waiting 5 minutes. Set `UV_LOCK_TIMEOUT` to wait longer.
- Big things it deliberately leaves alone, because they are data or app-managed: `~/Library/Messages`
  (iMessage attachments; trim from Messages settings), Chrome's on-device model
  (`Application Support/Google/Chrome/OptGuideOnDeviceModel`, disable in `chrome://flags`), the Claude
  desktop app's `vm_bundles`, `~/.ollama` models, Music and Pictures.
- Tip: after `--apps`, restart the affected apps so they rebuild cleanly.
