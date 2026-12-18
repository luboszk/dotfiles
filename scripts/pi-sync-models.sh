#!/usr/bin/env bash
# Expand Pi's OpenAI globs into exact overrides using only the installed Codex CLI.
set -euo pipefail
cd "$(dirname "$0")/.."
models=dot-pi/agent/models.json
tmp=$(mktemp "${models}.XXXXXX")
trap 'rm -f "$tmp"' EXIT

codex debug models --bundled | jq -s --slurpfile settings scripts/pi-settings.json \
  --slurpfile current "$models" '
  if ($current | length) != 1 or ($current[0] | type) != "object"
  then error("Invalid Pi models.json") end |
  if length != 1 or (.[0].models | type) != "array" or (.[0].models | length) == 0
  then error("Missing Codex model catalog") end |
  # Quote literal text between stars so version dots match literally.
  [$settings[0].enabledModels[] | select(startswith("openai/")) |
    ltrimstr("openai/") | split("*") | map("\\Q" + . + "\\E") | join(".*") |
    "^" + . + "$"] as $patterns |
  [.[0].models[] | .slug as $id | select(any($patterns[]; . as $p | $id | test($p))) |
    select(.max_context_window | type == "number" and . > 0 and . == floor)] |
  sort_by(.slug) |
  reduce .[] as $model ($current[0];
    .providers.openai.modelOverrides[$model.slug].contextWindow = $model.max_context_window
  ) |
  if . == $current[0] then empty else . end
' > "$tmp"

[[ -s $tmp ]] || exit 0
mv "$tmp" "$models"
echo 'Updated Pi context windows from Codex.'
