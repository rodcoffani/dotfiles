#!/usr/bin/env bash
set -euo pipefail

FORCE=false
if [[ ${1:-} == "--force" ]]; then
  FORCE=true
elif [[ $# -gt 0 ]]; then
  echo "Usage: ./setup-local.sh [--force]" >&2
  exit 2
fi

GITCONFIG_LOCAL="$HOME/.gitconfig.local"

existing_name=""
existing_email=""
if [[ -f "$GITCONFIG_LOCAL" ]]; then
  existing_name="$(git config --file "$GITCONFIG_LOCAL" --get user.name 2>/dev/null || true)"
  existing_email="$(git config --file "$GITCONFIG_LOCAL" --get user.email 2>/dev/null || true)"
fi
if command -v git >/dev/null 2>&1; then
  if [[ -z "$existing_name" ]]; then
    existing_name="$(git config --get user.name 2>/dev/null || true)"
  fi
  if [[ -z "$existing_email" ]]; then
    existing_email="$(git config --get user.email 2>/dev/null || true)"
  fi
fi

if [[ -e "$GITCONFIG_LOCAL" && "$FORCE" != true ]]; then
  read -r -p "$GITCONFIG_LOCAL already exists. Overwrite? [y/N] " answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) echo "Aborted."; exit 0 ;;
  esac
fi

while true; do
  if [[ -n "$existing_name" ]]; then
    read -r -p "Git user name [$existing_name]: " name
    name="${name:-$existing_name}"
  else
    read -r -p "Git user name: " name
  fi
  if [[ -n "$name" ]]; then
    break
  fi
  echo "Name cannot be empty."
done

while true; do
  if [[ -n "$existing_email" ]]; then
    read -r -p "Git user email [$existing_email]: " email
    email="${email:-$existing_email}"
  else
    read -r -p "Git user email: " email
  fi
  if [[ -n "$email" ]]; then
    break
  fi
  echo "Email cannot be empty."
done

umask 077
tmpfile="$(mktemp "${GITCONFIG_LOCAL}.XXXXXX")"
trap 'rm -f "$tmpfile"' EXIT

{
  printf '[user]\n'
  printf '\tname = %s\n' "$name"
  printf '\temail = %s\n' "$email"
} > "$tmpfile"
chmod 600 "$tmpfile"
mv -f "$tmpfile" "$GITCONFIG_LOCAL"
trap - EXIT

echo "Wrote $GITCONFIG_LOCAL"

generator="$HOME/.config/xcompose/generate.sh"
if [[ -x "$generator" ]]; then
  "$generator"
fi
