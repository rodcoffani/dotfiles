#!/usr/bin/env bash
# Wi-Fi quick menu powered by nmcli and wofi.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=_menu-common.sh
# shellcheck disable=SC1091
source "$script_dir/_menu-common.sh"

declare -a MENU=()
declare -A ACTION=() SSID=() SECURITY=()
CURRENT_CONNECTION=""
CURRENT_SSID=""
WIFI_DEVICE=""

advanced() {
  if command -v nmtui >/dev/null 2>&1; then
    launch_terminal "Wi-Fi Settings" nmtui
  elif command -v nm-connection-editor >/dev/null 2>&1; then
    launch_gui nm-connection-editor
  else
    notify "Wi-Fi" "Install networkmanager (nmtui) or network-manager-applet."
    return 1
  fi
}

wifi_signal_icon() {
  local signal=$1
  if ((signal >= 90)); then
    printf '󰤨'
  elif ((signal >= 70)); then
    printf '󰤥'
  elif ((signal >= 50)); then
    printf '󰤢'
  elif ((signal >= 30)); then
    printf '󰤟'
  else
    printf '󰤯'
  fi
}

add_menu_item() {
  local label=$1 action=$2 ssid=${3:-} security=${4:-}
  MENU+=("$label")
  ACTION["$label"]=$action
  [[ -n $ssid ]] && SSID["$label"]=$ssid
  [[ -n $security ]] && SECURITY["$label"]=$security
}

parse_wifi_list() {
  # Convert nmcli terse output into unit-separated IN-USE, SSID, SIGNAL, SECURITY.
  awk '
    {
      line = $0
      field = ""
      count = 0
      for (i = 1; i <= length(line); i++) {
        char = substr(line, i, 1)
        if (char == "\\") {
          i++
          if (i <= length(line)) field = field substr(line, i, 1)
        } else if (char == ":") {
          values[++count] = field
          field = ""
        } else {
          field = field char
        }
      }
      values[++count] = field
      printf "%s\037%s\037%s\037%s\n", values[1], values[2], values[3], values[4]
    }
  '
}

build_wifi_menu() {
  MENU=()
  ACTION=()
  SSID=()
  SECURITY=()
  CURRENT_CONNECTION=""
  CURRENT_SSID=""
  WIFI_DEVICE=""

  local radio
  radio=$(LC_ALL=C nmcli radio wifi 2>/dev/null)

  if [[ $radio != enabled ]]; then
    add_menu_item "󰤨  Turn Wi-Fi on" toggle
    add_menu_item "󰒓  Advanced Wi-Fi settings…" advanced
    return
  fi

  add_menu_item "󰤭  Turn Wi-Fi off" toggle

  WIFI_DEVICE=$(LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null |
    awk -F: '$2 == "wifi" { print $1; exit }')
  if [[ -n $WIFI_DEVICE ]]; then
    CURRENT_CONNECTION=$(LC_ALL=C nmcli -g GENERAL.CONNECTION device show "$WIFI_DEVICE" 2>/dev/null)
    [[ $CURRENT_CONNECTION == "--" ]] && CURRENT_CONNECTION=""
  fi

  local -A seen=() signal_for=() security_for=() active_for=()
  local in_use ssid signal security active
  while IFS=$'\x1f' read -r in_use ssid signal security; do
    [[ -n $ssid ]] || continue
    [[ $signal =~ ^[0-9]+$ ]] || signal=0
    active=0
    [[ ${in_use// /} == "*" ]] && active=1

    if [[ -z ${seen[$ssid]-} ]]; then
      seen["$ssid"]=1
      signal_for["$ssid"]=$signal
      security_for["$ssid"]=$security
      active_for["$ssid"]=$active
    else
      if ((active)); then
        active_for["$ssid"]=1
        security_for["$ssid"]=$security
      fi
      if ((!active_for["$ssid"] && signal > signal_for["$ssid"])); then
        signal_for["$ssid"]=$signal
        security_for["$ssid"]=$security
      fi
    fi
  done < <(LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null | parse_wifi_list)

  local active_ssid=""
  for ssid in "${!seen[@]}"; do
    if ((active_for["$ssid"])); then
      active_ssid=$ssid
      break
    fi
  done
  CURRENT_SSID=$active_ssid

  if [[ -n $CURRENT_CONNECTION || -n $CURRENT_SSID ]]; then
    add_menu_item "󰅖  Disconnect from ${CURRENT_SSID:-$CURRENT_CONNECTION}" disconnect
  fi
  add_menu_item "󰑓  Rescan networks" rescan

  if ((${#seen[@]})); then
    local -a records=()
    for ssid in "${!seen[@]}"; do
      records+=("${active_for[$ssid]}"$'\x1f'"${signal_for[$ssid]}"$'\x1f'"$ssid")
    done

    local icon suffix label
    while IFS=$'\x1f' read -r active signal ssid; do
      icon=$(wifi_signal_icon "$signal")
      security=${security_for[$ssid]}
      suffix=""
      if [[ -n $security && $security != "--" ]]; then
        suffix="  ·  $security"
      fi

      if ((active)); then
        label="󰄬  $icon  $ssid  ·  ${signal}%$suffix"
      else
        label="$icon  $ssid  ·  ${signal}%$suffix"
      fi
      add_menu_item "$label" connect "$ssid" "$security"
    done < <(printf '%s\n' "${records[@]}" | sort -t $'\x1f' -k1,1nr -k2,2nr)
  fi

  add_menu_item "󰒓  Advanced Wi-Fi settings…" advanced
}

find_saved_wifi_connection() {
  local target=$1 name ssid
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    ssid=$(LC_ALL=C nmcli -g 802-11-wireless.ssid connection show "$name" 2>/dev/null) || continue
    if [[ $ssid == "$target" ]]; then
      printf '%s\n' "$name"
      return 0
    fi
  done < <(LC_ALL=C nmcli -g NAME connection show 2>/dev/null)
  return 1
}

connect_wifi() {
  local ssid=$1 security=$2
  local saved password sec trim_sec created

  if saved=$(find_saved_wifi_connection "$ssid"); then
    if LC_ALL=C nmcli -w 30 connection up id "$saved" >/dev/null 2>&1; then
      notify "Wi-Fi" "Connected to $ssid."
    else
      notify "Wi-Fi" "Could not activate saved network $ssid. Use Advanced settings to edit it."
    fi
    return
  fi

  sec=${security,,}
  trim_sec=${sec//[[:space:]]/}
  if [[ $sec == *eap* || $sec == *802.1x* ]]; then
    notify "Wi-Fi" "$ssid uses enterprise authentication. Configure it in Advanced settings."
    return
  fi

  if [[ -z $trim_sec || $trim_sec == "--" ]]; then
    if LC_ALL=C nmcli -w 30 device wifi connect "$ssid" >/dev/null 2>&1; then
      notify "Wi-Fi" "Connected to $ssid."
    else
      notify "Wi-Fi" "Could not connect to $ssid. Use Advanced settings to inspect the problem."
    fi
    return
  fi

  password=$(wofi_password "Password for $ssid") || return
  [[ -n $password ]] || return

  if LC_ALL=C nmcli -w 30 device wifi connect "$ssid" password "$password" >/dev/null 2>&1; then
    notify "Wi-Fi" "Connected to $ssid."
  else
    # Do not leave a freshly-created profile with a bad secret behind.
    if created=$(find_saved_wifi_connection "$ssid"); then
      LC_ALL=C nmcli connection delete id "$created" >/dev/null 2>&1 || true
    fi
    notify "Wi-Fi" "Could not connect to $ssid. Check the password or use Advanced settings."
  fi
}

toggle_wifi() {
  local state
  state=$(LC_ALL=C nmcli radio wifi 2>/dev/null)
  if [[ $state == enabled ]]; then
    LC_ALL=C nmcli radio wifi off >/dev/null 2>&1 || notify "Wi-Fi" "Could not turn Wi-Fi off."
  else
    LC_ALL=C nmcli radio wifi on >/dev/null 2>&1 || notify "Wi-Fi" "Could not turn Wi-Fi on."
  fi
}

disconnect_wifi() {
  if [[ -n $CURRENT_CONNECTION ]]; then
    LC_ALL=C nmcli connection down id "$CURRENT_CONNECTION" >/dev/null 2>&1 ||
      notify "Wi-Fi" "Could not disconnect from $CURRENT_CONNECTION."
  elif [[ -n $WIFI_DEVICE ]]; then
    LC_ALL=C nmcli device disconnect "$WIFI_DEVICE" >/dev/null 2>&1 ||
      notify "Wi-Fi" "Could not disconnect from Wi-Fi."
  fi
}

rescan_wifi() {
  LC_ALL=C nmcli device wifi rescan >/dev/null 2>&1 || true
  sleep 1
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

  require_commands "Install wofi and networkmanager." wofi nmcli || exit 1

  local choice action
  while true; do
    build_wifi_menu
    choice=$(printf '%s\n' "${MENU[@]}" | wofi_pick "Wi-Fi")
    [[ -z $choice ]] && exit 0

    action=${ACTION["$choice"]-}
    case $action in
      toggle) toggle_wifi ;;
      disconnect) disconnect_wifi ;;
      rescan) rescan_wifi ;;
      connect) connect_wifi "${SSID["$choice"]-}" "${SECURITY["$choice"]-}" ;;
      advanced)
        advanced
        exit $?
        ;;
      *) ;;
    esac
  done
}

main "$@"
