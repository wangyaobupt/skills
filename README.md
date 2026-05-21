# skills

Single source of truth for my personal Claude Code / Codex skills, version
controlled here and symlinked into each runtime's global skill directory.

## Layout

| Folder      | Installed into                          |
|-------------|-----------------------------------------|
| `shared/`   | `~/.claude/skills` **and** `~/.codex/skills` |
| `claude/`   | `~/.claude/skills`                      |
| `codex/`    | `~/.codex/skills`                       |
| `optional/` | not installed — kept here for safekeeping only |

Current skills:

- `shared/git-worktree`, `shared/tdd`
- `claude/playwright-cli`
- `codex/async_explore`, `codex/design`, `codex/investigate`,
  `codex/evaluate-episode-builder-discharge-summary`
- `optional/implement-from-doc`

## Install

```sh
./install.sh
```

Idempotent. It symlinks each skill into the right runtime directory, backing
up anything it replaces to `~/.skills-backup/<timestamp>/`. Re-run it after
adding, moving, or renaming a skill.

## Add or move a skill

1. Create or move the skill directory under `shared/`, `claude/`, or `codex/`.
2. Run `./install.sh`.
3. Commit.

To promote an `optional/` or `codex/`-only skill so Claude Code sees it too,
move its folder into `shared/` and re-run `./install.sh`.

## Not managed here

- **`agent-docker`** lives in its own repo (`~/claudework/agent-docker`) and is
  symlinked into both runtimes independently. `install.sh` leaves it alone.
- **`~/.codex/skills/.system/`** and **`~/.codex/skills/codex-primary-runtime/`**
  are installed and managed by Codex itself. Never track or symlink these.

## New machine

```sh
git clone <this-repo> ~/PycharmProjects/skills
~/PycharmProjects/skills/install.sh
```
