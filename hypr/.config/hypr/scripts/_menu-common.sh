#!/usr/bin/env bash
# Shared helpers for the wofi quick-setting menus.

notify() {
  local title=$1 message=${2:-}
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Hyprland" "$title" "$message"
  else
    printf '%s: %s\n' "$title" "$message" >&2
  fi
}

require_commands() {
  local hint=$1
  shift

  local missing=() cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done

  if ((${#missing[@]})); then
    notify "Quick menu" "Missing commands: ${missing[*]}. $hint"
    return 1
  fi
}

strip_ansi() {
  sed -E $'s/\x1b\\[[0-9;]*[A-Za-z]//g'
}

wofi_pick() {
  local prompt=$1
  local -a items
  mapfile -t items
  ((${#items[@]})) || return 1

  local lines=${#items[@]}
  ((lines > 12)) && lines=12

  printf '%s\n' "${items[@]}" |
    wofi --dmenu \
      --cache-file /dev/null \
      --prompt "$prompt" \
      --width 460 \
      --lines "$lines" \
      --insensitive \
      --no-actions \
      --no-custom-entry
}

wofi_password() {
  local prompt=$1

  # Password mode masks the input and returns the typed text. Wofi needs one
  # entry on stdin so the prompt appears in dmenu mode.
  printf '\n' |
    wofi --dmenu \
      --password \
      --cache-file /dev/null \
      --prompt "$prompt" \
      --width 440 \
      --lines 1 \
      --insensitive \
      --no-actions
}

launch_terminal() {
  local title=$1
  shift

  local term=${TERMINAL:-ghostty}
  if command -v "$term" >/dev/null 2>&1; then
    if [[ $(basename -- "$term") == ghostty ]]; then
      setsid "$term" --title="$title" -e "$@" >/dev/null 2>&1 &
    else
      setsid "$term" -e "$@" >/dev/null 2>&1 &
    fi
  elif command -v ghostty >/dev/null 2>&1; then
    setsid ghostty --title="$title" -e "$@" >/dev/null 2>&1 &
  else
    notify "Quick menu" "No terminal emulator found (tried $term and ghostty)."
    return 1
  fi
}

launch_gui() {
  setsid "$@" >/dev/null 2>&1 &
}
