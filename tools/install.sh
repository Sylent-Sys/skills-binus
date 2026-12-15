#!/usr/bin/env bash
# Installs the skills in this repo into the skill folders of the AI agents on this machine
# (macOS/Linux; on Windows use tools/install.ps1). Same behaviour as install.ps1:
#   - default: symlink each skill to this clone, so `git pull` updates every agent at once
#   - --copy: independent copies (run again after git pull); --project DIR always copies
#   - only replaces or removes what it created itself (links into this repo, or copies marked .skills-binus)
#
# Usage:
#   tools/install.sh                              # agents whose home folder exists
#   tools/install.sh --agent claude,codex --skill binus-promote-to-prod
#   tools/install.sh --project ~/code/my-repo     # copies into .claude/skills and .agents/skills
#   tools/install.sh --uninstall
#
# Global skill folders as documented by the `skills` CLI (github.com/vercel-labs/skills, docs/agents.md).
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
skills_root="$repo_root/skills"
marker=".skills-binus"
home_dir="${HOME}"
agent_arg="auto"; skill_arg=""; project=""; copy=0; uninstall=0

while [ $# -gt 0 ]; do
  case "$1" in
    --agent) agent_arg="$2"; shift 2 ;;
    --skill) skill_arg="$2"; shift 2 ;;
    --project) project="$2"; shift 2 ;;
    --copy) copy=1; shift ;;
    --uninstall) uninstall=1; shift ;;
    --home) home_dir="$2"; shift 2 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

# agent|skill folder|folder that shows the agent is installed (relative to home)
agent_table="claude|.claude/skills|.claude
codex|.agents/skills|.codex
cursor|.cursor/skills|.cursor
copilot|.copilot/skills|.copilot
gemini|.gemini/skills|.gemini
opencode|.config/opencode/skills|.config/opencode
windsurf|.codeium/windsurf/skills|.codeium/windsurf
kiro|.kiro/skills|.kiro"

available=()
for d in "$skills_root"/*/; do
  [ -f "$d/SKILL.md" ] && available+=("$(basename "$d")")
done
if [ -n "$skill_arg" ]; then
  IFS=',' read -r -a wanted <<< "$skill_arg"
  for s in "${wanted[@]}"; do
    [ -f "$skills_root/$s/SKILL.md" ] || { echo "Unknown skill: $s. Available: ${available[*]}" >&2; exit 2; }
  done
else
  wanted=("${available[@]}")
fi

targets=()   # "label|path"
if [ -n "$project" ]; then
  project="$(cd "$project" && pwd -P)"
  copy=1
  targets+=("claude (project)|$project/.claude/skills" "other agents (project)|$project/.agents/skills")
else
  IFS=',' read -r -a agent_list <<< "$agent_arg"
  for a in "${agent_list[@]}"; do
    found=0
    while IFS='|' read -r name dir detect; do
      if [ "$a" = "all" ] || [ "$a" = "$name" ] || { [ "$a" = "auto" ] && [ -d "$home_dir/$detect" ]; }; then
        targets+=("$name|$home_dir/$dir"); found=1
      fi
    done <<< "$agent_table"
    if [ "$a" != "auto" ] && [ "$a" != "all" ] && [ $found -eq 0 ]; then
      echo "Unknown agent: $a. Known: claude codex cursor copilot gemini opencode windsurf kiro, or auto / all" >&2; exit 2
    fi
  done
  [ ${#targets[@]} -gt 0 ] || { echo "No supported agent found under $home_dir. Name one with --agent, e.g. --agent claude" >&2; exit 2; }
fi

is_owned() {  # $1 = installed path
  if [ -L "$1" ]; then
    local t; t="$(cd "$(dirname "$1")" && cd "$(readlink "$1")" 2>/dev/null && pwd -P)" || return 1
    case "$t/" in "$skills_root"/*) return 0 ;; esac
    return 1
  fi
  [ -d "$1" ] && [ -f "$1/$marker" ]
}
remove_owned() { if [ -L "$1" ]; then rm "$1"; else rm -rf "$1"; fi; }

seen=" "; skipped=0; linked=0
for entry in "${targets[@]}"; do
  label="${entry%%|*}"; dir="${entry#*|}"
  case "$seen" in *" $dir "*) continue ;; esac
  seen="$seen$dir "
  for s in "${wanted[@]}"; do
    src="$skills_root/$s"; dest="$dir/$s"; result=""
    exists=0; { [ -e "$dest" ] || [ -L "$dest" ]; } && exists=1
    owned=0; [ $exists -eq 1 ] && is_owned "$dest" && owned=1
    if [ $uninstall -eq 1 ]; then
      [ $exists -eq 1 ] || continue
      if [ $owned -eq 1 ]; then remove_owned "$dest"; result="removed"; else result="skipped: not installed by this script"; skipped=1; fi
    elif [ $exists -eq 1 ] && [ $owned -eq 0 ]; then
      result="skipped: a folder with this name already exists (installed another way?)"; skipped=1
    else
      [ $exists -eq 1 ] && remove_owned "$dest"
      mkdir -p "$dir"
      if [ $copy -eq 1 ]; then
        cp -R "$src" "$dest"; rm -rf "$dest/evals"
        echo "Copied from $src by skills-binus/tools/install.sh. Run it again to update." > "$dest/$marker"
        result="copied"
      else
        ln -s "$src" "$dest"; result="linked"; linked=1
      fi
      [ $exists -eq 1 ] && result="$result (replaced)"
    fi
    printf '%-24s %-28s %s\n    %s\n' "$label" "$s" "$result" "$dest"
  done
done

[ $linked -eq 1 ] && echo "Linked to $skills_root. Update later with: git -C \"$repo_root\" pull"
[ $skipped -eq 1 ] && echo "Skipped folders were left untouched. Remove them yourself (or with the tool that installed them) and run again."
echo "Restart the agent, or start a new session, so it picks up the changes."
