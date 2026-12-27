#!/usr/bin/env bash
# Audio quick menu powered by wpctl and wofi.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=_menu-common.sh
# shellcheck disable=SC1091
source "$script_dir/_menu-common.sh"

declare -a MENU=()
declare -A ACTION=() NODE=()

audio_advanced() {
  local tab=${1:-}

  if command -v pavucontrol >/dev/null 2>&1; then
    case $tab in
      output) launch_gui pavucontrol -t 3 ;;
      input) launch_gui pavucontrol -t 4 ;;
      *) launch_gui pavucontrol ;;
    esac
  elif command -v wiremix >/dev/null 2>&1; then
    launch_terminal "Audio Settings" wiremix
  elif command -v pulsemixer >/dev/null 2>&1; then
    launch_terminal "Audio Settings" pulsemixer
  else
    notify "Audio" "Install pavucontrol or wiremix for advanced audio settings."
    return 1
  fi
}

node_description() {
  local id=$1 key value
  for key in node.description node.nick node.name; do
    value=$(LC_ALL=C wpctl inspect "$id" 2>/dev/null | awk -v key="$key" '
      {
        pos = index($0, key " = ")
        if (pos > 0) {
          line = substr($0, pos + length(key) + 3)
          sub(/^"/, "", line)
          sub(/"$/, "", line)
          if (line != "") {
            print line
            exit
          }
        }
      }
    ')
    if [[ -n $value ]]; then
      printf '%s\n' "$value"
      return
    fi
  done
  printf 'Audio device %s\n' "$id"
}

list_audio_nodes() {
  local section=$1
  LC_ALL=C wpctl status 2>/dev/null | awk -v section="$section" '
    /^Audio$/ { audio = 1; next }
    audio && /^Video$/ { exit }
    audio && index($0, section ":") { found = 1; next }
    found && /Sinks:|Sources:|Filters:|Streams:|Devices:/ { exit }
    found && match($0, /[0-9]+\./) {
      print substr($0, RSTART, RLENGTH - 1)
    }
  '
}

default_node_id() {
  LC_ALL=C wpctl inspect "$1" 2>/dev/null | awk '
    NR == 1 && $1 == "id" {
      sub(/,$/, "", $2)
      print $2
      exit
    }
  '
}

volume_summary() {
  local id=$1 raw vol pct muted=""
  raw=$(LC_ALL=C wpctl get-volume "$id" 2>/dev/null) || return 1
  [[ -n $raw ]] || return 1

  vol=${raw#Volume: }
  vol=${vol%% *}
  pct=$(awk -v value="$vol" 'BEGIN { printf "%.0f", value * 100 }')
  [[ $raw == *"[MUTED]"* ]] && muted=", muted"
  printf '%s%%%s' "$pct" "$muted"
}

node_muted() {
  local raw
  raw=$(LC_ALL=C wpctl get-volume "$1" 2>/dev/null) || return 1
  [[ $raw == *"[MUTED]"* ]]
}

add_menu_item() {
  local label=$1 action=$2 id=${3:-}
  MENU+=("$label")
  ACTION["$label"]=$action
  [[ -n $id ]] && NODE["$label"]=$id
}

build_main_menu() {
  MENU=()
  ACTION=()
  NODE=()

  local out_id out_desc out_vol out_summary
  local in_id in_desc in_vol in_summary

  out_id=$(default_node_id @DEFAULT_AUDIO_SINK@)
  if [[ -n $out_id ]]; then
    out_desc=$(node_description "$out_id")
    out_vol=$(volume_summary "$out_id") || out_vol=""
    out_summary="$out_desc${out_vol:+ ($out_vol)}"
  else
    out_summary="No output device"
  fi

  in_id=$(default_node_id @DEFAULT_AUDIO_SOURCE@)
  if [[ -n $in_id ]]; then
    in_desc=$(node_description "$in_id")
    in_vol=$(volume_summary "$in_id") || in_vol=""
    in_summary="$in_desc${in_vol:+ ($in_vol)}"
  else
    in_summary="No input device"
  fi

  add_menu_item "󰓃  Outputs: $out_summary" output
  add_menu_item "󰍤  Inputs: $in_summary" input
  add_menu_item "󰒓  Advanced audio settings…" advanced
}

build_device_menu() {
  local kind=$1
  local section alias title icon default_id
  if [[ $kind == sink ]]; then
    section="Sinks"
    alias="@DEFAULT_AUDIO_SINK@"
    title="output"
    icon="󰓃"
  else
    section="Sources"
    alias="@DEFAULT_AUDIO_SOURCE@"
    title="input"
    icon="󰍤"
  fi

  MENU=()
  ACTION=()
  NODE=()

  default_id=$(default_node_id "$alias")

  local -A seen=() seen_ids=()
  local -a node_ids=()
  local id label display vol line
  while IFS= read -r id; do
    [[ -n $id && -z ${seen_ids[$id]-} ]] || continue
    seen_ids["$id"]=1
    node_ids+=("$id")
  done < <(list_audio_nodes "$section")

  # A Bluetooth headset source can appear under Filters in wpctl status while
  # still being the active default source. Keep it selectable in the menu.
  if [[ -n $default_id && -z ${seen_ids[$default_id]-} ]]; then
    node_ids=("$default_id" "${node_ids[@]}")
  fi

  for id in "${node_ids[@]}"; do
    label=$(node_description "$id")
    display=$label
    if [[ -n ${seen[$display]-} ]]; then
      display="$label ($id)"
    fi
    seen["$display"]=1
    vol=$(volume_summary "$id") || vol=""

    if [[ $id == "$default_id" ]]; then
      line="󰄬  $display${vol:+  ·  $vol}"
    else
      line="$icon  $display${vol:+  ·  $vol}"
    fi
    add_menu_item "$line" set-default "$id"
  done

  if ((${#MENU[@]} == 0)); then
    MENU+=("󰅖  No $title devices available")
    ACTION["󰅖  No $title devices available"]="noop"
  fi

  add_menu_item "󰝝  Raise $title volume (+5%)" vol-up
  add_menu_item "󰝜  Lower $title volume (-5%)" vol-down
  if node_muted "$alias"; then
    add_menu_item "󰝟  Unmute $title" mute-toggle
  else
    add_menu_item "󰖁  Mute $title" mute-toggle
  fi
  add_menu_item "󰁍  Back" back
}

volume_step() {
  local alias=$1 step=$2
  LC_ALL=C wpctl set-volume "$alias" "$step" >/dev/null 2>&1 ||
    notify "Audio" "Could not change the volume."
}

toggle_mute() {
  local alias=$1
  LC_ALL=C wpctl set-mute "$alias" toggle >/dev/null 2>&1 ||
    notify "Audio" "Could not change mute state."
}

set_default_node() {
  local id=$1 title=$2
  if LC_ALL=C wpctl set-default "$id" >/dev/null 2>&1; then
    notify "Audio" "Default $title set to $(node_description "$id")."
  else
    notify "Audio" "Could not change the default $title."
  fi
}

main() {
  local page=main advanced_tab=""
  case ${1:-} in
    "")
      ;;
    main|output|input)
      page=$1
      ;;
    --advanced)
      advanced_tab=${2:-}
      case $advanced_tab in
        ""|output|input) ;;
        *)
          printf 'Usage: %s [main|output|input] | [--advanced [output|input]]\n' "${0##*/}" >&2
          exit 2
          ;;
      esac
      audio_advanced "$advanced_tab"
      exit $?
      ;;
    *)
      printf 'Usage: %s [main|output|input] | [--advanced [output|input]]\n' "${0##*/}" >&2
      exit 2
      ;;
  esac

  require_commands "Install wireplumber and wofi." wofi wpctl || exit 1

  local choice action alias title id
  while true; do
    case $page in
      main)
        build_main_menu
        choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "Audio")
        ;;
      output)
        build_device_menu sink
        choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "Audio output")
        ;;
      input)
        build_device_menu source
        choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "Audio input")
        ;;
    esac

    [[ -z $choice ]] && exit 0

    action=${ACTION["$choice"]-}
    case $action in
      output)
        page=output
        ;;
      input)
        page=input
        ;;
      back)
        page=main
        ;;
      advanced)
        audio_advanced
        exit $?
        ;;
      set-default)
        id=${NODE["$choice"]-}
        [[ -n $id ]] || continue
        if [[ $page == output ]]; then
          set_default_node "$id" output
        else
          set_default_node "$id" input
        fi
        ;;
      vol-up|vol-down|mute-toggle)
        if [[ $page == output ]]; then
          alias="@DEFAULT_AUDIO_SINK@"
          title="output"
        else
          alias="@DEFAULT_AUDIO_SOURCE@"
          title="input"
        fi
        case $action in
          vol-up) volume_step "$alias" "5%+" ;;
          vol-down) volume_step "$alias" "5%-" ;;
          mute-toggle) toggle_mute "$alias" ;;
        esac
        ;;
      *) ;;
    esac
  done
}

main "$@"
