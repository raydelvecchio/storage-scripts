#!/usr/bin/env bash
#
# clear-storage.sh — reclaim disk space by clearing regenerable caches.
#
# Safe by default: with no flags it only clears developer tool caches that
# rebuild automatically (npm, bun, yarn, pnpm, pip, uv). It NEVER touches
# Docker volumes, databases, or any real data files.
#
# Bigger reclaims are opt-in behind flags because each has a re-fetch cost.
#
# Usage:
#   ./clear-storage.sh                 # safe dev caches only
#   ./clear-storage.sh --apps          # + GUI app caches (Spotify, JetBrains, browsers, ...)
#   ./clear-storage.sh --hf            # + Hugging Face model cache (~/.cache/huggingface) — re-downloads later
#   ./clear-storage.sh --docker        # + docker system prune -a (unused images; named volumes kept)
#   ./clear-storage.sh --docker-volumes # + docker volume prune (ANONYMOUS volumes only, e.g. testcontainers leftovers)
#   ./clear-storage.sh --worktrees     # + git worktrees whose branch is merged into origin/main and clean, plus merged local branches
#   ./clear-storage.sh --stale-deps    # + node_modules/.venv/.next/dist in repos with no commit for STALE_DAYS (default 45) days
#   ./clear-storage.sh --all           # everything above
#   ./clear-storage.sh --dry-run --all # show what WOULD be freed, delete nothing
#   ./clear-storage.sh --help
#
set -uo pipefail

DRY_RUN=0
DO_APPS=0
DO_HF=0
DO_DOCKER=0
DO_DOCKER_VOLUMES=0
DO_WORKTREES=0
DO_STALE_DEPS=0
STALE_DAYS="${STALE_DAYS:-45}"
# where repositories live: main checkouts and their worktrees are discovered one level below each root
REPO_ROOTS=("$HOME" "$HOME/Documents/Cerebral_Valley/Software" "$HOME/Documents/Code")

usage() {
  cat <<'EOF'
clear-storage.sh — reclaim disk space by clearing regenerable caches.

Safe by default: with no flags it only clears developer tool caches that
rebuild automatically. It NEVER touches Docker volumes, databases, or real data.

Usage:
  ./clear-storage.sh                 # safe dev caches only
  ./clear-storage.sh --apps          # + GUI app caches (Spotify, JetBrains, browsers, ...)
  ./clear-storage.sh --hf            # + Hugging Face model cache (~/.cache/huggingface)
  ./clear-storage.sh --docker        # + docker system prune -a (unused images; named volumes kept)
  ./clear-storage.sh --docker-volumes # + docker volume prune (anonymous volumes only; named ones kept)
  ./clear-storage.sh --worktrees     # + git worktrees merged into origin/main and clean, plus merged local branches
  ./clear-storage.sh --stale-deps    # + node_modules/.venv/.next/dist in repos idle for STALE_DAYS days (default 45)
  ./clear-storage.sh --all           # everything above
  ./clear-storage.sh --dry-run --all # show what WOULD be freed, delete nothing
  ./clear-storage.sh --help
EOF
  exit 0
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --apps)    DO_APPS=1 ;;
    --hf)      DO_HF=1 ;;
    --docker)  DO_DOCKER=1 ;;
    --docker-volumes) DO_DOCKER_VOLUMES=1 ;;
    --worktrees) DO_WORKTREES=1 ;;
    --stale-deps) DO_STALE_DEPS=1 ;;
    --all)     DO_APPS=1; DO_HF=1; DO_DOCKER=1; DO_DOCKER_VOLUMES=1; DO_WORKTREES=1; DO_STALE_DEPS=1 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $arg (try --help)"; exit 1 ;;
  esac
done

# --- helpers ---------------------------------------------------------------

human() { du -sh "$1" 2>/dev/null | cut -f1; }

# Free space (in human form) on the volume that actually holds user data.
free_space() { df -h /System/Volumes/Data 2>/dev/null | tail -1 | awk '{print $4" free ("$5" used)"}'; }

# rm_path <path> <label> — remove a cache dir/file (or report it under --dry-run).
rm_path() {
  local path="$1" label="$2"
  [ -e "$path" ] || return 0
  local sz; sz="$(human "$path")"
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  would remove $label ($sz) -> $path"
  else
    rm -rf "$path" && echo "  cleared $label ($sz)"
  fi
}

# run_tool <cmd-name> <label> <command...> — run an official cache-clean command if the tool exists.
run_tool() {
  local bin="$1" label="$2"; shift 2
  command -v "$bin" >/dev/null 2>&1 || { echo "  skip $label (not installed)"; return 0; }
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  would run: $*"
  else
    "$@" >/dev/null 2>&1 && echo "  cleared $label" || echo "  $label: nothing to clear / failed"
  fi
}

# --- cache groups ----------------------------------------------------------

clear_dev_caches() {
  echo "Developer tool caches (safe, auto-regenerate):"
  run_tool npm  "npm cache"   npm cache clean --force
  run_tool bun  "bun install cache" bun pm cache rm
  run_tool yarn "yarn cache"  yarn cache clean
  run_tool pnpm "pnpm store"  pnpm store prune
  run_tool uv   "uv cache"    uv cache clean
  if command -v pip3 >/dev/null 2>&1; then run_tool pip3 "pip cache" pip3 cache purge
  else run_tool pip "pip cache" pip cache purge; fi
  rm_path "$HOME/Library/Caches/bun"           "bun runtime cache"
  rm_path "$HOME/Library/Caches/ms-playwright" "Playwright browsers"
  rm_path "$HOME/Library/Caches/typescript"    "typescript cache"
  rm_path "$HOME/Library/Caches/node-gyp"      "node-gyp cache"
}

clear_app_caches() {
  echo "GUI app caches (rebuild on next launch — quit the apps first if possible):"
  local apps=(
    com.spotify.client JetBrains ru.keepcoder.Telegram Google Firefox Mozilla
    com.apple.python electron com.todesktop.230313mzl4w4u92.ShipIt
    @granolaelectron-updater loom-updater GeoServices
  )
  local a
  for a in "${apps[@]}"; do rm_path "$HOME/Library/Caches/$a" "$a"; done
  # Electron apps keep their web caches under Application Support, next to real data; only the cache folders go
  local electron=(Claude Cursor Code discord Signal Granola so.cap.desktop "Wispr Flow" zoom.us)
  local sub
  for a in "${electron[@]}"; do
    for sub in Cache "Code Cache" CachedData CachedExtensionVSIXs GPUCache DawnCache DawnGraphiteCache DawnWebGPUCache; do
      rm_path "$HOME/Library/Application Support/$a/$sub" "$a/$sub"
    done
  done
}

clear_hf_cache() {
  echo "Hugging Face model cache (re-downloads when next used):"
  rm_path "$HOME/.cache/huggingface" "huggingface models"
}

clear_docker() {
  echo "Docker unused images (volumes kept):"
  if ! command -v docker >/dev/null 2>&1; then echo "  skip (docker not installed)"; return 0; fi
  if ! docker info >/dev/null 2>&1; then echo "  skip (Docker daemon not running — start Docker Desktop first)"; return 0; fi
  if [ "$DRY_RUN" -eq 1 ]; then
    docker system df
    echo "  would run: docker system prune -a -f   (NOT --volumes)"
  else
    docker system prune -a -f
  fi
}

clear_docker_volumes() {
  echo "Docker anonymous volumes (testcontainers leftovers; named project volumes kept):"
  if ! command -v docker >/dev/null 2>&1; then echo "  skip (docker not installed)"; return 0; fi
  if ! docker info >/dev/null 2>&1; then echo "  skip (Docker daemon not running)"; return 0; fi
  local n; n=$(docker volume ls -q -f dangling=true | grep -cE '^[0-9a-f]{64}$')
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  would run: docker volume prune -f   ($n anonymous volumes)"
  else
    docker volume prune -f >/dev/null && echo "  pruned $n anonymous volumes"
  fi
}

# main checkouts (a directory with a .git DIRECTORY) one level below each repo root
main_checkouts() {
  local root d
  for root in "${REPO_ROOTS[@]}"; do
    [ -d "$root" ] || continue
    for d in "$root"/*/; do [ -d "$d/.git" ] && echo "${d%/}"; done
  done
}

# merged_and_clean <checkout> <main> — the checkout's HEAD is already in origin/main and it has no local changes
merged_and_clean() {
  local wt="$1" main="$2"
  [ -z "$(git -C "$wt" status --porcelain 2>/dev/null)" ] || return 1
  git -C "$main" merge-base --is-ancestor "$(git -C "$wt" rev-parse HEAD 2>/dev/null)" origin/main 2>/dev/null
}

clear_worktrees() {
  echo "Git worktrees merged into origin/main with no local changes (and merged local branches):"
  local main wt br here
  here="$(pwd -P)"
  while read -r main; do
    git -C "$main" fetch -q origin 2>/dev/null || { echo "  skip $main (no origin)"; continue; }
    git -C "$main" worktree prune 2>/dev/null
    git -C "$main" worktree list --porcelain | awk '/^worktree /{print $2}' | while read -r wt; do
      [ "$wt" = "$main" ] && continue
      [ -d "$wt" ] || continue
      case "$here/" in "$wt/"*) echo "  keep $wt (you are in it)"; continue ;; esac
      br=$(git -C "$wt" rev-parse --abbrev-ref HEAD 2>/dev/null)
      if merged_and_clean "$wt" "$main"; then
        local sz; sz="$(human "$wt")"
        if [ "$DRY_RUN" -eq 1 ]; then
          echo "  would remove worktree $wt ($sz) [$br]"
        else
          git -C "$main" worktree remove --force "$wt" >/dev/null 2>&1 && echo "  removed worktree $wt ($sz) [$br]"
          [ "$br" != "HEAD" ] && git -C "$main" branch -D "$br" >/dev/null 2>&1
        fi
      else
        echo "  keep $wt [$br] (unmerged or has local changes)"
      fi
    done
    # local branches that origin/main already contains (never main itself or the checked-out branch)
    git -C "$main" branch --merged origin/main --format='%(refname:short)' | grep -vE '^(main|master)$' | grep -v "^$(git -C "$main" rev-parse --abbrev-ref HEAD)$" | while read -r br; do
      if [ "$DRY_RUN" -eq 1 ]; then echo "  would delete branch $br in $main"; else git -C "$main" branch -D "$br" >/dev/null 2>&1 && echo "  deleted branch $br in $main"; fi
    done
  done < <(main_checkouts)
}

# project_last_touch <dir> — when a project was last worked on: its last commit for a git checkout, otherwise the
# modification time of the dependency folder itself (how long since anything installed into it)
project_last_touch() {
  local project="$1" dep="$2"
  if [ -e "$project/.git" ]; then git -C "$project" log -1 --format=%ct 2>/dev/null && return 0; fi
  stat -f %m "$dep" 2>/dev/null
}

clear_stale_deps() {
  echo "Dependency folders in projects untouched for $STALE_DAYS days (your files stay; reinstall when you return to them):"
  local root dep project last now cutoff here
  here="$(pwd -P)"
  now=$(date +%s); cutoff=$(( now - STALE_DAYS * 86400 ))
  for root in "${REPO_ROOTS[@]}"; do
    [ -d "$root" ] || continue
    # only visible project folders: dot-directories (editor extensions, tool state, global package stores) are never projects
    for project in "$root"/*/; do
      project="${project%/}"
      case "$here/" in "$project/"*) continue ;; esac
      while IFS= read -r dep; do
        last=$(project_last_touch "$project" "$dep") || continue
        [ -n "$last" ] && [ "$last" -lt "$cutoff" ] || continue
        rm_path "$dep" "${dep#$HOME/}"
      done < <(find "$project" -mindepth 1 -maxdepth 3 -name '.*' ! -name .venv ! -name .next ! -name .turbo -prune -o \( -name node_modules -o -name .venv -o -name venv -o -name .next -o -name dist -o -name .turbo \) -prune -print 2>/dev/null)
    done
  done
}

# --- main ------------------------------------------------------------------

echo "==> Disk before: $(free_space)"
[ "$DRY_RUN" -eq 1 ] && echo "(dry-run: nothing will be deleted)"
echo

clear_dev_caches
[ "$DO_APPS" -eq 1 ]   && { echo; clear_app_caches; }
[ "$DO_HF" -eq 1 ]     && { echo; clear_hf_cache; }
[ "$DO_DOCKER" -eq 1 ] && { echo; clear_docker; }
[ "$DO_DOCKER_VOLUMES" -eq 1 ] && { echo; clear_docker_volumes; }
[ "$DO_WORKTREES" -eq 1 ] && { echo; clear_worktrees; }
[ "$DO_STALE_DEPS" -eq 1 ] && { echo; clear_stale_deps; }

echo
echo "==> Disk after:  $(free_space)"
