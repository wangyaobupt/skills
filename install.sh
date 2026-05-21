#!/usr/bin/env bash
# Symlink-installs the skills in this repo into the Claude Code and Codex
# global skill directories.
#
#   shared/  -> ~/.claude/skills  AND  ~/.codex/skills
#   claude/  -> ~/.claude/skills
#   codex/   -> ~/.codex/skills
#   optional/ -> not installed (tracked for safekeeping only)
#
# Idempotent: re-running fixes up links and is a no-op when already correct.
# Never touches Codex-managed content (.system/, codex-primary-runtime/) or
# any skill not owned by this repo (e.g. agent-docker).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_SKILLS="$HOME/.claude/skills"
CODEX_SKILLS="$HOME/.codex/skills"
BACKUP_DIR="$HOME/.skills-backup/$(date +%Y%m%d-%H%M%S)"

link_skill() {
  local src="$1" root="$2"
  local name dst
  name="$(basename "$src")"
  dst="$root/$name"
  mkdir -p "$root"
  if [ -L "$dst" ]; then
    [ "$(readlink "$dst")" = "$src" ] && { echo "  ok      $dst"; return; }
    rm "$dst"
  elif [ -e "$dst" ]; then
    mkdir -p "$BACKUP_DIR"
    mv "$dst" "$BACKUP_DIR/$name"
    echo "  backup  $dst -> $BACKUP_DIR/$name"
  fi
  ln -s "$src" "$dst"
  echo "  link    $dst -> $src"
}

install_group() {
  local sub="$1"; shift
  [ -d "$REPO_DIR/$sub" ] || return 0
  local skill
  for skill in "$REPO_DIR/$sub"/*/; do
    [ -d "$skill" ] || continue
    skill="${skill%/}"
    for root in "$@"; do
      link_skill "$skill" "$root"
    done
  done
}

echo "Installing skills from $REPO_DIR"
echo "[shared] -> Claude Code + Codex"
install_group shared "$CLAUDE_SKILLS" "$CODEX_SKILLS"
echo "[claude] -> Claude Code"
install_group claude "$CLAUDE_SKILLS"
echo "[codex]  -> Codex"
install_group codex "$CODEX_SKILLS"
echo "Done."
[ -d "$BACKUP_DIR" ] && echo "Replaced entries backed up to: $BACKUP_DIR"
exit 0
