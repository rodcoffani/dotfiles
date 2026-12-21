#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
base_file="$script_dir/XCompose.base"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
output_dir="$state_home/xcompose"
output_file="$output_dir/XCompose"

name="${XCOMPOSE_NAME:-}"
email="${XCOMPOSE_EMAIL:-}"

if command -v git >/dev/null 2>&1; then
  if [[ -z "$name" ]]; then
    name="$(git config --get user.name 2>/dev/null || true)"
  fi
  if [[ -z "$email" ]]; then
    email="$(git config --get user.email 2>/dev/null || true)"
  fi
fi

escape() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

umask 077
mkdir -p "$output_dir"
tmpfile="$(mktemp "$output_dir/XCompose.XXXXXX")"
trap 'rm -f "$tmpfile"' EXIT

cat "$base_file" > "$tmpfile"

if [[ -n "$name" ]]; then
  printf '\n# Personal compose sequences\n' >> "$tmpfile"
  printf '<Multi_key> <space> <n> : "%s"\n' "$(escape "$name")" >> "$tmpfile"
fi

if [[ -n "$email" ]]; then
  if [[ -z "$name" ]]; then
    printf '\n# Personal compose sequences\n' >> "$tmpfile"
  fi
  printf '<Multi_key> <space> <e> : "%s"\n' "$(escape "$email")" >> "$tmpfile"
fi

chmod 600 "$tmpfile"
mv -f "$tmpfile" "$output_file"
trap - EXIT

echo "Generated $output_file"
