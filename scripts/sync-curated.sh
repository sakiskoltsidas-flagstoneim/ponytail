#!/usr/bin/env bash
# Sync the curated ponytail skills into a local Claude Code marketplace.
# Skills only: hooks, band, statusline and webhook are deliberately not copied.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
marketplace_root="${MARKETPLACE_ROOT:-$HOME/dev/my-tools}"
list_file="$repo_root/curated-list.json"

for tool in jq rsync; do
  command -v "$tool" >/dev/null || {
    printf 'error: %s is required\n' "$tool" >&2
    exit 1
  }
done

plugin_name="$(jq -r '.plugin.name' "$list_file")"
plugin_root="$marketplace_root/plugins/$plugin_name"

if [[ -L "$plugin_root" ]]; then
  rm "$plugin_root"
fi

mkdir -p "$plugin_root/.claude-plugin" "$plugin_root/skills"

while IFS=$'\t' read -r name path; do
  source="$repo_root/skills/$path"
  target="$plugin_root/skills/$name"

  if [[ ! -f "$source/SKILL.md" ]]; then
    printf 'error: skill source has no SKILL.md: %s\n' "$source" >&2
    exit 1
  fi

  mkdir -p "$target"
  rsync -a --delete "$source/" "$target/"
done < <(jq -r '.skills[] | [.name, .path] | @tsv' "$list_file")

# Remove skills that are no longer in the list.
find "$plugin_root/skills" -mindepth 1 -maxdepth 1 -type d -print0 |
  while IFS= read -r -d '' directory; do
    name="$(basename "$directory")"
    if ! jq -e --arg name "$name" '.skills[] | select(.name == $name)' "$list_file" >/dev/null; then
      rm -rf "$directory"
    fi
  done

cp "$repo_root/LICENSE" "$plugin_root/LICENSE"

cat > "$plugin_root/.claude-plugin/plugin.json" <<EOF
{
  "name": "$plugin_name",
  "version": "$(jq -r '.plugin.version' "$list_file")",
  "description": "$(jq -r '.plugin.description' "$list_file")",
  "author": {
    "name": "Dietrich Gebert",
    "url": "https://github.com/DietrichGebert"
  },
  "repository": "$(jq -r '.upstream.repository' "$list_file")",
  "license": "MIT",
  "skills": [
$(jq -r '.skills[] | "    \"./skills/\(.name)\""' "$list_file" | paste -sd, -)
  ]
}
EOF

printf 'synced %s curated skills to %s\n' "$(jq '.skills | length' "$list_file")" "$plugin_root"
