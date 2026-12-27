#!/usr/bin/env bash
# Bluetooth quick menu powered by bluetoothctl and wofi.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=_menu-common.sh
# shellcheck disable=SC1091
source "$script_dir/_menu-common.sh"

declare -a MENU=()
declare -A ACTION=() MAC=() NAME=()

advanced() {
  if command -v blueman-manager >/dev/null 2>&1; then
    launch_gui blueman-manager
  elif command -v bluetui >/dev/null 2>&1; then
    launch_terminal "Bluetooth Settings" bluetui
  else
    notify "Bluetooth" "Install blueman or bluetui for advanced Bluetooth settings."
    return 1
  fi
}

device_info() {
  local mac=$1
  LC_ALL=C bluetoothctl info "$mac" 2>/dev/null | strip_ansi | awk '
    /^[[:space:]]*Alias: / { sub(/^[[:space:]]*Alias: /, ""); alias = $0 }
    /^[[:space:]]*Name: / { sub(/^[[:space:]]*Name: /, ""); name = $0 }
    /^[[:space:]]*Paired: / { sub(/^[[:space:]]*Paired: /, ""); paired = $0 }
    /^[[:space:]]*Connected: / { sub(/^[[:space:]]*Connected: /, ""); connected = $0 }
    END { print alias "\037" name "\037" paired "\037" connected }
  '
}

add_menu_item() {
  local label=$1 action=$2 mac=${3:-} name=${4:-}
  MENU+=("$label")
  ACTION["$label"]=$action
  [[ -n $mac ]] && MAC["$label"]=$mac
  [[ -n $name ]] && NAME["$label"]=$name
}

list_known_devices() {
  local tag mac rest
  while IFS= read -r line; do
    IFS=$' \t' read -r tag mac rest <<<"$line"
    [[ $tag == "Device" && -n ${mac:-} ]] || continue
    printf '%s\037%s\n' "$mac" "${rest:-}"
  done < <(LC_ALL=C bluetoothctl devices 2>/dev/null | strip_ansi)
}

build_main_menu() {
  MENU=()
  ACTION=()
  MAC=()
  NAME=()

  local controller powered
  controller=$(LC_ALL=C bluetoothctl show 2>/dev/null | strip_ansi)
  powered=$(printf '%s\n' "$controller" | awk '/^[[:space:]]*Powered:/ { print $2; exit }')

  if [[ $powered == yes ]]; then
    add_menu_item "󰂲  Turn Bluetooth off" toggle
  else
    add_menu_item "󰂯  Turn Bluetooth on" toggle
    add_menu_item "󰒓  Advanced Bluetooth settings…" advanced
    return
  fi

  local -a records=()
  local mac rest info alias_or_name name paired connected label order
  while IFS=$'\x1f' read -r mac rest; do
    [[ -n $mac ]] || continue
    info=$(device_info "$mac")
    IFS=$'\x1f' read -r alias_or_name name paired connected <<<"$info"
    [[ $paired == yes ]] || continue
    label=${alias_or_name:-${name:-${rest:-$mac}}}
    order=0
    [[ $connected == yes ]] && order=1
    records+=("$order"$'\x1f'"$mac"$'\x1f'"$label"$'\x1f'"${connected:-no}")
  done < <(list_known_devices)

  if ((${#records[@]})); then
    local -A seen=()
    local display line
    while IFS=$'\x1f' read -r _ mac label connected; do
      display=$label
      if [[ -n ${seen[$display]-} ]]; then
        display="$label (${mac: -5})"
      fi
      seen["$display"]=1

      if [[ $connected == yes ]]; then
        line="󰂱  $display  ·  connected"
      else
        line="󰂯  $display  ·  not connected"
      fi
      add_menu_item "$line" device "$mac" "$display"
    done < <(printf '%s\n' "${records[@]}" | sort -t $'\x1f' -k1,1nr -k3,3f)
  fi

  add_menu_item "󰑐  Scan for new devices" scan
  add_menu_item "󰒓  Advanced Bluetooth settings…" advanced
}

toggle_power() {
  local controller powered
  controller=$(LC_ALL=C bluetoothctl show 2>/dev/null | strip_ansi)
  powered=$(printf '%s\n' "$controller" | awk '/^[[:space:]]*Powered:/ { print $2; exit }')

  if [[ $powered == yes ]]; then
    timeout 10 bluetoothctl power off >/dev/null 2>&1 || notify "Bluetooth" "Could not turn Bluetooth off."
  else
    timeout 10 bluetoothctl power on >/dev/null 2>&1 || notify "Bluetooth" "Could not turn Bluetooth on."
  fi
}

toggle_device() {
  local mac=$1 name=$2
  local info connected

  info=$(device_info "$mac")
  IFS=$'\x1f' read -r _ _ _ connected <<<"$info"

  if [[ $connected == yes ]]; then
    timeout 20 bluetoothctl --timeout 15 disconnect "$mac" >/dev/null 2>&1 || true
    info=$(device_info "$mac")
    IFS=$'\x1f' read -r _ _ _ connected <<<"$info"
    if [[ $connected == yes ]]; then
      notify "Bluetooth" "Could not disconnect from $name."
    else
      notify "Bluetooth" "Disconnected from $name."
    fi
  else
    timeout 30 bluetoothctl --timeout 25 connect "$mac" >/dev/null 2>&1 || true
    info=$(device_info "$mac")
    IFS=$'\x1f' read -r _ _ _ connected <<<"$info"
    if [[ $connected == yes ]]; then
      notify "Bluetooth" "Connected to $name."
    else
      notify "Bluetooth" "Could not connect to $name. Use Advanced settings to inspect it."
    fi
  fi
}

pair_and_connect() {
  local mac=$1 name=$2
  local info paired connected

  notify "Bluetooth" "Pairing with $name…"
  timeout 35 bluetoothctl --agent NoInputNoOutput --timeout 25 pair "$mac" >/dev/null 2>&1 || true

  info=$(device_info "$mac")
  IFS=$'\x1f' read -r _ _ paired _ <<<"$info"
  if [[ $paired != yes ]]; then
    notify "Bluetooth" "Could not pair with $name. Use Advanced settings to finish pairing."
    return
  fi

  timeout 10 bluetoothctl trust "$mac" >/dev/null 2>&1 || true
  timeout 30 bluetoothctl --timeout 25 connect "$mac" >/dev/null 2>&1 || true

  info=$(device_info "$mac")
  IFS=$'\x1f' read -r _ _ _ connected <<<"$info"
  if [[ $connected == yes ]]; then
    notify "Bluetooth" "Connected to $name."
  else
    notify "Bluetooth" "Paired with $name, but could not connect."
  fi
}

scan_for_devices() {
  notify "Bluetooth" "Scanning for nearby devices…"
  timeout 12 bluetoothctl --timeout 8 scan on >/dev/null 2>&1 || true

  local -a records=()
  local mac rest info alias_or_name name paired connected label
  while IFS=$'\x1f' read -r mac rest; do
    [[ -n $mac ]] || continue
    info=$(device_info "$mac")
    IFS=$'\x1f' read -r alias_or_name name paired connected <<<"$info"
    [[ $paired == yes ]] && continue
    label=${alias_or_name:-${name:-${rest:-$mac}}}
    records+=("$mac"$'\x1f'"$label")
  done < <(list_known_devices)

  if ((${#records[@]} == 0)); then
    notify "Bluetooth" "No new Bluetooth devices found."
    return
  fi

  while true; do
    MENU=()
    ACTION=()
    MAC=()
    NAME=()

    local -A seen=()
    local display line
    while IFS=$'\x1f' read -r mac label; do
      display=$label
      if [[ -n ${seen[$display]-} ]]; then
        display="$label (${mac: -5})"
      fi
      seen["$display"]=1
      line="󰂯  $display  ·  not paired"
      add_menu_item "$line" pair "$mac" "$display"
    done < <(printf '%s\n' "${records[@]}" | sort -t $'\x1f' -k2,2f)
    add_menu_item "󰁍  Back" back

    local choice action
    choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "New Bluetooth devices")
    [[ -z $choice ]] && return

    action=${ACTION["$choice"]-}
    case $action in
      pair)
        pair_and_connect "${MAC["$choice"]-}" "${NAME["$choice"]-}"
        return
        ;;
      back) return ;;
      *) ;;
    esac
  done
}

main() {
  case ${1:-} in
    "")
      ;;
    --advanced)
      advanced
      exit $?
      ;;
    *)
      printf 'Usage: %s [--advanced]\n' "${0##*/}" >&2
      exit 2
      ;;
  esac

  require_commands "Install bluez-utils and wofi." wofi bluetoothctl || exit 1

  local controller
  controller=$(LC_ALL=C bluetoothctl show 2>/dev/null | strip_ansi)
  if [[ -z $controller ]]; then
    notify "Bluetooth" "No Bluetooth controller found."
    exit 1
  fi

  local choice action
  while true; do
    build_main_menu
    choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "Bluetooth")
    [[ -z $choice ]] && exit 0

    action=${ACTION["$choice"]-}
    case $action in
      toggle) toggle_power ;;
      device) toggle_device "${MAC["$choice"]-}" "${NAME["$choice"]-}" ;;
      scan) scan_for_devices ;;
      advanced)
        advanced
        exit $?
        ;;
      *) ;;
    esac
  done
}

main "$@"
