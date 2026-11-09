#!/bin/bash
# Downloads the OD-0 candidate weights into the eval models directory.
# Big safetensors files are fetched in parallel byte ranges; small files are fetched whole.
# Usage: ./download-models.sh [models-directory]
set -euo pipefail

BASE="${1:-$HOME/Project-work/isc-OD-0/models}"
PARTS="${PARTS:-8}"
mkdir -p "$BASE"

REPOS=(
  "mlx-community/gemma-4-e2b-it-4bit"
  "mlx-community/gemma-4-e4b-it-4bit"
  "mlx-community/Qwen3.5-4B-4bit"
)

# Optional: comma-separated override, e.g. REPOS_OVERRIDE="mlx-community/Qwen3.5-4B-4bit"
if [ -n "${REPOS_OVERRIDE:-}" ]; then
  IFS=',' read -r -a REPOS <<< "$REPOS_OVERRIDE"
fi

file_size() {
  curl -sIL "$1" | tr -d '\r' | awk 'tolower($1)=="content-length:"{size=$2} END{print size}'
}

fetch_range() {
  local url="$1" start="$2" end="$3" out="$4"
  curl -sL --retry 5 --retry-delay 2 -r "${start}-${end}" -o "$out" "$url"
}

fetch_file() {
  local url="$1" dest="$2"
  local size
  size=$(file_size "$url")
  if [ -z "$size" ] || [ "$size" = "0" ]; then
    curl -sL --retry 5 --retry-delay 2 -o "$dest" "$url"
    return
  fi
  if [ -f "$dest" ] && [ "$(stat -f%z "$dest")" = "$size" ]; then
    echo "   skip $dest ($size bytes)"
    return
  fi
  if [ "$size" -lt 50000000 ]; then
    curl -sL --retry 5 --retry-delay 2 -o "$dest" "$url"
  else
    local chunk=$(( (size + PARTS - 1) / PARTS ))
    local i=0
    for (( i = 0; i < PARTS; i++ )); do
      local start=$(( i * chunk ))
      local end=$(( start + chunk - 1 ))
      [ "$end" -ge "$size" ] && end=$(( size - 1 ))
      fetch_range "$url" "$start" "$end" "$dest.part$i" &
    done
    wait
    : > "$dest"
    for (( i = 0; i < PARTS; i++ )); do
      cat "$dest.part$i" >> "$dest"
      rm -f "$dest.part$i"
    done
    if [ "$(stat -f%z "$dest")" != "$size" ]; then
      echo "   size mismatch for $dest" >&2
      return 1
    fi
  fi
  echo "   done $(basename "$dest") ($size bytes)"
}

for repo in "${REPOS[@]}"; do
  name="${repo#*/}"
  dest="$BASE/$name"
  mkdir -p "$dest"
  echo "== $repo -> $dest"
  files=$(curl -sL "https://huggingface.co/api/models/$repo" \
    | python3 -c 'import json,sys
d = json.load(sys.stdin)
for f in d["siblings"]:
    name = f["rfilename"]
    if not name.startswith(".") and name != "README.md":
        print(name)')
  for file in $files; do
    echo "   $file"
    fetch_file "https://huggingface.co/$repo/resolve/main/$file" "$dest/$file"
  done
done

du -sh "$BASE"
