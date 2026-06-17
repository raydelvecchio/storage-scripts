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
#   ./clear-storage.sh --docker        # + docker system prune -a (unused images; volumes kept)
#   ./clear-storage.sh --all           # everything above
#   ./clear-storage.sh --dry-run --all # show what WOULD be freed, delete nothing
#   ./clear-storage.sh --help
#
set -uo pipefail

DRY_RUN=0
DO_APPS=0
DO_HF=0
DO_DOCKER=0

usage() {
  cat <<'EOF'
clear-storage.sh — reclaim disk space by clearing regenerable caches.

Safe by default: with no flags it only clears developer tool caches that
rebuild automatically. It NEVER touches Docker volumes, databases, or real data.

Usage:
  ./clear-storage.sh                 # safe dev caches only
  ./clear-storage.sh --apps          # + GUI app caches (Spotify, JetBrains, browsers, ...)
  ./clear-storage.sh --hf            # + Hugging Face model cache (~/.cache/huggingface)
  ./clear-storage.sh --docker        # + docker system prune -a (unused images; volumes kept)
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
    --all)     DO_APPS=1; DO_HF=1; DO_DOCKER=1 ;;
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

# --- main ------------------------------------------------------------------

echo "==> Disk before: $(free_space)"
[ "$DRY_RUN" -eq 1 ] && echo "(dry-run: nothing will be deleted)"
echo

clear_dev_caches
[ "$DO_APPS" -eq 1 ]   && { echo; clear_app_caches; }
[ "$DO_HF" -eq 1 ]     && { echo; clear_hf_cache; }
[ "$DO_DOCKER" -eq 1 ] && { echo; clear_docker; }

echo
echo "==> Disk after:  $(free_space)"
